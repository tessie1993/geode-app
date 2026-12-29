// Host test for the sound engine's event operators (core/sound/ops: Drums, Attacks, Events, Melody, Clocks, Drive),
// header only, so nothing else is linked:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/ops_events_test.cpp -o ops_events_test
//
// Each is a section of SoundEngine::analyse() behind a port list. Checked here: what the ports promise (wrong widths
// refused, every channel written and finite, a reset as good as new) and what crosses from one hop or one operator to
// the next, which is where a cut can go wrong: the previous hop's drive and silence, a kick's click a hop before the
// snare's, the one random sequence, the spectrum that may be stale.
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <limits>
#include <span>
#include <vector>

#include "sound/ops/Attacks.hpp"
#include "sound/ops/Clocks.hpp"
#include "sound/ops/Drive.hpp"
#include "sound/ops/Drums.hpp"
#include "sound/ops/Events.hpp"
#include "sound/ops/Melody.hpp"

using namespace geode::sound::ops;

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

constexpr Format kFormat{48000.0f, 512};
constexpr float kDt = 512.0f / 48000.0f;
constexpr int kLongBins = 2049;

using Channels = std::vector<std::vector<float>>;

std::vector<float> flowOf(bool open, bool allowed = true) {
    std::vector<float> f(flow::kWidth, 0.0f);
    f[flow::kSilent] = open ? 0.0f : 1.0f;
    f[flow::kAllowed] = open && allowed ? 1.0f : 0.0f;
    return f;
}

// GeodeSoundTuning's documented defaults, for the slots these operators read.
std::vector<float> tuningDefaults() {
    std::vector<float> t(kTuningWidth, 0.0f);
    const std::array<float, 3> drum = {0.6f, 0.5f, 0.5f};
    const std::array<float, 3> decay = {0.18f, 0.15f, 0.08f};
    for (size_t i = 0; i < 3; i++) {
        t[GEODE_SOUND_TUNING_DRUM + i] = drum[i];
        t[GEODE_SOUND_TUNING_DRUM_DECAY + i] = decay[i];
    }
    t[GEODE_SOUND_TUNING_SPEED] = 1.0f;
    t[GEODE_SOUND_TUNING_ONSET_THRESHOLD] = 2.0f;
    t[GEODE_SOUND_TUNING_HARD_CUT_LEVEL] = 2.5f;
    t[GEODE_SOUND_TUNING_HARD_CUT_HALF_LIFE] = 60.0f;
    t[GEODE_SOUND_TUNING_PITCH_THRESHOLD] = 0.35f;
    t[GEODE_SOUND_TUNING_NOTE_HOLD] = 0.08f;
    t[GEODE_SOUND_TUNING_SILENCE_DB] = -60.0f;
    return t;
}

// An operator with its wires: set `in`, step(), read `out`.
template <class Op>
struct Rig {
    Op op;
    Channels in;
    Channels out = Channels(Op::kOutputs);

    std::int64_t position = 0;

    explicit Rig(Channels inputs) : in(std::move(inputs)) {
        std::vector<int> widths(Op::kOutputs, 0);
        CHECK(op.configure(kFormat, {}, inputWidths(), widths), "the documented widths are taken");
        for (size_t i = 0; i < out.size(); i++) out[i].resize(static_cast<size_t>(widths[i]));
    }
    std::vector<int> inputWidths() const {
        std::vector<int> w;
        for (const auto& c : in) w.push_back(static_cast<int>(c.size()));
        return w;
    }
    void step() {
        // Whatever step() leaves unwritten stays a NaN.
        for (auto& c : out) std::fill(c.begin(), c.end(), std::numeric_limits<float>::quiet_NaN());
        const std::vector<std::span<const float>> i(in.begin(), in.end());
        const std::vector<std::span<float>> o(out.begin(), out.end());
        position += kFormat.hop;
        op.step({position, kDt}, i, o);
    }
};

Rig<Drums> drums() {
    const std::vector<float> bands(slice::kWidth, 0.0f);
    return Rig<Drums>({bands, bands, bands, flowOf(true), tuningDefaults(), {0.5f}, {0.0f}});
}
Rig<Attacks> attacks() { return Rig<Attacks>({{0.0f, 0.0f}, flowOf(true), {0.5f}}); }
Rig<Events> events() { return Rig<Events>({{1.0f}, {1.0f}, {0.1f}, {0.01f, 0.01f}, flowOf(true), tuningDefaults()}); }
Rig<Melody> melody() {
    const std::vector<float> punch(slice::kWidth, 0.0f);
    return Rig<Melody>({std::vector<float>(kLongBins, 0.0f), {0.1f}, punch, {0.0f, 0.0f, 0.0f}, flowOf(true), tuningDefaults()});
}
Rig<Clocks> clocks() { return Rig<Clocks>({{0.0f, 0.0f, 0.0f}, {0.0f}, tuningDefaults()}); }
Rig<Drive> drive() { return Rig<Drive>({{0.6f, 0.6f, 0.0f}, {0.0f, 0.0f, 0.0f}, {0.0f}, {0.0f}, flowOf(true)}); }

uint32_t noise = 1;
float random01() {
    noise = noise * 1103515245u + 12345u;
    return static_cast<float>((noise >> 16) & 0x7fffu) / 32768.0f;
}

// Any input but the tuning: mostly low, often high, the flags both ways.
template <class Op>
void scramble(Rig<Op>& rig) {
    for (auto& c : rig.in) {
        if (c.size() == static_cast<size_t>(kTuningWidth)) continue;
        for (float& v : c) v = random01() < 0.7f ? 0.1f * random01() : 2.0f * random01();
    }
}

template <class Op>
void testPorts(const char* name, Rig<Op> rig) {
    const std::vector<int> right = rig.inputWidths();
    std::vector<int> out(Op::kOutputs, 0);
    for (size_t i = 0; i < right.size(); i++) {
        // The long spectrum may have any width it can hold a pitch in; one bin is none.
        std::vector<int> wrong = right;
        wrong[i] = right[i] == kLongBins ? 1 : right[i] + 1;
        CHECK(!Op().configure(kFormat, {}, wrong, out), "%s: input %zu of a wrong width", name, i);
    }
    std::vector<int> fewer = right;
    fewer.pop_back();
    CHECK(!Op().configure(kFormat, {}, fewer, out), "%s: an input missing", name);
    std::vector<int> more(Op::kOutputs + 1, 0);
    CHECK(!Op().configure(kFormat, {}, right, more), "%s: an output too many", name);

    // Reset after a while of anything, then the same input as a new one hears.
    for (int i = 0; i < 500; i++) {
        scramble(rig);
        rig.step();
    }
    rig.op.reset();
    Rig<Op> fresh(rig.in);
    bool same = true;
    bool finite = true;
    for (int i = 0; i < 500; i++) {
        scramble(rig);
        fresh.in = rig.in;
        rig.step();
        fresh.step();
        for (size_t o = 0; o < rig.out.size(); o++) {
            same = same && std::memcmp(rig.out[o].data(), fresh.out[o].data(), rig.out[o].size() * sizeof(float)) == 0;
            for (float v : rig.out[o]) finite = finite && std::isfinite(v);
        }
    }
    CHECK(same, "%s: reset is as after configure", name);
    CHECK(finite, "%s: every channel written, and finite", name);
}

// One hop of a drum band jumping (or of none), its punch `age` samples before the hop's end.
void beat(Rig<Drums>& r, std::initializer_list<slice::Channel> bands, float punch = 1.0f, float age = 100.0f) {
    r.in[Drums::kSlices].assign(slice::kWidth, 0.1f);
    r.in[Drums::kPunch].assign(slice::kWidth, 0.0f);
    r.in[Drums::kPunchAge].assign(slice::kWidth, 1e6f);
    for (slice::Channel b : bands) {
        r.in[Drums::kPunch][b] = punch;
        r.in[Drums::kPunchAge][b] = age;
    }
    r.step();
}

void rest(Rig<Drums>& r, int hops = 10) {
    for (int i = 0; i < hops; i++) beat(r, {});
}

void testDrums() {
    Rig<Drums> r = drums();
    const auto kick = [&] { return r.out[Drums::kHits][Drums::kKick]; };
    const auto kick2 = [&] { return r.out[Drums::kCounted][Drums::kKick2]; };
    beat(r, {slice::kKick});
    const float full = kick();
    CHECK(full > 0.0f && kick2() == 0.0f, "the first kick: %.3f, %.3f", static_cast<double>(full), static_cast<double>(kick2()));
    rest(r);
    CHECK(kick() == 0.0f, "one hop long");
    r.in[Drums::kDrive][0] = 0.0f;
    beat(r, {slice::kKick});
    CHECK(std::fabs(kick() - 0.4f * full) < 1e-6f, "no drive on the hop before: worth 40 %%");
    CHECK(kick2() == kick(), "the second kick is counted");

    // The silence of the hop before starts the count over: the next kick is the first again.
    rest(r);
    beat(r, {slice::kKick});
    rest(r);
    r.in[Drums::kSilence][0] = 1.0f;
    beat(r, {});
    r.in[Drums::kSilence][0] = 0.0f;
    beat(r, {slice::kKick});
    CHECK(kick() > 0.0f && kick2() == 0.0f, "the first kick after a silence");
    rest(r);
    beat(r, {slice::kKick});
    CHECK(kick2() > 0.0f, "the second after it");

    rest(r);
    r.in[Drums::kFlow] = flowOf(true, false);
    beat(r, {slice::kKick});
    CHECK(kick() == 0.0f, "no hit may fire under the hit floor");
}

// The noise of a kick's own click is the kick's within 25 ms (1200 samples) of it, on the same hop or the ones after.
void testClickIsNoSnare() {
    const auto snareAfter = [](float kickAge, int hops, float snareAge) {
        Rig<Drums> r = drums();
        beat(r, {slice::kKick}, 1.0f, kickAge);
        rest(r, hops - 1);
        beat(r, {slice::kSnareBody, slice::kSnareNoise}, 0.9f, snareAge);
        return r.out[Drums::kHits][Drums::kSnare] > 0.0f;
    };
    CHECK(!snareAfter(10.0f, 1, 10.0f), "512 samples after the kick");
    CHECK(!snareAfter(200.0f, 2, 25.0f), "1199 samples");
    CHECK(snareAfter(200.0f, 2, 24.0f), "1200 samples");
    Rig<Drums> r = drums();
    beat(r, {slice::kSnareBody, slice::kSnareNoise});
    CHECK(r.out[Drums::kHits][Drums::kSnare] > 0.0f, "a snare with no kick before it");
}

void testAttacks() {
    Rig<Attacks> r = attacks();
    r.in[Attacks::kReport] = {0.8f, 0.6f};
    r.step();
    CHECK(r.out[0][Attacks::kTransient] == 0.8f, "at full drive the report's own strength");
    r.in[Attacks::kReport] = {0.0f, 0.0f};
    r.step();
    CHECK(r.out[0][Attacks::kTransient] == 0.0f && r.out[0][Attacks::kTransientSharpness] == 0.6f, "the sharpness holds");
    r.in[Attacks::kReport] = {0.8f, 0.2f};
    r.in[Attacks::kFlow][flow::kStarved] = 1.0f;
    r.step();
    CHECK(r.out[0][Attacks::kTransient] == 0.0f && r.out[0][Attacks::kTransientSharpness] == 0.6f, "none while starved");
}

void testSilenceAndReturn() {
    Rig<Events> r = events();
    const auto run = [&](float rms, float seconds, Events::Event field) {
        int count = 0;
        for (int i = 0; i < static_cast<int>(seconds / kDt); i++) {
            r.in[Events::kRms][0] = rms;
            r.step();
            count += r.out[Events::kEvents][field] > 0.0f ? 1 : 0;
        }
        return count;
    };
    run(0.1f, 1.0f, Events::kSilence);
    CHECK(run(0.0f, 0.4f, Events::kSilence) == 0 && r.out[Events::kHeld][0] == 0.0f, "not silence yet");
    CHECK(run(0.0f, 2.0f, Events::kSilence) == 1 && r.out[Events::kHeld][0] == 1.0f, "once, and held");
    CHECK(run(0.1f, 1.0f, Events::kReturned) == 1 && r.out[Events::kHeld][0] == 0.0f, "the return, once");
}

void testHardCutAndSurge() {
    Rig<Events> r = events();
    r.step();
    r.in[Events::kRawVol][0] = 9.0f;
    r.in[Events::kFlow][flow::kWarm] = 1.0f;
    r.step();
    CHECK(r.out[Events::kEvents][Events::kHardCut] == 0.0f, "none while warming up");
    r.in[Events::kFlow][flow::kWarm] = 0.0f;
    r.step();
    CHECK(r.out[Events::kEvents][Events::kHardCut] == 1.0f, "the cut");
    r.step();
    CHECK(r.out[Events::kEvents][Events::kHardCut] == 0.0f, "one hop long");
    r.in[Events::kEnergy] = {0.005f, 0.01f};
    r.step();
    r.in[Events::kEnergy] = {0.02f, 0.01f};
    r.step();
    CHECK(r.out[Events::kEvents][Events::kSurge] == 1.0f, "quiet, then twice the long loudness");
    r.step();
    CHECK(r.out[Events::kEvents][Events::kSurge] == 0.0f, "one hop long");
}

// Five partials of a note on the long spectrum, 1/h each.
std::vector<float> noteSpectrum(float midi) {
    std::vector<float> mag(kLongBins, 0.001f);
    const float k0 = 440.0f * std::exp2((midi - 69.0f) / 12.0f) / (48000.0f / 4096.0f);
    for (int h = 1; h <= 5; h++) {
        const float at = k0 * static_cast<float>(h);
        for (int k = static_cast<int>(at) - 2; k <= static_cast<int>(at) + 3; k++) {
            const float d = (static_cast<float>(k) - at) / 2.0f;
            mag[static_cast<size_t>(k)] += std::max(0.0f, 1.0f - d * d) / static_cast<float>(h);
        }
    }
    return mag;
}

void testMelody() {
    Rig<Melody> r = melody();
    const auto run = [&](int hops, Melody::Line field) {
        int count = 0;
        for (int i = 0; i < hops; i++) {
            r.step();
            count += r.out[0][field] > 0.0f ? 1 : 0;
        }
        return count;
    };
    r.in[Melody::kLongMag] = noteSpectrum(69.0f);
    CHECK(run(30, Melody::kNoteChange) == 1, "one new note");
    CHECK(std::fabs(r.out[0][Melody::kPitch] - 69.0f) < 0.3f, "A4: %.2f", static_cast<double>(r.out[0][Melody::kPitch]));
    r.in[Melody::kLongMag] = noteSpectrum(73.0f);
    CHECK(run(60, Melody::kLegato) == 1, "a new note with no attack is legato");
    CHECK(std::fabs(r.out[0][Melody::kInterval] - 4.0f / 12.0f) < 1e-6f, "four semitones up");
    r.in[Melody::kPunch][slice::kAll] = 1.0f;
    r.step();
    CHECK(r.out[0][Melody::kReattack] > 0.0f, "struck again");
    r.in[Melody::kPunch][slice::kAll] = 0.0f;

    // Quiet, but the gate still open: the spectrum is read, no note is taken. Closed as well: it is not read at all.
    r.in[Melody::kRms][0] = 1e-5f;
    r.step();
    CHECK(r.out[0][Melody::kPitchConfidence] > 0.0f && r.out[0][Melody::kPitch] == 0.0f, "the open gate reads on");
    r.in[Melody::kFlow] = flowOf(false);
    r.in[Melody::kLongMag].assign(kLongBins, std::numeric_limits<float>::quiet_NaN());
    r.step();
    CHECK(r.out[0][Melody::kPitchConfidence] == 0.0f && r.out[0][Melody::kPitchHeight] > 0.0f, "a stale spectrum is left alone");
}

// Kick and note draw from one sequence, the kick first.
void testClocks() {
    uint32_t seed = 0x9E3779B9u;
    const auto draw = [&] {
        seed = seed * 1664525u + 1013904223u;
        return static_cast<float>(seed >> 8) / 16777216.0f;
    };
    Rig<Clocks> r = clocks();
    const auto settle = [&](float kick, float snare, float note) {
        r.in[Clocks::kHits] = {kick, snare, 0.0f};
        r.in[Clocks::kNoteChange][0] = note;
        r.step();
        r.in[Clocks::kHits] = {0.0f, 0.0f, 0.0f};
        r.in[Clocks::kNoteChange][0] = 0.0f;
        for (int i = 0; i < 150; i++) r.step();
    };
    const auto is = [&](Clocks::Clock field, float want) { return std::fabs(r.out[0][field] - want) < 1e-4f; };
    settle(0.5f, 0.0f, 0.5f);
    const float first = draw();
    const float second = draw();
    CHECK(is(Clocks::kKickRandom, first) && is(Clocks::kNoteRandom, second), "the kick draws before the note");
    CHECK(is(Clocks::kKickToggle, 1.0f) && is(Clocks::kSnareToggle, 0.0f), "the kick's toggle alone");
    settle(0.0f, 0.5f, 0.0f);
    CHECK(is(Clocks::kSnareToggle, 1.0f) && is(Clocks::kKickRandom, first), "a snare draws nothing");
    settle(0.0f, 0.0f, 0.5f);
    CHECK(is(Clocks::kNoteRandom, draw()), "so the next note has the third number");
    CHECK(is(Clocks::kHitTime, 2.0f) && is(Clocks::kNoteTime, 2.0f), "two hits, two notes");
}

void testDrive() {
    Rig<Drive> r = drive();
    for (int i = 0; i < 1000; i++) r.step();
    const float plain = r.out[Drive::kEased][0];
    CHECK(std::fabs(plain - 0.6f * 0.35f) < 1e-3f, "loudness with nothing going on: %.3f", static_cast<double>(plain));
    CHECK(r.out[Drive::kLoudness][Drive::kDrive] == plain, "the frame's drive is the eased one");
    r.in[Drive::kBeatConf][0] = 1.0f;
    r.in[Drive::kOnset][0] = 1.0f;
    for (int i = 0; i < 1000; i++) r.step();
    CHECK(r.out[Drive::kEased][0] > 1.5f * plain, "a busy passage drives more");
    r.in[Drive::kFlow] = flowOf(false);
    for (int i = 0; i < 1500; i++) r.step();
    CHECK(r.out[Drive::kEased][0] < 1e-3f, "a closed gate is no drive");
}

}  // namespace

int main() {
    testPorts("Drums", drums());
    testPorts("Attacks", attacks());
    testPorts("Events", events());
    testPorts("Melody", melody());
    testPorts("Clocks", clocks());
    testPorts("Drive", drive());
    testDrums();
    testClickIsNoSnare();
    testAttacks();
    testSilenceAndReturn();
    testHardCutAndSurge();
    testMelody();
    testClocks();
    testDrive();
    if (failures == 0) std::printf("ops_events_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
