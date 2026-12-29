// Host test of the default analysis network (core/sound/network/DefaultAnalysis, default-network.json) beside the wiring by
// hand it stands for (tests/HandWired). Both read the buffers of one real SoundEngine, hop by hop, on made-up
// music with silence, stalls, seeks, track boundaries, tuning changes and the automatic gain, at 44.1, 48 and 96 kHz: every
// frame field, every published value, the beat clock and the engine's own frame are the same bits, and a step, a read and a
// reset allocate nothing. The same on random buffers at every window the engine can have. The document in C++ is the file's.
// Prints what a hop costs either way.
//
//   default_analysis_test [--write] core/sound/network/default-network.json core/sound/network/DefaultNetwork.inc
//
// --write makes the .inc from the .json: after every edit of the .json, then build again.
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <limits>
#include <map>
#include <new>
#include <numbers>
#include <random>
#include <set>
#include <sstream>
#include <string>
#include <variant>
#include <vector>

#include "sound/OutputPolicy.hpp"
#include "sound/SoundEngine.hpp"
#include "sound/network/DefaultAnalysis.hpp"
#include "sound/network/MusicAnalysis.hpp"
#include "sound/MusicChannels.hpp"
#include "soundfile/NetworkFile.hpp"
#include "tests/HandWired.hpp"

namespace {
std::atomic<long> allocations{0};
}  // namespace

// Counted, so a step can be shown to make none; out of line for the reason cast_audio_test.cpp gives.
[[gnu::noinline]] void* operator new(std::size_t n) {
    allocations.fetch_add(1, std::memory_order_relaxed);
    if (void* p = std::malloc(n != 0 ? n : 1)) return p;
    throw std::bad_alloc();
}
[[gnu::noinline]] void operator delete(void* p) noexcept { std::free(p); }
[[gnu::noinline]] void operator delete(void* p, std::size_t) noexcept { std::free(p); }

namespace {

using namespace geode::sound;
using net::DefaultAnalysis;
using net::Hop;
using ops::HandWired;

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    if (++failures <= 40) std::printf("FAIL %s\n", what.c_str());
}

// ---- what the engine and the wiring by hand keep to themselves

// An explicit instantiation may name a private member: this hands one out without changing the class it is in.
template <class Tag, auto Member>
struct Opens {
    friend constexpr auto opened(Tag) { return Member; }
};
#define OPEN(Class, member)                         \
    struct Class##_##member {                       \
        friend constexpr auto opened(Class##_##member); \
    };                                              \
    template struct Opens<Class##_##member, &Class::member>;
OPEN(SoundEngine, flow_)
OPEN(SoundEngine, tuningWire_)
OPEN(SoundEngine, slices_)
OPEN(SoundEngine, punch_)
OPEN(SoundEngine, power_)
OPEN(SoundEngine, attack_)
OPEN(SoundEngine, meterNow_)
OPEN(SoundEngine, rms_)
OPEN(SoundEngine, left_)
OPEN(SoundEngine, right_)
OPEN(SoundEngine, mag_)
OPEN(SoundEngine, tilted_)
OPEN(SoundEngine, pitchMag_)
OPEN(SoundEngine, written_)
OPEN(SoundEngine, hopFill_)
OPEN(SoundEngine, sampleRateHz_)
OPEN(HandWired, levels_)
OPEN(HandWired, row_)
OPEN(HandWired, tone_)
OPEN(HandWired, flux_)
OPEN(HandWired, energy_)
OPEN(HandWired, stereo_)
OPEN(HandWired, drums_)
OPEN(HandWired, attacks_)
OPEN(HandWired, events_)
OPEN(HandWired, melody_)
OPEN(HandWired, clocks_)
OPEN(HandWired, passage_)
OPEN(HandWired, song_)
OPEN(HandWired, drive_)
#undef OPEN
#define IN(object, Class, member) ((object).*opened(Class##_##member{}))

// A source HandWired gains has to be handed to the file's engine node too.
static_assert(sizeof(ops::Sources) == net::Engine::kOutputs * sizeof(std::span<const float>), "DefaultAnalysis.cpp hands over every source");

// ---- the two side by side

struct Pair {
    HandWired byHand;
    DefaultAnalysis network;
    // Each published channel beside the output it should be.
    std::vector<std::pair<std::string, std::span<const float>>> wires;
    std::map<std::string, std::span<const float>> channels;
    std::array<bool, sizeof(GeodeSoundFrame) / sizeof(float)> moved{};  // floats of the frame that were ever other than 0
    double handNs = 0.0;
    double networkNs = 0.0;
    long hops = 0;

    Pair(const net::Format& format, const ops::Sources& s) : byHand(format, s), network(format, s) {
        const auto& levels = IN(byHand, HandWired, levels_);
        const auto& row = IN(byHand, HandWired, row_);
        const auto& flux = IN(byHand, HandWired, flux_);
        const auto& drums = IN(byHand, HandWired, drums_);
        const auto& events = IN(byHand, HandWired, events_);
        const auto& song = IN(byHand, HandWired, song_);
        const auto& drive = IN(byHand, HandWired, drive_);
        wires = {{"levels", levels.out(ops::Levels::kLevels)},
                 {"shaped", levels.out(ops::Levels::kShaped)},
                 {"eq", levels.out(ops::Levels::kEq)},
                 {"eqSum", levels.out(ops::Levels::kEqSum)},
                 {"rawVol", levels.out(ops::Levels::kRawVol)},
                 {"spectrum", row.out(ops::SpectrumRow::kRow)},
                 {"spectrumPeak", row.out(ops::SpectrumRow::kPeak)},
                 {"tone", IN(byHand, HandWired, tone_).out(ops::Tone::kTone)},
                 {"flux", flux.out(ops::Flux::kFlux)},
                 {"hfc", flux.out(ops::Flux::kHfc)},
                 {"energy", IN(byHand, HandWired, energy_).out(ops::Energy::kEnergy)},
                 {"stereo", IN(byHand, HandWired, stereo_).out(ops::Stereo::kStereo)},
                 {"hits", drums.out(ops::DrumHits::kHits)},
                 {"drumEnvelopes", drums.out(ops::DrumHits::kEnv)},
                 {"countedHits", drums.out(ops::DrumHits::kCounted)},
                 {"attack", IN(byHand, HandWired, attacks_).out(ops::Attacks::kAttack)},
                 {"events", events.out(ops::Events::kEvents)},
                 {"silent", events.out(ops::Events::kHeld)},
                 {"melody", IN(byHand, HandWired, melody_).out(ops::Melody::kMelody)},
                 {"clocks", IN(byHand, HandWired, clocks_).out(ops::Clocks::kClocks)},
                 {"beat", song.out(ops::Song::kBeat)},
                 {"key", song.out(ops::Song::kKey)},
                 {"chroma", song.out(ops::Song::kChroma)},
                 {"chromaFast", song.out(ops::Song::kChromaFast)},
                 {"chromaSlow", song.out(ops::Song::kChromaSlow)},
                 {"form", song.out(ops::Song::kForm)},
                 {"bandFlux", song.out(ops::Song::kBandFlux)},
                 {"passage", IN(byHand, HandWired, passage_).out(ops::Passage::kPassage)},
                 {"parts", IN(byHand, HandWired, passage_).out(ops::Passage::kParts)},
                 {"loudness", drive.out(ops::Drive::kLoudness)},
                 {"easedDrive", drive.out(ops::Drive::kEased)}};
        check(network.network().ready(), "the default network runs");
        for (size_t i = 0; i < network.network().channels().size(); ++i) {
            channels[std::string(network.network().channels()[i].name)] = network.network().channel(static_cast<int>(i));
        }
        check(wires.size() == channels.size(), "every published channel is compared");
        same("before the first hop");
    }

    void step(const Hop& hop, const char* when) {
        const long before = allocations.load();
        // Turn about, so neither always finds the caches warm.
        const auto time = [](auto& one, double& ns, const Hop& h, GeodeSoundFrame& f) {
            const auto start = std::chrono::steady_clock::now();
            one.step(h);
            one.read(f);
            ns += std::chrono::duration<double, std::nano>(std::chrono::steady_clock::now() - start).count();
        };
        GeodeSoundFrame scratch{};
        if (hops % 2 == 0) time(byHand, handNs, hop, scratch);
        time(network, networkNs, hop, scratch);
        if (hops % 2 != 0) time(byHand, handNs, hop, scratch);
        ++hops;
        const long after = allocations.load();
        check(after == before, "a hop allocates nothing");
        same(when);
    }
    void reset() {
        byHand.reset();
        const long before = allocations.load();
        network.reset();
        const long after = allocations.load();
        check(after == before, "a reset allocates nothing");
        same("after a reset");
    }
    void newSong() {
        byHand.newSong();
        network.newSong();
    }

    static bool sameBits(const void* a, const void* b, size_t bytes) { return std::memcmp(a, b, bytes) == 0; }

    static void sameFrames(const GeodeSoundFrame& a, const GeodeSoundFrame& b, const std::string& what) {
        if (sameBits(&a, &b, sizeof a)) return;
        for (const policy::Row& row : policy::kOutputs) {
            const char* x = reinterpret_cast<const char*>(&a) + row.offset;
            const char* y = reinterpret_cast<const char*>(&b) + row.offset;
            if (!sameBits(x, y, static_cast<size_t>(row.count) * sizeof(float))) {
                float u = 0.0f;
                float v = 0.0f;
                std::memcpy(&u, x, sizeof u);
                std::memcpy(&v, y, sizeof v);
                check(false, std::string(row.name) + " " + what + ": " + std::to_string(u) + " and " + std::to_string(v));
            }
        }
    }

    void same(const char* when) {
        const std::string at = std::string(when) + ", hop " + std::to_string(hops);
        // Over values neither fills, so that a field one of them leaves out shows as well.
        GeodeSoundFrame a;
        std::memset(&a, 0x41, sizeof a);
        GeodeSoundFrame b = a;
        byHand.read(a);
        network.read(b);
        sameFrames(a, b, at);
        for (const auto& [name, wire] : wires) {
            const auto channel = channels.find(name);
            const bool there = channel != channels.end() && channel->second.size() == wire.size();
            if (!there || !sameBits(channel->second.data(), wire.data(), wire.size_bytes())) check(false, "published " + name + " " + at);
        }
        const float x = byHand.spectrumPeak();
        const float y = network.spectrumPeak();
        check(sameBits(&x, &y, sizeof x) && byHand.silent() == network.silent(), "spectrumPeak() and silent() " + at);
        GeodeSoundFrame c{};
        GeodeSoundFrame d{};
        Rhythm::phases(byHand.song().rhythm().clock(), 137, a.hitTime, c);
        Rhythm::phases(network.song().rhythm().clock(), 137, a.hitTime, d);
        sameFrames(c, d, "from the beat clock " + at);
        check(byHand.song().rhythm().locked() == network.song().rhythm().locked(), "the beat's lock " + at);
        std::array<float, sizeof(GeodeSoundFrame) / sizeof(float)> values;
        std::memcpy(values.data(), &b, sizeof b);
        for (size_t i = 0; i < values.size(); ++i) moved[i] = moved[i] || (values[i] != 0.0f && std::isfinite(values[i]));
    }
};

// ---- music

// One stretch of made-up music: drums, a bass line, chords, a lead that slides and wobbles, over a click-free start.
struct Part {
    double seconds;
    double bpm;
    double level;
    bool drums;
    bool lead;
    bool bass;
    double root;          // Hz
    bool riser = false;  // noise and a snare roll that grow to the end: a build
};

class Band {
public:
    explicit Band(double rate) : rate_(rate) {}
    void play(const Part& p, std::vector<float>& out, int frames) {
        for (int i = 0; i < frames; ++i, ++n_) {
            const double t = static_cast<double>(n_) / rate_;
            const double beat = t * p.bpm / 60.0;
            const double inBeat = (beat - std::floor(beat)) * 60.0 / p.bpm;
            const int slot = static_cast<int>(std::floor(beat)) % 4;
            const int bar = static_cast<int>(std::floor(beat / 4.0));
            const double halfBeat = std::fmod(t, 30.0 / p.bpm);
            double both = 0.0;
            double side = 0.0;
            if (p.drums) {
                if (slot % 2 == 0) both += 0.8 * std::exp(-18.0 * inBeat) * std::sin(2.0 * kPi * (50.0 * inBeat + 4.0 * (1.0 - std::exp(-40.0 * inBeat))));
                if (slot % 2 == 1) both += std::exp(-22.0 * inBeat) * (0.35 * std::sin(2.0 * kPi * 190.0 * inBeat) + 0.4 * noise());
                both += 0.18 * std::exp(-70.0 * halfBeat) * noise();
            }
            if (p.riser) {
                const double x = static_cast<double>(i) / frames;
                const double hiss = noise();
                both += (0.05 + 0.5 * x * x) * (hiss - lastHiss_) * (0.4 + 0.6 * std::exp(-30.0 * std::fmod(t, (x < 0.5 ? 30.0 : 15.0) / p.bpm)));
                lastHiss_ = hiss;
            }
            static constexpr std::array<double, 4> kChords = {1.0, 1.3348, 1.4983, 0.8909};
            const double root = p.root * kChords[static_cast<size_t>(bar % 4)];
            if (p.bass) both += 0.3 * std::sin(phase(0, root)) + 0.1 * std::sin(phase(1, 2.0 * root));
            both += 0.07 * (std::sin(phase(2, 4.0 * root)) + std::sin(phase(3, 5.04 * root)) + std::sin(phase(4, 5.99 * root)));
            if (p.lead) {
                static constexpr std::array<double, 8> kLine = {8.0, 8.98, 10.08, 11.99, 10.08, 8.98, 16.0, 11.99};
                const double note = root * kLine[static_cast<size_t>(static_cast<int>(std::floor(beat)) % 8)] * (1.0 + 0.012 * std::sin(2.0 * kPi * 5.5 * t));
                glide_ += (note - glide_) * (1.0 - std::exp(-1.0 / (0.03 * rate_)));
                for (int h = 1; h <= 4; ++h) side += 0.16 / h * std::sin(h * phaseOf_[5]);
                phaseOf_[5] = std::fmod(phaseOf_[5] + 2.0 * kPi * glide_ / rate_, 2.0 * kPi);
            }
            out.push_back(static_cast<float>(p.level * (both + side)));
            out.push_back(static_cast<float>(p.level * (both + 0.3 * side)));
        }
    }

private:
    static constexpr double kPi = std::numbers::pi;
    double phase(size_t voice, double hz) { return phaseOf_[voice] = std::fmod(phaseOf_[voice] + 2.0 * kPi * hz / rate_, 2.0 * kPi); }
    double noise() { return static_cast<double>(static_cast<int32_t>(random_())) / 2147483648.0; }

    double rate_;
    int64_t n_ = 0;
    std::array<double, 6> phaseOf_{};
    double glide_ = 220.0;
    double lastHiss_ = 0.0;
    std::mt19937 random_{11};
};

// A SoundEngine, and the pair wired to its buffers. Each hop of the engine is one of theirs.
struct Listener {
    SoundEngine engine;
    Pair pair;
    int64_t seen = 0;
    bool gain = false;

    explicit Listener(int rate, AnalysisSettings settings = {}) : engine(rate, settings), pair(formatOf(engine), sourcesOf(engine)) {}

    static net::Format formatOf(const SoundEngine& e) { return {static_cast<float>(IN(e, SoundEngine, sampleRateHz_)), e.hopSamples()}; }
    static ops::Sources sourcesOf(const SoundEngine& e) {
        return {.flow = IN(e, SoundEngine, flow_),
                .tuning = IN(e, SoundEngine, tuningWire_),
                .slices = IN(e, SoundEngine, slices_),
                .punch = IN(e, SoundEngine, punch_),
                .power = IN(e, SoundEngine, power_),
                .attack = IN(e, SoundEngine, attack_),
                .meter = IN(e, SoundEngine, meterNow_),
                .rms = {&IN(e, SoundEngine, rms_), 1},
                .left = IN(e, SoundEngine, left_),
                .right = IN(e, SoundEngine, right_),
                .mag = IN(e, SoundEngine, mag_),
                .tilted = IN(e, SoundEngine, tilted_),
                .longMag = IN(e, SoundEngine, pitchMag_)};
    }

    void hop(const char* when) {
        if (engine.hopsRun() == seen) return;
        check(engine.hopsRun() == seen + 1, "the test sees every hop");
        seen = engine.hopsRun();
        pair.step({IN(engine, SoundEngine, written_), engine.hopSeconds()}, when);
        // The engine's own frame of the hop, but for what it puts in itself.
        GeodeSoundFrame own = engine.keptHop(0)->frame;
        GeodeSoundFrame ours{};
        pair.network.read(ours);
        ours.rms = own.rms;
        // Behind the gate the automatic gain keeps the beat's triggers back.
        if (gain) {
            ours.beat = own.beat;
            ours.downbeat = own.downbeat;
            ours.phrase = own.phrase;
        }
        Pair::sameFrames(own, ours, "in the engine's own frame");
    }
    // Interleaved stereo, cut where the hops end, and once inside each.
    void write(const std::vector<float>& pcm, const char* when) {
        size_t at = 0;
        const size_t frames = pcm.size() / 2;
        while (at < frames) {
            const auto left = static_cast<size_t>((engine.hopSamples() - IN(engine, SoundEngine, hopFill_)) << engine.halvings());
            const size_t n = std::min(left > 100 && at % 3 == 0 ? left / 2 : left, frames - at);
            engine.write(pcm.data() + 2 * at, static_cast<int>(n), 2);
            at += n;
            hop(when);
        }
    }
    // Nothing arrives: the engine feeds itself silence, under a hop at a time.
    void stall(double seconds) {
        const float dt = 0.9f * engine.hopSeconds();
        for (double t = 0.0; t < seconds; t += static_cast<double>(dt)) {
            engine.starve(dt);
            hop("in a stall");
        }
    }
    void reset() {
        engine.reset();
        pair.reset();
        seen = engine.hopsRun();
    }
    void boundary() {
        engine.trackBoundary();
        pair.newSong();
        pair.same("after a track boundary");
    }
};

void play(Listener& l, Band& band, const Part& part, const char* when) {
    std::vector<float> pcm;
    band.play(part, pcm, static_cast<int>(part.seconds * l.engine.sampleRateHz()));
    l.write(pcm, when);
}

void silence(Listener& l, double seconds) { l.write(std::vector<float>(2 * static_cast<size_t>(seconds * l.engine.sampleRateHz())), "in silence"); }

void testMusic(int rate) {
    Listener l(rate);
    Band band(rate);
    const Part verse{14.0, 124.0, 0.35, true, true, true, 55.0};
    const Part quiet{6.0, 124.0, 0.03, false, true, false, 55.0};
    const Part loud{16.0, 124.0, 0.9, true, true, true, 55.0};
    play(l, band, verse, "in the verse");
    play(l, band, quiet, "in the quiet");
    play(l, band, verse, "in the second verse");
    play(l, band, {15.5, 124.0, 0.5, false, false, false, 55.0, true}, "in the build");
    play(l, band, loud, "in the loud part");
    silence(l, 3.0);
    play(l, band, {8.0, 92.0, 0.5, true, false, true, 41.2}, "in another song");
    l.stall(1.6);
    play(l, band, {4.0, 92.0, 0.5, true, true, true, 41.2}, "after a stall");
    l.boundary();
    play(l, band, {5.0, 140.0, 0.6, true, true, true, 49.0}, "after a track boundary");
    l.reset();
    play(l, band, {5.0, 140.0, 0.6, true, true, true, 49.0}, "after a seek");

    // Tuning, changed while it plays; wild values are clamped by the engine.
    std::mt19937 random(static_cast<unsigned>(rate));
    for (int i = 0; i < 12; ++i) {
        std::array<float, GEODE_SOUND_TUNING_FLOATS> wire;
        GeodeSoundTuning tuning = SoundEngine::defaultTuning();
        std::memcpy(wire.data(), &tuning, sizeof tuning);
        for (float& v : wire) {
            const float by = static_cast<float>(random() % 1000) / 250.0f;
            if (random() % 2 == 0) v = random() % 8 == 0 ? 100.0f * (by - 2.0f) : v * by;
        }
        if (i % 4 == 3) wire[random() % wire.size()] = std::numeric_limits<float>::quiet_NaN();
        std::memcpy(&tuning, wire.data(), sizeof tuning);
        l.engine.setTuning(tuning);
        play(l, band, {1.3, 128.0, 0.4, true, true, i % 2 == 0, 61.7}, "with other tuning");
    }
    l.engine.setTuning(SoundEngine::defaultTuning());
    // A quiet room's music, lifted.
    l.gain = true;
    l.engine.setAutoGain(true);
    play(l, band, {8.0, 118.0, 0.01, true, true, true, 65.4}, "with the automatic gain");
    silence(l, 1.0);
    // Mono-ish noise at full scale and past it.
    std::vector<float> noise;
    for (int i = 0; i < 2 * rate; ++i) noise.push_back(static_cast<float>(static_cast<int32_t>(random())) / 1.0e9f);
    l.write(noise, "in noise");

    // All of it was put to the test: every float some hop filled with more than 0.
    std::string idle;
    size_t place = 0;
    for (const policy::Row& row : policy::kOutputs) {
        const bool other = std::string_view(row.name) == "rms" || row.params.norm == policy::Norm::Drawn || row.params.norm == policy::Norm::Told;
        for (int i = 0; i < row.count; ++i, ++place) {
            if (!other && !l.pair.moved[place]) idle += std::string(" ") + row.name;
        }
    }
    check(idle.empty(), "each field was other than 0 on some hop, but not:" + idle);
    check(l.pair.network.network().badValues() == 0, "no operator gave a value that is no number");
    std::printf("%6d Hz: %ld hops the same; a hop costs %.0f ns by hand, %.0f ns as a network\n", rate, l.pair.hops, l.pair.handNs / static_cast<double>(l.pair.hops),
                l.pair.networkNs / static_cast<double>(l.pair.hops));
}

// Random buffers: what no engine would hand over, at every window it can have, and hops up to a quarter of a second. (With
// one of over half a second Rhythm::estimateTempo reads before the start of its sums. The app's hop is 11 ms.)
void testRandom() {
    std::mt19937 random(3);
    const auto unit = [&] { return static_cast<float>(random() % 100001) / 100000.0f; };
    int runs = 0;
    for (const float rate : {8000.0f, 16000.0f, 44100.0f, 48000.0f, 88199.0f, 192000.0f}) {
        for (int size = 256; size <= 16384; size *= 2) {
            for (const int overlap : {1, 4, size}) {
                if (static_cast<float>(size / overlap) > 0.25f * rate) continue;
                const auto n = static_cast<size_t>(size);
                std::vector<float> flow(ops::flow::kWidth), tuning(ops::kTuningWidth), slices(ops::slice::kWidth), punch(ops::slice::kWidth),
                    power(Rhythm::kBands), attack(ops::Attacks::kReportWidth), meter(ops::Drive::kMeterWidth), rms(1), left(n), right(n), mag(n / 2 + 1), tilted(n / 2 + 1), longMag(n + 1);
                const GeodeSoundTuning defaults = SoundEngine::defaultTuning();
                std::memcpy(tuning.data(), &defaults, sizeof defaults);
                const net::Format format{rate, size / overlap};
                Pair pair(format, {flow, tuning, slices, punch, power, attack, meter, rms, left, right, mag, tilted, longMag});
                const int hops = std::min(60, 200000 / size);
                for (int h = 1; h <= hops; ++h) {
                    for (float& v : flow) v = random() % 5 == 0 ? 1.0f : 0.0f;
                    flow[ops::flow::kAllowed] = random() % 5 == 0 ? 0.0f : 1.0f;
                    const float loud = random() % 4 == 0 ? 0.0f : unit();
                    for (std::vector<float>* set : {&slices, &punch, &power, &attack, &meter, &rms, &mag, &tilted, &longMag}) {
                        for (float& v : *set) v = loud * unit() * unit();
                    }
                    for (float& v : left) v = loud * (2.0f * unit() - 1.0f);
                    for (float& v : right) v = loud * (2.0f * unit() - 1.0f);
                    pair.step({static_cast<int64_t>(h) * format.hop, static_cast<float>(format.hop) / rate}, "on random buffers");
                    if (random() % 40 == 0) pair.reset();
                    if (random() % 40 == 0) pair.newSong();
                }
                ++runs;
            }
        }
    }
    std::printf("random buffers: %d windows and hops the same\n", runs);
}

// ---- the file and its C++

std::string slurp(const char* path) {
    std::ifstream in(path, std::ios::binary);
    std::stringstream all;
    all << in.rdbuf();
    return all.str();
}

// A document as the C++ that makes it. The words in one are ids and names: nothing to escape (validId), but a choice's.
std::string written(const net::Document& d, const std::string& from) {
    const auto quoted = [](const std::string& s) {
        check(s.find_first_of("\"\\\n") == std::string::npos, "a word the .inc can hold: " + s);
        return "\"" + s + "\"";
    };
    std::string out = "// Made from " + from + " by default_analysis_test --write: edit that, not this.\n";
    out += ".name = " + quoted(d.name) + ",\n.nodes = {\n";
    for (const net::Document::Node& node : d.nodes) {
        out += "    {" + quoted(node.id) + ", " + quoted(node.type) + ", {";
        for (size_t i = 0; i < node.in.size(); ++i) out += (i > 0 ? ", {" : "{") + quoted(node.in[i].from) + (node.in[i].before ? ", true}" : ", false}");
        out += "}, {";
        for (size_t i = 0; i < node.settings.size(); ++i) {
            const auto& value = node.settings[i].value;
            out += (i > 0 ? ", {" : "{") + quoted(node.settings[i].key) + ", ";
            if (const double* number = std::get_if<double>(&value)) {
                char digits[40];
                std::snprintf(digits, sizeof digits, "double{%.17g}", *number);
                out += digits;
            } else if (const bool* flag = std::get_if<bool>(&value)) {
                out += *flag ? "true" : "false";
            } else {
                out += "std::string(" + quoted(std::get<std::string>(value)) + ")";
            }
            out += "}";
        }
        out += "}},\n";
    }
    out += "},\n.publish = {\n";
    for (const net::Document::Publish& p : d.publish) out += "    {" + quoted(p.name) + ", " + quoted(p.from) + "},\n";
    out += "},\n.frame = {\n";
    for (const net::Document::Fill& f : d.frame) {
        out += "    {{";
        for (size_t i = 0; i < f.fields.size(); ++i) out += (i > 0 ? ", " : "") + quoted(f.fields[i]);
        out += "}, " + quoted(f.channel) + "},\n";
    }
    return out + "},\n";
}

std::string nameOf(const char* path) { return std::string(path).substr(std::string_view(path).find_last_of('/') + 1); }

// A network of the engine's own buffers, configured at `rate`: what it gives out, and how wide each is.
struct Laid {
    std::vector<float> mag = std::vector<float>(1025), fine = std::vector<float>(2049), flow = std::vector<float>(ops::flow::kWidth);
    net::Network network;
    explicit Laid(const std::shared_ptr<const net::Program>& program, int rate) : network(program) {
        net::Error error;
        const std::array<net::Given, 3> given{{{"longMag", fine}, {"mag", mag}, {"flow", flow}}};
        check(network.configure({static_cast<float>(rate), 512}, error, given), "the music network runs at " + std::to_string(rate) + ": " + error.text());
    }
};

// The rows of MusicChannels.inc: what a sound graph may name.
std::string rowsOf(const net::Document& document, const std::string& from) {
    net::Error error;
    const auto program = net::compile(document, error);
    check(program != nullptr, "the music network compiles: " + error.text());
    if (program == nullptr) return {};
    const Laid laid(program, 48000);
    std::string out = "// Made from " + from + " by default_analysis_test --write: edit that, not this.\n";
    for (size_t i = 0; i < laid.network.channels().size(); ++i) {
        const net::Network::Channel& c = laid.network.channels()[i];
        const net::Program::Wire& wire = program->published[i].from;
        std::string_view names = net::channelNames(*program->ops[static_cast<size_t>(wire.op)].type, wire.output);
        if (!names.empty()) names = net::wordsFrom(names, wire.first, c.width);
        out += "{\"" + std::string(c.name) + "\", " + std::to_string(c.offset) + ", " + std::to_string(c.width) + ", \"" + std::string(names) + "\"},\n";
    }
    return out;
}

void testMusicDocument(const char* json, const char* inc, const char* channels) {
    net::Error error;
    const std::optional<net::Document> file = net::parse(slurp(json), error);
    check(file.has_value(), "the music file reads: " + error.text());
    if (!file) return;
    const std::string advice = std::string(" is not what ") + json + " says: run default_analysis_test --write with the three, and build again";
    check(written(*file, nameOf(json)) == slurp(inc) && written(net::musicDocument(), "") == written(*file, ""), inc + advice);
    check(rowsOf(*file, nameOf(json)) == slurp(channels), channels + advice);
    check(file->frame.empty(), "it fills no frame field: nothing a style or a graph asks for changes the frame");
    for (const int rate : {8000, 22050, 44100, 48000, 88000}) {
        const Laid laid(net::musicProgram(), rate);
        check(laid.network.published().size() == static_cast<size_t>(kMusicValues) && laid.network.channels().size() == kMusicChannels.size(),
              "as many values at every rate");
        for (size_t i = 0; i < std::min(laid.network.channels().size(), kMusicChannels.size()); ++i) {
            const net::Network::Channel& c = laid.network.channels()[i];
            check(c.name == kMusicChannels[i].name && c.offset == kMusicChannels[i].at && c.width == kMusicChannels[i].width, "each where the table has it");
        }
    }
}

void testDocument(const char* json, const char* inc) {
    net::Error error;
    const std::optional<net::Document> file = net::parse(slurp(json), error);
    check(file.has_value(), "the file reads: " + error.text());
    if (!file) return;
    check(net::compile(*file, error) != nullptr, "and compiles: " + error.text());
    const bool same = written(*file, nameOf(json)) == slurp(inc) && written(net::defaultDocument(), "") == written(*file, "");
    check(same, std::string(inc) + " is not what " + json + " says: run default_analysis_test --write with the two, and build again");
    // A channel that has a name fills the field of that name, so no two fields can be swapped.
    const auto program = net::defaultProgram();
    check(program != nullptr && program == net::defaultProgram(), "one program for every engine");
    if (!program) return;
    check(program->ops.size() == file->nodes.size(), "every node is used");
    for (const net::Program::Fill& fill : program->frame) {
        const net::Program::Published& from = program->published[static_cast<size_t>(fill.channel)];
        const std::string_view names = net::channelNames(*program->ops[static_cast<size_t>(from.from.op)].type, from.from.output);
        for (size_t i = 0; i < fill.fields.size() && !names.empty(); ++i) {
            const std::string_view name = net::wordAt(names, fill.first + static_cast<int>(i));
            check(name == fill.fields[i]->name, "channel " + std::string(name) + " fills " + fill.fields[i]->name);
        }
    }
}

}  // namespace

int main(int argc, char** argv) {
    const bool write = argc > 1 && std::string_view(argv[1]) == "--write";
    // The three of the music network after the two of the default one; --write takes either.
    if (write ? argc != 4 && argc != 5 : argc != 6) {
        std::printf("default_analysis_test default-network.json DefaultNetwork.inc music-network.json MusicNetwork.inc MusicChannels.inc\n"
                    "default_analysis_test --write default-network.json DefaultNetwork.inc\n"
                    "default_analysis_test --write music-network.json MusicNetwork.inc MusicChannels.inc\n");
        return 2;
    }
    if (write) {
        net::Error error;
        const std::optional<net::Document> file = net::parse(slurp(argv[2]), error);
        if (!file || net::compile(*file, error) == nullptr) {
            std::printf("%s: %s\n", argv[2], error.text().c_str());
            return 1;
        }
        std::ofstream(argv[3], std::ios::binary) << written(*file, nameOf(argv[2]));
        if (argc == 5) std::ofstream(argv[4], std::ios::binary) << rowsOf(*file, nameOf(argv[2]));
        return 0;
    }
    testDocument(argv[1], argv[2]);
    testMusicDocument(argv[3], argv[4], argv[5]);
    for (const int rate : {44100, 48000, 96000}) testMusic(rate);
    testRandom();
    if (failures > 0) {
        std::printf("%d failed\n", failures);
        return 1;
    }
    std::printf("default analysis: ok\n");
    return 0;
}
