// Host test for the automatic input gain (SoundEngine::setAutoGain), which the analysis thread turns on for the mic
// and another app's audio. Built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/auto_gain_test.cpp core/sound/*.cpp -o auto_gain_test
//
// The gain must lift quiet music so it drives the picture, and never invent music from a room: room noise with
// nothing playing stays under the gate however long it plays, the silence between two songs still closes the gate
// long enough (2 s) to start the next song fresh, a loud onset after a quiet stretch is not over-read, the user's
// input trim is not cancelled, and a caller that flips the gain on and off every frame never starts it over.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <numbers>
#include <vector>

#include "sound/LufsMeter.hpp"
#include "sound/SoundEngine.hpp"

using geode::sound::LufsMeter;
using geode::sound::SoundEngine;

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
constexpr int kRate = 48000;
constexpr double kFps = 60.0;

double amp(double dbfs) { return std::pow(10.0, dbfs / 20.0); }
// loudnessM / loudnessS back to LUFS (0 reads as the -60 LUFS floor or under).
double lufs(float unit) { return -60.0 + 60.0 * static_cast<double>(unit); }

// Uniform noise in -1..1: its RMS is 1/sqrt(3) of its peak.
struct Noise {
    uint32_t state = 7;
    double next() {
        state = state * 1664525u + 1013904223u;
        return static_cast<double>(state >> 8) / 8388608.0 - 1.0;
    }
};
// Room noise at `rmsDbfs` RMS.
struct Room {
    explicit Room(double rmsDbfs, uint32_t seed = 7) : scale(amp(rmsDbfs) * std::sqrt(3.0)) { noise.state = seed; }
    double at() { return scale * noise.next(); }
    double scale;
    Noise noise;
};

// The reviewer's song: a 60 Hz kick-like pulse every beat, `peakDbfs` at its peak.
double pulse(double t, double bpm, double peakDbfs) {
    const double ph = std::fmod(t, 60.0 / bpm);
    return amp(peakDbfs) * std::exp(-ph * 12.0) * std::sin(kTau * 60.0 * t);
}

// A groove with gaps, as a mic hears music: a kick on every beat, a snare on two and four, a hat on every eighth and a
// bass note on the off-beat, `peakDbfs` about its peak. Deterministic.
struct Groove {
    Groove(double bpm, double peakDbfs) : beat(60.0 / bpm), scale(amp(peakDbfs)) {}
    double at(double t) {
        const double b = std::fmod(t, beat);
        const int n = static_cast<int>(std::floor(t / beat)) % 4;
        double v = 0.8 * std::exp(-b * 14.0) * std::sin(kTau * (55.0 + 60.0 * std::exp(-b * 30.0)) * t);
        if (n == 1 || n == 3) v += 0.35 * std::exp(-b * 22.0) * (0.6 * hiss.next() + 0.4 * std::sin(kTau * 190.0 * t));
        const double e = std::fmod(t, beat / 2.0);
        v += 0.12 * std::exp(-e * 80.0) * hiss.next();
        if (b >= beat / 2.0) v += 0.3 * std::exp(-(b - beat / 2.0) * 6.0) * std::sin(kTau * 110.0 * t);
        return scale * v;
    }
    double beat;
    double scale;
    Noise hiss;
};

struct Frame {
    double t;
    GeodeSoundFrame f;
    float gainDb;
};

// Fed the way the analysis thread hears a source: each frame's samples, then step(1/60). `before` runs before each
// frame's samples (a control the test sends then).
std::vector<Frame> play(SoundEngine& e, const std::function<double(double)>& signal, double seconds,
                        const std::function<void(int)>& before = nullptr) {
    std::vector<Frame> out;
    std::vector<float> buf;
    int64_t done = 0;
    GeodeSoundFrame f{};
    const int frames = static_cast<int>(seconds * kFps);
    for (int i = 1; i <= frames; i++) {
        if (before) before(i);
        const int64_t end = std::llround(i * kRate / kFps);
        buf.resize(static_cast<size_t>(2 * (end - done)));
        for (int64_t k = done; k < end; k++) {
            const float v = static_cast<float>(signal(static_cast<double>(k) / kRate));
            buf[static_cast<size_t>(2 * (k - done))] = buf[static_cast<size_t>(2 * (k - done) + 1)] = v;
        }
        e.write(buf.data(), static_cast<int>(end - done), 2);
        done = end;
        e.step(static_cast<float>(1.0 / kFps), f);
        out.push_back({i / kFps, f, e.autoGainDb()});
    }
    return out;
}

// 1. Room noise with nothing playing is never lifted into the gate, however long it plays. Broadband noise at
// -74 dBFS RMS is a quiet room on a VoiceRecognition mic (CDD 5.4.2 puts it 14-18 dB hotter than Unprocessed), and
// the old fixed floor at -76 LUFS lifted it +40 dB, to loudnessS 0.54. Noise loud enough to open the gate on its own
// (-66 dBFS RMS reads about -60 LUFS) does so with the gain off too: the gain adds nothing to it.
struct Moved {
    double openFor = 0.0;
    float maxS = 0.0f, maxDrive = 0.0f, maxBusy = 0.0f;
    int beats = 0;
    float gainDb = 0.0f;
};
Moved roomAlone(double rms, bool on) {
    SoundEngine e(kRate);
    e.setAutoGain(on);
    Room room(rms);
    const auto run = play(e, [&](double) { return room.at(); }, 60.0);
    Moved m;
    for (const Frame& fr : run) {
        if (fr.f.loudnessM > 0.0f) m.openFor += 1.0 / kFps;
        m.maxS = std::max(m.maxS, fr.f.loudnessS);
        m.maxDrive = std::max(m.maxDrive, fr.f.drive);
        m.maxBusy = std::max(m.maxBusy, fr.f.busy);
        if (fr.f.beat > 0.0f) m.beats++;
    }
    m.gainDb = run.back().gainDb;
    return m;
}
void testRoomNoiseStaysShut() {
    std::printf("room noise, nothing playing:\n");
    for (double rms : {-90.0, -80.0, -74.0, -70.0, -66.0}) {
        const Moved off = roomAlone(rms, false);
        const Moved on = roomAlone(rms, true);
        std::printf("  %.0f dBFS RMS: gate open %.2f s (gain off %.2f s), max loudnessS %.2f (%.2f), drive %.2f (%.2f), busy %.2f, %d beats, gain at 60 s %+.1f dB\n",
                    rms, on.openFor, off.openFor, on.maxS, off.maxS, on.maxDrive, off.maxDrive, on.maxBusy, on.beats, on.gainDb);
        CHECK(on.openFor <= off.openFor, "room noise at %.0f dBFS RMS opened the gate for %.2f s (%.2f s without the gain)", rms,
              on.openFor, off.openFor);
        CHECK(on.maxS <= off.maxS && on.maxDrive <= off.maxDrive + 0.005f && on.beats <= off.beats && on.gainDb < 1.0f,
              "room noise at %.0f dBFS RMS moved the picture: loudnessS %.2f, drive %.2f, %d beats, gain %+.1f dB", rms, on.maxS,
              on.maxDrive, on.beats, on.gainDb);
        if (off.openFor == 0.0) CHECK(on.openFor == 0.0 && on.maxS == 0.0f, "room noise at %.0f dBFS RMS was lifted", rms);
    }
}

// 2. A steady noise that starts after a quiet room (a fan, the air conditioning) is no more music than the room was.
void testFanStaysShut() {
    std::printf("a fan starts in a quiet room:\n");
    for (double fan : {-76.0, -70.0}) {
        SoundEngine e(kRate);
        e.setAutoGain(true);
        Room room(-92.0, 3);
        Room fanNoise(fan, 11);
        const auto run = play(e, [&](double t) { return room.at() + (t >= 10.0 ? fanNoise.at() : 0.0); }, 50.0);
        double openFor = 0.0;
        for (const Frame& fr : run) openFor += fr.f.loudnessM > 0.0f ? 1.0 / kFps : 0.0;
        std::printf("  fan at %.0f dBFS RMS: gate open %.2f s, gain at 50 s %+.1f dB\n", fan, openFor, run.back().gainDb);
        CHECK(openFor == 0.0, "a fan at %.0f dBFS RMS opened the gate for %.2f s", fan, openFor);
    }
}

// 3. The silence between two songs from the mic still closes the gate for the 2 s that start the next song fresh
// (SoundEngine's re-warm), at any level: song A at 123 BPM for 30 s, 3 s of the room, song B at 90 BPM. Without the
// gain the -50 dBFS song never opens the gate at all; with it both songs are heard and the gap is silence.
void testSongGapRewarms() {
    std::printf("a 3 s gap between two songs:\n");
    for (double songPeak : {-50.0, -30.0}) {
        for (double roomRms : {-90.0, -80.0}) {
            for (bool on : {false, true}) {
                SoundEngine e(kRate);
                e.setAutoGain(on);
                Room room(roomRms);
                const auto sig = [&](double t) {
                    double v = room.at();
                    if (t < 30.0) v += pulse(t, 123.0, songPeak);
                    else if (t >= 33.0) v += pulse(t - 33.0, 90.0, songPeak);
                    return v;
                };
                const auto run = play(e, sig, 53.0);
                double closed = 0.0, maxClosed = 0.0, bpmB = 0.0, gainA = 0.0;
                bool openedA = false;
                for (const Frame& fr : run) {
                    if (fr.t > 29.0 && fr.t < 34.0) {
                        closed = fr.f.loudnessM <= 0.0f ? closed + 1.0 / kFps : 0.0;
                        maxClosed = std::max(maxClosed, closed);
                    }
                    if (fr.t < 30.0 && fr.f.loudnessM > 0.0f) openedA = true;
                    if (std::fabs(fr.t - 29.0) < 0.5 / kFps) gainA = fr.gainDb;
                    if (std::fabs(fr.t - 45.0) < 0.5 / kFps) bpmB = fr.f.bpm;
                }
                std::printf("  song %.0f dBFS peak, room %.0f dBFS RMS, gain %-3s: song A %s (gain %+.1f dB), gate shut %.2f s in the gap, song B %.1f BPM at 45 s\n",
                            songPeak, roomRms, on ? "on" : "off", openedA ? "heard" : "unheard", gainA, maxClosed, bpmB);
                if (!on) continue;  // main's behaviour, for reference
                CHECK(maxClosed >= 2.0, "song %.0f dBFS, room %.0f dBFS: the gate shut only %.2f s of the 3 s gap", songPeak, roomRms,
                      maxClosed);
                // Lifted no higher than the room allows (the floor times the gain under the gate), a song only some 30 dB
                // over the room stays at the gate's edge; one 40 dB over it reads its tempo.
                if (songPeak - roomRms >= 40.0) {
                    CHECK(std::fabs(bpmB / 90.0 - 1.0) < 0.02, "song %.0f dBFS, room %.0f dBFS: song B read %.1f BPM", songPeak,
                          roomRms, bpmB);
                }
                if (on) CHECK(openedA, "song %.0f dBFS over a room at %.0f dBFS was never heard", songPeak, roomRms);
            }
        }
    }
}

// 4. Quiet music is found fast and not over-read: another app's audio at a low volume (no room under it), a groove
// about -48 dBFS at its peak, reaches within 10 dB of the -20 LUFS target within 6 s, not the minute a slow
// rise from the gate took. When it turns 20 dB louder at once, the momentary loudness reads no more than 8 LU
// over the target for longer than 0.1 s.
void testSeekAndOnset() {
    std::printf("quiet music, then 20 dB louder at once:\n");
    SoundEngine e(kRate);
    e.setAutoGain(true);
    Groove g(118.0, -48.0);
    const auto run = play(e, [&](double t) { return (t < 40.0 ? 1.0 : 10.0) * g.at(t); }, 50.0);
    double within10 = -1.0, over = 0.0, maxM = -60.0;
    for (const Frame& fr : run) {
        if (within10 < 0.0 && lufs(fr.f.loudnessS) >= -30.0) within10 = fr.t;
        if (fr.t >= 40.0) {
            if (lufs(fr.f.loudnessM) > -12.0) over += 1.0 / kFps;
            maxM = std::max(maxM, lufs(fr.f.loudnessM));
        }
    }
    for (double at : {2.0, 4.0, 6.0, 10.0, 20.0, 39.0, 40.5, 42.0, 45.0, 50.0}) {
        const Frame& fr = run[static_cast<size_t>(std::lround(at * kFps)) - 1];
        std::printf("  t %5.1f s: gain %+5.1f dB, loudness M %6.1f S %6.1f LUFS, drive %.2f, %.1f BPM\n", fr.t, fr.gainDb,
                    lufs(fr.f.loudnessM), lufs(fr.f.loudnessS), fr.f.drive, fr.f.bpm);
    }
    std::printf("  within 10 dB of the target at %.2f s; after the jump, momentary over -12 LUFS for %.2f s (max %.1f LUFS)\n",
                within10, over, maxM);
    CHECK(within10 > 0.0 && within10 <= 6.0, "quiet music reached -30 LUFS short-term at %.2f s (by 6 s)", within10);
    CHECK(over <= 0.1, "a 20 dB jump read over -12 LUFS momentary for %.2f s", over);
}

// 5. The user's input trim (inputTrimDb) is not cancelled: it applies after the auto gain, so -12 dB of trim reads
// about 12 dB quieter, not the same once the gain has caught up.
void testTrimIsKept() {
    std::printf("the input trim under the auto gain:\n");
    double s[2] = {0.0, 0.0};
    const double trims[2] = {0.0, -12.0};
    for (int i = 0; i < 2; i++) {
        SoundEngine e(kRate);
        GeodeSoundTuning t = SoundEngine::defaultTuning();
        t.inputTrimDb = static_cast<float>(trims[i]);
        e.setTuning(t);
        e.setAutoGain(true);
        Groove g(118.0, -48.0);
        const auto run = play(e, [&](double t) { return g.at(t); }, 30.0);
        s[i] = lufs(run.back().f.loudnessS);
        std::printf("  trim %+.0f dB: loudness S %.1f LUFS, auto gain %+.1f dB\n", trims[i], s[i], run.back().gainDb);
    }
    CHECK(s[0] - s[1] > 9.0 && s[0] - s[1] < 15.0, "-12 dB of trim read %.1f dB quieter under the auto gain", s[0] - s[1]);
}

// 6. A caller that flips the gain on and off every frame (two renderers that disagree about the source) never starts
// it over: the gain the music found holds.
void testFlippingKeepsTheGain() {
    std::printf("the gain flipped every frame:\n");
    SoundEngine e(kRate);
    e.setAutoGain(true);
    Groove g(118.0, -48.0);
    double settled = 0.0;
    float lowest = 1e9f;
    const auto run = play(e, [&](double t) { return g.at(t); }, 30.0, [&](int i) {
        if (i == 20 * 60) settled = e.autoGainDb();
        if (i > 20 * 60) e.setAutoGain(i % 2 == 0);
    });
    for (const Frame& fr : run) {
        if (fr.t > 20.0) lowest = std::min(lowest, fr.gainDb);
    }
    std::printf("  settled at %+.1f dB; flipped for 10 s: lowest %+.1f dB, at 30 s %+.1f dB\n", settled, lowest, run.back().gainDb);
    CHECK(settled > 10.0, "the groove found only %+.1f dB", settled);
    CHECK(lowest > settled - 6.0, "flipping the gain every frame took it from %+.1f to %+.1f dB", settled, lowest);
}

// 7. A source switch that holds is honoured: off for good, the gain is gone half a second later.
void testSwitchHolds() {
    std::printf("the gain switched off for good:\n");
    SoundEngine e(kRate);
    e.setAutoGain(true);
    Groove g(118.0, -48.0);
    const auto run = play(e, [&](double t) { return g.at(t); }, 22.0, [&](int i) {
        if (i == 20 * 60) e.setAutoGain(false);
    });
    std::printf("  at 20 s %+.1f dB, at 22 s %+.1f dB\n", run[20 * 60 - 1].gainDb, run.back().gainDb);
    CHECK(run[20 * 60 - 1].gainDb > 10.0 && run.back().gainDb == 0.0f, "the gain switched off read %+.1f dB 2 s later",
          run.back().gainDb);
}

}  // namespace

int main() {
    std::printf("auto gain: quiet music lifted, the room never\n");
    testRoomNoiseStaysShut();
    testFanStaysShut();
    testSongGapRewarms();
    testSeekAndOnset();
    testTrimIsKept();
    testFlippingKeepsTheGain();
    testSwitchHolds();
    if (failures == 0) std::printf("auto_gain_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
