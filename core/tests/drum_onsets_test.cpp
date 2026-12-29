// Host test for the drum onsets operator (core/sound/ops/DrumOnsets):
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/drum_onsets_test.cpp core/sound/Fft.cpp
//       core/sound/Pffft.cpp -o drum_onsets_test
//
// Synthetic drums through the real FFT, windowed and scaled as the sound engine does it: each drum fires its own
// lane, once and soon, alone and under loud held music; a kick's click is no snare; held, wobbling and slowly
// growing sound fires nothing; harder hits read higher; and the volume, the sample rate and the hop change none of
// it. A broken hop leaves no trace, a threshold may move while a hit is measured, and a small FFT still hears its kicks. The hits are unevenly spaced, so nothing here could be found by expecting a beat.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <limits>
#include <numbers>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/ops/DrumOnsets.hpp"

using geode::sound::ops::DrumOnsets;
using geode::sound::ops::SpectrumSpec;

namespace {

int failures = 0;

#define CHECK(cond, ...)                                               \
    do {                                                               \
        if (!(cond)) {                                                 \
            failures++;                                                \
            std::printf("FAIL %s:%d %s: ", __FILE__, __LINE__, #cond); \
            std::printf(__VA_ARGS__);                                  \
            std::printf("\n");                                         \
        }                                                              \
    } while (0)

constexpr double kTau = 2.0 * std::numbers::pi;
constexpr int kSize = 2048;
constexpr std::array<const char*, 3> kNames = {"kick", "snare", "hat"};

// A mono signal by time in seconds.
using Signal = std::function<double(double)>;

struct Hit {
    double t;  // the end of the hop it was reported on
    float strength;
};

struct Run {
    std::array<std::vector<Hit>, 3> hits;
    std::array<float, 3> maxFlux{};
    bool finite = true;
    bool inRange = true;
    std::vector<DrumOnsets::Out> outs;
};

// White noise that is the same at a given time whatever the rate, so a drum is the same drum at each: a fixed
// 48 kHz sequence, read by linear interpolation.
double noiseAt(double t, uint32_t seed) {
    const auto value = [seed](int64_t i) {
        uint32_t h = static_cast<uint32_t>(i) * 2654435761u ^ seed * 40503u;
        h = (h ^ (h >> 15)) * 2246822519u;
        h = (h ^ (h >> 13)) * 3266489917u;
        h ^= h >> 16;
        return static_cast<double>(h) / 2147483648.0 - 1.0;
    };
    const double x = t * 48000.0;
    const auto i = static_cast<int64_t>(std::floor(x));
    const double f = x - static_cast<double>(i);
    return (1.0 - f) * value(i) + f * value(i + 1);
}

// The samples through a Hann window and the FFT at the engine's scale, hop by hop, into `op`. A hop whose whole
// window is digital silence is a silent one.
Run play(DrumOnsets& op, const Signal& signal, double seconds, int rate, int hop = 512, int size = kSize,
         const std::function<void(const DrumOnsets::Out&)>& after = {}) {
    geode::sound::Fft fft(size);
    std::vector<float> window(static_cast<size_t>(size));
    std::vector<float> ring(window.size(), 0.0f);
    std::vector<float> windowed(window.size());
    std::vector<float> mag(window.size() / 2 + 1);
    for (int i = 0; i < size; i++) {
        window[static_cast<size_t>(i)] = static_cast<float>(0.5 - 0.5 * std::cos(kTau * i / size));
    }
    Run run;
    int64_t at = 0;
    while (static_cast<double>(at) < seconds * rate) {
        std::move(ring.begin() + hop, ring.end(), ring.begin());
        for (int i = 0; i < hop; i++) ring[static_cast<size_t>(size - hop + i)] = static_cast<float>(signal(static_cast<double>(at + i) / rate));
        at += hop;
        bool silent = true;
        for (size_t i = 0; i < windowed.size(); i++) {
            windowed[i] = ring[i] * window[i];
            silent = silent && ring[i] == 0.0f;
        }
        fft.magnitudes(windowed.data(), mag.data());
        for (float& m : mag) m *= 4.0f / static_cast<float>(size);
        DrumOnsets::Out out;
        op.step(mag.data(), silent, out);
        for (size_t l = 0; l < 3; l++) {
            run.finite = run.finite && std::isfinite(out.flux[l]) && std::isfinite(out.hit[l]) && std::isfinite(out.secondsSince[l]);
            run.inRange = run.inRange && out.flux[l] >= 0.0f && out.hit[l] >= 0.0f && out.hit[l] <= 1.0f &&
                          out.secondsSince[l] >= 0.0f && out.secondsSince[l] <= DrumOnsets::kLongAgo;
            run.maxFlux[l] = std::max(run.maxFlux[l], out.flux[l]);
            if (out.hit[l] > 0.0f) run.hits[l].push_back({static_cast<double>(at) / rate, out.hit[l]});
        }
        run.outs.push_back(out);
        if (after) after(out);
    }
    return run;
}

Run play(const Signal& signal, double seconds, int rate, int hop = 512, int size = kSize) {
    DrumOnsets op;
    op.configure({static_cast<float>(rate), size, static_cast<float>(hop) / static_cast<float>(rate)});
    return play(op, signal, seconds, rate, hop, size);
}

double tone(double hz, double t) { return std::sin(kTau * hz * t); }

// 0 to 1 over `seconds`, a raised cosine.
double rise(double t, double seconds) { return t <= 0.0 ? 0.0 : t >= seconds ? 1.0 : 0.5 - 0.5 * std::cos(std::numbers::pi * t / seconds); }

// The drums, `t` seconds after the stroke. The kick falls from 110 to 50 Hz; `click` is its beater, a short burst
// of noise with a knock at 220 Hz, which is what a snare's two bands would hear of it.
double kick(double t, double click = 0.0) {
    if (t < 0.0 || t > 0.6) return 0.0;
    const double body = std::sin(kTau * (50.0 * t + 60.0 * 0.03 * (1.0 - std::exp(-t / 0.03)))) * std::exp(-t / 0.12);
    return 0.6 * body * rise(t, 0.003) + click * (0.12 * noiseAt(t, 7) + 0.12 * tone(220.0, t)) * std::exp(-t / 0.01);
}
// Its body sits between the chord's notes below: on top of a held one the two waves can cancel and it shows late.
double snare(double t) {
    if (t < 0.0 || t > 0.4) return 0.0;
    return 0.3 * tone(228.0, t) * std::exp(-t / 0.06) * rise(t, 0.001) + 0.25 * noiseAt(t, 3) * std::exp(-t / 0.05);
}
// Noise with its lows taken out by a second difference.
double hat(double t) {
    if (t < 0.0 || t > 0.2) return 0.0;
    constexpr double d = 1.0 / 24000.0;
    return 0.04 * (noiseAt(t, 5) - 2.0 * noiseAt(t + d, 5) + noiseAt(t + 2.0 * d, 5)) * std::exp(-t / 0.02);
}

// A loud held chord with partials to a few kHz, faded in slowly.
double chord(double t) {
    double v = 0.0;
    for (double f : {130.8, 164.8, 196.0, 261.6}) {
        for (int h = 1; h <= 12; h++) v += tone(f * h, t) / h;
    }
    return 0.12 * rise(t, 1.0) * v;
}

// Uneven spacing. The first is after the chord's fade-in.
constexpr std::array<double, 5> kKicks = {1.50, 2.27, 3.41, 4.10, 5.23};
constexpr std::array<double, 4> kSnares = {1.89, 2.93, 3.77, 4.71};
constexpr std::array<double, 7> kHats = {1.70, 2.08, 2.52, 3.17, 3.59, 4.40, 4.96};
constexpr double kEnd = 5.8;

double kit(double t) {
    double v = 0.0;
    for (double at : kKicks) v += kick(t - at);
    for (double at : kSnares) v += snare(t - at);
    for (double at : kHats) v += hat(t - at);
    return v;
}

// From the stroke to the report: the attack has to reach into the window far enough to show (up to ~25 ms), the
// crossing waits for a hop, and then the report for its measurement.
double latest(double hopSeconds) { return 0.025 + hopSeconds + DrumOnsets::kMeasureSeconds + 0.5 * hopSeconds; }

template <size_t N>
void checkLane(const Run& run, size_t lane, const std::array<double, N>& strokes, double hopSeconds, const char* what) {
    for (double at : strokes) {
        const auto n = std::count_if(run.hits[lane].begin(), run.hits[lane].end(),
                                     [&](const Hit& h) { return h.t >= at && h.t <= at + latest(hopSeconds); });
        CHECK(n == 1, "%s: %s at %.2f s: %d hits", what, kNames[lane], at, static_cast<int>(n));
    }
}

void testEachDrumFiresItsLane() {
    for (int rate : {44100, 48000}) {
        const double hop = 512.0 / rate;
        const Run run = play(kit, kEnd, rate);
        checkLane(run, 0, kKicks, hop, "kit");
        checkLane(run, 1, kSnares, hop, "kit");
        checkLane(run, 2, kHats, hop, "kit");
        CHECK(run.hits[0].size() == kKicks.size(), "%d Hz: %zu kicks", rate, run.hits[0].size());
        CHECK(run.hits[1].size() == kSnares.size(), "%d Hz: %zu snares", rate, run.hits[1].size());
        // The snare's noise is in the hat's band too, so its strokes may show there; nothing else may.
        CHECK(run.hits[2].size() <= kHats.size() + kSnares.size(), "%d Hz: %zu hats", rate, run.hits[2].size());
        CHECK(run.finite && run.inRange, "every output in its range");
    }
}

// The core idea: held sound makes no flux, so drums show under music that is far louder than they are in their bands.
void testDrumsUnderALoudChord() {
    for (int rate : {44100, 48000}) {
        const double hop = 512.0 / rate;
        const Run alone = play(chord, kEnd, rate);
        for (size_t l = 0; l < 3; l++) {
            const auto late = std::count_if(alone.hits[l].begin(), alone.hits[l].end(), [](const Hit& h) { return h.t > 1.1; });
            CHECK(late == 0, "%d Hz: the held chord fired %d %s", rate, static_cast<int>(late), kNames[l]);
        }
        const Run run = play([](double t) { return chord(t) + kit(t); }, kEnd, rate);
        checkLane(run, 0, kKicks, hop, "under a chord");
        checkLane(run, 1, kSnares, hop, "under a chord");
        checkLane(run, 2, kHats, hop, "under a chord");
    }
}

// A kick with a hard beater puts body and noise into the snare's bands at once. The snare lane sees it (its flux
// is past the threshold), and still says no.
void testAKickClickIsNoSnare() {
    const Run run = play([](double t) {
        double v = 0.0;
        for (double at : kKicks) v += kick(t - at, 1.0);
        return v;
    }, kEnd, 48000);
    checkLane(run, 0, kKicks, 512.0 / 48000, "clicky kick");
    CHECK(run.maxFlux[1] > DrumOnsets::kThreshold[1], "the click does reach the snare lane: %.2f", static_cast<double>(run.maxFlux[1]));
    CHECK(run.hits[1].empty(), "%zu snares from kicks", run.hits[1].size());
}

// Turned down 12, 24 and 36 dB, the same hits on the same hops with the same strengths. With a fixed gain in the
// log instead of the level, the snare and hat go missing here.
void testVolumeChangesNothing() {
    const auto mix = [](double t) { return chord(t) + kit(t); };
    const Run loud = play(mix, kEnd, 48000);
    for (double db : {-12.0, -24.0, -36.0}) {
        const double gain = std::pow(10.0, db / 20.0);
        const Run run = play([&](double t) { return gain * mix(t); }, kEnd, 48000);
        for (size_t l = 0; l < 3; l++) {
            // The very start may differ: a fade-in passes the level's floor later when it is quieter.
            const auto after = [](const std::vector<Hit>& all) {
                std::vector<Hit> out;
                for (const Hit& h : all) if (h.t > 1.2) out.push_back(h);
                return out;
            };
            const std::vector<Hit> a = after(loud.hits[l]);
            const std::vector<Hit> b = after(run.hits[l]);
            CHECK(!a.empty() && a.size() == b.size(), "%.0f dB: %zu %s, not %zu", db, b.size(), kNames[l], a.size());
            for (size_t i = 0; i < std::min(a.size(), b.size()); i++) {
                CHECK(a[i].t == b[i].t && std::fabs(a[i].strength - b[i].strength) < 0.02f, "%.0f dB: %s %zu at %.3f s %.2f, not %.3f s %.2f",
                      db, kNames[l], i, b[i].t, static_cast<double>(b[i].strength), a[i].t, static_cast<double>(a[i].strength));
            }
        }
    }
}

// Harder strokes read higher: 12 dB apart, every loud one over every soft one wherever they sit on the hops; 6 dB
// apart, on average (a single pair can swap: where the hop falls in the attack is worth a few dB).
void testStrengthRanks() {
    const std::array<double (*)(double), 3> drums = {[](double t) { return kick(t); }, snare, hat};
    for (size_t l = 0; l < 3; l++) {
        // Loud, soft, middle, soft, loud, middle.
        constexpr std::array<double, 6> gains = {1.0, 0.25, 0.5, 0.25, 1.0, 0.5};
        const Run run = play([&](double t) {
            double v = 0.2 * chord(t);
            for (size_t i = 0; i < gains.size(); i++) v += gains[i] * drums[l](t - (1.5 + 0.7313 * static_cast<double>(i)));
            return v;
        }, 6.2, 48000);
        std::array<float, 6> s{};
        for (size_t i = 0; i < gains.size(); i++) {
            const double at = 1.5 + 0.7313 * static_cast<double>(i);
            for (const Hit& h : run.hits[l]) if (h.t >= at && h.t <= at + latest(512.0 / 48000)) s[i] = h.strength;
        }
        const float soft = s[1] + s[3];
        const float middle = s[2] + s[5];
        const float loud = s[0] + s[4];
        const bool apart = std::max(s[1], s[3]) < std::min(s[0], s[4]);
        CHECK(apart && soft > 0.0f && soft < middle && middle < loud, "%s strengths, loud soft middle soft loud middle: %.2f %.2f %.2f %.2f %.2f %.2f", kNames[l],
              static_cast<double>(s[0]), static_cast<double>(s[1]), static_cast<double>(s[2]), static_cast<double>(s[3]),
              static_cast<double>(s[4]), static_cast<double>(s[5]));
    }
}

// What must not fire: a crescendo, a vibrato a semitone wide, steady noise.
void testSlowSoundIsNoDrum() {
    const std::array<std::pair<const char*, Signal>, 3> sounds = {{
        {"a crescendo", [](double t) { return std::pow(10.0, (-40.0 + 34.0 * std::clamp((t - 1.0) / 4.0, 0.0, 1.0)) / 20.0) * chord(t); }},
        {"a vibrato", [](double t) {
             double v = 0.0;
             for (int h = 1; h <= 16; h++) v += std::sin(h * (kTau * 440.0 * t + 440.0 * 0.03 * std::sin(kTau * 6.0 * t) / 6.0)) / h;
             return 0.3 * rise(t, 1.0) * v;
         }},
        {"steady noise", [](double t) { return 0.2 * rise(t, 1.0) * noiseAt(t, 11); }},
    }};
    for (int rate : {44100, 48000}) {
        for (const auto& [what, signal] : sounds) {
            const Run run = play(signal, 6.0, rate);
            CHECK(run.finite && run.inRange, "%s: outputs in range", what);
            for (size_t l = 0; l < 3; l++) {
                const auto late = std::count_if(run.hits[l].begin(), run.hits[l].end(), [](const Hit& h) { return h.t > 1.1; });
                CHECK(late == 0, "%d Hz: %s fired %d %s, flux to %.2f", rate, what, static_cast<int>(late), kNames[l], static_cast<double>(run.maxFlux[l]));
            }
        }
    }
}

// Silence rests at 0. Sound that comes back slowly fires nothing; a drum out of the silence fires.
void testSilence() {
    const Run quiet = play([](double) { return 0.0; }, 2.0, 48000);
    CHECK(quiet.maxFlux[0] == 0.0f && quiet.maxFlux[1] == 0.0f && quiet.maxFlux[2] == 0.0f, "silence has no flux");
    CHECK(quiet.outs.back().secondsSince[0] == DrumOnsets::kLongAgo, "no hit yet reads as long ago");
    const auto paused = [](double t) { return t < 3.0 ? chord(t) : t < 4.0 ? 0.0 : rise(t - 4.0, 1.0) * chord(t); };
    const Run back = play(paused, 6.0, 48000);
    for (size_t l = 0; l < 3; l++) {
        const auto n = std::count_if(back.hits[l].begin(), back.hits[l].end(), [](const Hit& h) { return h.t > 3.1; });
        CHECK(n == 0, "a fade back in from silence fired %d %s", static_cast<int>(n), kNames[l]);
    }
    const Run drum = play([](double t) { return t < 3.0 ? chord(t) : kick(t - 4.0); }, 5.0, 48000);
    const auto n = std::count_if(drum.hits[0].begin(), drum.hits[0].end(), [](const Hit& h) { return h.t > 4.0 && h.t < 4.06; });
    CHECK(n == 1, "a kick out of silence: %d hits", static_cast<int>(n));
    // The time since a hit: 0 on its hop, then seconds.
    if (n == 1) CHECK(std::fabs(drum.outs.back().secondsSince[0] - 0.96f) < 0.04f, "seconds since the kick: %.2f",
                      static_cast<double>(drum.outs.back().secondsSince[0]));
}

void testResetIsFresh() {
    const SpectrumSpec spec{48000.0f, kSize, 512.0f / 48000.0f};
    const auto mix = [](double t) { return chord(t) + kit(t); };
    DrumOnsets used;
    used.configure(spec);
    play(used, [](double t) { return 0.7 * noiseAt(t, 1) + kit(t); }, 2.6, 48000);
    used.reset();
    DrumOnsets fresh;
    fresh.configure(spec);
    const Run a = play(used, mix, 3.0, 48000);
    const Run b = play(fresh, mix, 3.0, 48000);
    bool same = a.outs.size() == b.outs.size();
    for (size_t i = 0; same && i < a.outs.size(); i++) {
        same = a.outs[i].flux == b.outs[i].flux && a.outs[i].hit == b.outs[i].hit && a.outs[i].secondsSince == b.outs[i].secondsSince;
    }
    CHECK(same, "after reset() every output is a fresh operator's");
}

// The times are seconds: with half the hop, or at half the rate, the same drums at the same times.
void testHopAndRate() {
    const auto mix = [](double t) { return 0.3 * chord(t) + kit(t); };
    for (const auto& [rate, hop] : {std::pair{48000, 256}, {44100, 256}, {22050, 256}}) {
        const Run run = play(mix, kEnd, rate, hop);
        const double hopSeconds = static_cast<double>(hop) / rate;
        // At 22050 Hz the window is 93 ms long, so an attack takes twice as long to show.
        const double slack = rate < 30000 ? 0.03 : 0.0;
        checkLane(run, 0, kKicks, hopSeconds + slack, "another hop");
        checkLane(run, 1, kSnares, hopSeconds + slack, "another hop");
        checkLane(run, 2, kHats, hopSeconds + slack, "another hop");
    }
    // A rate whose spectrum ends below the hat's band has no hats, and nothing breaks.
    const Run low = play(kit, 3.0, 11025);
    CHECK(low.finite && low.hits[2].empty() && low.maxFlux[2] == 0.0f, "no band, no hats");
}

// Every FFT the engine may be set to hears the kicks, also where no bin lies inside the kick's band.
void testSmallFfts() {
    for (int size : {1024, 512, 256}) {
        const Run run = play(kit, kEnd, 48000, 256, size);
        CHECK(run.finite && run.inRange, "%d samples: every output in its range", size);
        for (double at : kKicks) {
            const bool heard = std::any_of(run.hits[0].begin(), run.hits[0].end(), [&](const Hit& h) { return h.t >= at && h.t <= at + 0.05; });
            CHECK(heard, "%d samples: no kick at %.2f s", size, at);
        }
    }
}

// A hop no audio can make is as quiet as silence, and the hops after it read exactly as if it had never come.
void testABrokenHopLeavesNoTrace() {
    const SpectrumSpec spec{48000.0f, kSize, 512.0f / 48000.0f};
    const auto bins = static_cast<size_t>(spec.bins());
    for (const float bad : {std::nanf(""), std::numeric_limits<float>::infinity(), 1e30f, 40.0f}) {
        DrumOnsets hurt;
        DrumOnsets whole;
        hurt.configure(spec);
        whole.configure(spec);
        std::vector<float> mag(bins);
        int hits = 0;
        for (int h = 0; h < 300; h++) {
            // Low noise with a burst in every band now and then.
            const float loud = h % 37 < 4 ? 0.02f : 0.001f;
            for (size_t k = 0; k < bins; k++) mag[k] = loud * static_cast<float>(1.0 + 0.5 * noiseAt(h + static_cast<double>(k) / 48000.0, 13));
            DrumOnsets::Out a;
            DrumOnsets::Out b;
            if (h % 37 == 20) {
                std::vector<float> broken = mag;
                broken[3] = broken[100] = bad;
                hurt.step(broken.data(), false, a);
                CHECK(a.flux == decltype(a.flux){} && a.hit == decltype(a.hit){}, "a hop of %g is quiet", static_cast<double>(bad));
            }
            hurt.step(mag.data(), false, a);
            whole.step(mag.data(), false, b);
            CHECK(a.flux == b.flux && a.hit == b.hit, "after a hop of %g, hop %d differs: %.3f, not %.3f", static_cast<double>(bad), h,
                  static_cast<double>(a.flux[0]), static_cast<double>(b.flux[0]));
            hits += a.hit[DrumOnsets::kHat] > 0.0f;
        }
        CHECK(hits >= 5, "%d bursts heard", hits);
    }
}

// The threshold moved on every hop, between the ends of the user's setting: a hit crosses one and is reported under
// another, and still reads 0.1 to 1.
void testAThresholdThatMoves() {
    for (const int first : {0, 1}) {
        DrumOnsets op;
        op.configure({48000.0f, kSize, 512.0f / 48000.0f});
        int hop = first;
        int hits = 0;
        play(op, [](double t) { return chord(t) + kit(t); }, kEnd, 48000, 512, kSize, [&](const DrumOnsets::Out& out) {
            for (const float hit : out.hit) {
                CHECK(hit == 0.0f || (hit >= 0.0999f && hit <= 1.0f), "a hit of %.3f", static_cast<double>(hit));
                hits += hit != 0.0f;
            }
            const float scale = ++hop % 2 == 0 ? 0.4f : 2.3f;
            op.setThresholdScale({scale, scale, scale});
        });
        CHECK(hits >= 10, "%d hits heard", hits);
    }
}

// A song 24 dB under the last one, after a pause: its kicks are heard from the first on when it is said to be new.
void testAQuieterNewSong() {
    DrumOnsets op;
    op.configure({48000.0f, kSize, 512.0f / 48000.0f});
    play(op, [](double t) { return chord(t) + kit(t); }, 4.0, 48000);
    play(op, [](double) { return 0.0; }, 2.0, 48000);
    op.newSong();
    const Run run = play(op, [](double t) { return 0.063 * kit(t + 1.0); }, kEnd - 1.0, 48000);
    for (double at : kKicks) {
        const bool heard = std::any_of(run.hits[0].begin(), run.hits[0].end(), [&](const Hit& h) { return h.t >= at - 1.0 && h.t <= at - 1.0 + 0.06; });
        CHECK(heard, "the quieter song's kick at %.2f s", at);
    }
}

void testBeforeConfigure() {
    DrumOnsets op;
    const std::vector<float> mag(kSize / 2 + 1, 0.1f);
    DrumOnsets::Out out;
    out.flux[0] = out.hit[0] = 9.0f;
    op.step(mag.data(), false, out);
    CHECK(out.flux[0] == 0.0f && out.hit[0] == 0.0f && out.secondsSince[0] == DrumOnsets::kLongAgo, "at rest before configure()");
}

}  // namespace

int main() {
    testEachDrumFiresItsLane();
    testDrumsUnderALoudChord();
    testAKickClickIsNoSnare();
    testVolumeChangesNothing();
    testStrengthRanks();
    testSlowSoundIsNoDrum();
    testSilence();
    testResetIsFresh();
    testHopAndRate();
    testSmallFfts();
    testABrokenHopLeavesNoTrace();
    testAThresholdThatMoves();
    testAQuieterNewSong();
    testBeforeConfigure();
    if (failures == 0) std::printf("drum_onsets_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
