// Host test for the automatic input gain (SoundEngine::setAutoGain), which the analysis thread turns on for the mic
// and another app's audio. Built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/auto_gain_test.cpp core/sound/*.cpp -o auto_gain_test
//
// The gain must lift quiet music so it drives the picture, and never invent music from a room: room noise with
// nothing playing stays under the gate however long it plays, the silence between two songs still closes the gate
// long enough (2 s) to start the next song fresh, a loud onset after a quiet stretch is not over-read, the user's
// input trim is not cancelled, and a caller that flips the gain on and off every frame never starts it over. A song
// already playing when the mic starts, whose quietest moments are its own (a held bass, a pad, a reverb tail), is
// lifted as far as the same song heard after the room, from each source's prior. Only music earns that lift: talk,
// a TV, claps, knocks and an air conditioner stand over the room too, and are lifted a few dB at most.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <memory>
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

// A song with held parts, as a mic hears a mix already playing (the re-review's probe): a 55 Hz kick on every beat,
// hats on every eighth, and as asked a bass that holds `bassHold` of its level between kicks, a held three-note pad of
// `pad`, and a room reverb of `tail` seconds on the kick. `peakDbfs` scales the whole. Deterministic.
struct Song {
    double bpm = 126.0, peakDbfs = -50.0, bassHold = 0.0, pad = 0.0, tail = 0.0;
    bool kick = true, hats = true;
    Noise hat{11};
    double at(double t) {
        const double beat = 60.0 / bpm, ph = std::fmod(t, beat), e8 = std::fmod(t, beat / 2.0);
        double v = 0.0;
        const double kd = tail > 0.0 ? 0.35 * std::exp(-ph / tail) : 0.0;
        if (kick) v += (0.9 * std::exp(-ph * 14.0) + kd) * std::sin(kTau * 55.0 * t);
        if (hats) v += 0.12 * std::exp(-e8 * 60.0) * hat.next();
        if (bassHold > 0.0) v += 0.25 * (bassHold + 0.4 * std::exp(-ph * 3.0)) * std::sin(kTau * 82.4 * t);
        if (pad > 0.0) v += pad * (std::sin(kTau * 220.0 * t) + std::sin(kTau * 277.2 * t) + std::sin(kTau * 329.6 * t));
        return amp(peakDbfs) * v;
    }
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
// about -48 dBFS at its peak, reaches within 10 dB of the -20 LUFS target within 12 s (the beat must lock, and hold
// for 3 s, before the gain seeks: only music earns it), not the minute a slow rise from the gate took. When it turns 20 dB louder at once, the momentary loudness reads no more than 8 LU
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
    CHECK(within10 > 0.0 && within10 <= 12.0, "quiet music reached -30 LUFS short-term at %.2f s (by 12 s)", within10);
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

// What the gain made of a stretch of music: the gain and short-term loudness at its end, and the beats fired in it.
struct Lifted {
    float gainDb = 0.0f;
    float loudnessS = 0.0f;
    int beats = 0;
};
Lifted lifted(const std::vector<Frame>& run, double from) {
    Lifted l;
    for (const Frame& fr : run) {
        if (fr.t > from && fr.f.beat > 0.0f) l.beats++;
    }
    l.gainDb = run.back().gainDb;
    l.loudnessS = run.back().f.loudnessS;
    return l;
}

// 8. The mic starts while a song already plays (the usual order is the other way round, but nothing makes the user
// wait): there is no quiet moment to measure the room from, and a mix with a held bass, a pad or a reverb tail has
// no hop near the room either. The floor starts from the source's prior (an Unprocessed mic's room) instead of the
// music's own quietest hops, so a song 35 dB over a -85 dBFS room is lifted toward the target and its tempo read,
// as the same song is when the room was heard first.
void testMidSongStart() {
    std::printf("the mic starts mid-song (room -85 dBFS RMS):\n");
    struct Mix {
        const char* name;
        double bassHold, pad, tail, peak;
    };
    const Mix mixes[] = {{"kick+hats", 0.0, 0.0, 0.0, -50.0},
                         {"+ held bass", 0.6, 0.0, 0.0, -50.0},
                         {"+ held bass + pad", 0.6, 0.08, 0.0, -50.0},
                         {"kick+hats, 0.4 s reverb", 0.0, 0.0, 0.4, -50.0},
                         {"dense mix at -55 dBFS", 0.6, 0.08, 0.0, -55.0}};
    for (const Mix& mx : mixes) {
        for (bool lead : {false, true}) {
            SoundEngine e(kRate);
            e.setAutoGain(true);
            Room room(-85.0, 3);
            Song s;
            s.bassHold = mx.bassHold;
            s.pad = mx.pad;
            s.tail = mx.tail;
            s.peakDbfs = mx.peak;
            const double start = lead ? 3.0 : 0.0;
            const auto run = play(e, [&](double t) { return room.at() + (t >= start ? s.at(t - start) : 0.0); }, start + 30.0);
            const Lifted l = lifted(run, start);
            const Frame& at10 = run[static_cast<size_t>(std::lround((start + 10.0) * kFps)) - 1];
            std::printf("  %-24s %-17s gain at 10 s %+5.1f dB, at 30 s %+5.1f dB, loudnessS %.2f (%.1f LUFS), %d beats\n", mx.name,
                        lead ? "after 3 s of room" : "mid-song", at10.gainDb, l.gainDb, l.loudnessS, lufs(l.loudnessS), l.beats);
            CHECK(at10.gainDb >= 20.0f, "%s, %s: only %+.1f dB after 10 s", mx.name, lead ? "room first" : "mid-song", at10.gainDb);
            CHECK(l.gainDb >= 25.0f && l.loudnessS >= 0.40f && l.beats >= 40,
                  "%s, %s: after 30 s the gain is %+.1f dB, loudnessS %.2f, %d beats", mx.name, lead ? "room first" : "mid-song",
                  l.gainDb, l.loudnessS, l.beats);
        }
    }
}

// 9. A long ambient intro: 20 s of a held pad alone (no attack in it, so it is never lifted: nothing tells it from a
// hum), then the full song. The pad is no steady noise either (it is tonal, not flat), so the floor does not rise to
// it, and the song is heard over it.
void testPadIntro() {
    std::printf("a 20 s pad intro, then the song (room -85 dBFS RMS):\n");
    SoundEngine e(kRate);
    e.setAutoGain(true);
    Room room(-85.0, 3);
    Song song;
    song.bassHold = 0.6;
    song.pad = 0.08;
    Song intro;
    intro.kick = intro.hats = false;
    intro.pad = 0.08;
    intro.peakDbfs = -48.0;
    const auto run = play(e, [&](double t) { return room.at() + (t < 20.0 ? intro.at(t) : song.at(t - 20.0)); }, 50.0);
    const Lifted l = lifted(run, 20.0);
    const Frame& at30 = run[static_cast<size_t>(std::lround(30.0 * kFps)) - 1];
    std::printf("  gain at 20 s %+.1f dB, 30 s %+.1f dB, 50 s %+.1f dB; loudnessS %.2f; %d beats in the song\n",
                run[static_cast<size_t>(std::lround(20.0 * kFps)) - 1].gainDb, at30.gainDb, l.gainDb, l.loudnessS, l.beats);
    CHECK(at30.gainDb >= 20.0f, "10 s into the song after a pad intro the gain is %+.1f dB", at30.gainDb);
    CHECK(l.gainDb >= 25.0f && l.loudnessS >= 0.40f && l.beats >= 40, "30 s into the song: %+.1f dB, loudnessS %.2f, %d beats",
          l.gainDb, l.loudnessS, l.beats);
}

// 10. Each source has its own prior. A VoiceRecognition mic reads the same room 14-18 dB hotter (CDD 5.4.2 against
// 5.11), so its quiet room is about -74 dBFS RMS; another app's audio has no room at all. Each lifts a song already
// playing, and none lifts room noise (or a capture's own hiss) with nothing playing.
void testSources() {
    using Source = SoundEngine::GainSource;
    std::printf("the sources' priors:\n");
    struct Case {
        const char* name;
        Source source;
        double roomRms;  // 0: digital silence under the song
        double songPeak;
    };
    const Case cases[] = {{"Unprocessed mic", Source::kMic, -85.0, -50.0},
                          {"VoiceRecognition mic", Source::kMicVoice, -72.0, -36.0},
                          {"another app's audio", Source::kCapture, 0.0, -62.0}};
    for (const Case& c : cases) {
        SoundEngine e(kRate);
        e.setAutoGain(c.source);
        Room room(c.roomRms == 0.0 ? -200.0 : c.roomRms, 3);
        Song s;
        s.bassHold = 0.6;
        s.pad = 0.08;
        s.peakDbfs = c.songPeak;
        const auto run = play(e, [&](double t) { return room.at() + s.at(t); }, 30.0);
        const Lifted l = lifted(run, 0.0);
        std::printf("  %-21s song %.0f dBFS mid-song: gain %+.1f dB, loudnessS %.2f, %d beats\n", c.name, c.songPeak, l.gainDb,
                    l.loudnessS, l.beats);
        CHECK(l.gainDb >= 20.0f && l.loudnessS >= 0.40f && l.beats >= 40, "%s: %+.1f dB, loudnessS %.2f, %d beats", c.name, l.gainDb,
              l.loudnessS, l.beats);
        for (double rms : {-90.0, -80.0, -74.0, -70.0, -66.0}) {
            SoundEngine quiet(kRate);
            quiet.setAutoGain(c.source);
            SoundEngine off(kRate);
            Room r1(rms), r2(rms);
            const auto on = play(quiet, [&](double) { return r1.at(); }, 30.0);
            const auto ref = play(off, [&](double) { return r2.at(); }, 30.0);
            double openOn = 0.0, openOff = 0.0;
            for (size_t i = 0; i < on.size(); i++) {
                openOn += on[i].f.loudnessM > 0.0f ? 1.0 / kFps : 0.0;
                openOff += ref[i].f.loudnessM > 0.0f ? 1.0 / kFps : 0.0;
            }
            CHECK(on.back().gainDb < 1.0f && openOn <= openOff && on.back().f.loudnessS <= ref.back().f.loudnessS,
                  "%s: room noise at %.0f dBFS RMS read %+.1f dB, gate open %.2f s (%.2f s without the gain)", c.name, rms,
                  on.back().gainDb, openOn, openOff);
        }
    }
}

// 11. The gap re-warm when the mic started mid-song over a held mix: the room was never heard before the gap, so the
// gap's first hops are the first at the room's level. Still 2 s of the 3 s gap close the gate. The limit: a room
// louder than the prior that the song stands only some 6 dB over (the -55 dBFS mix over -80 dBFS) is told from a quiet
// passage only once it has held steady, and holds the gate about 2 s into the gap.
void testMidSongGap() {
    std::printf("a 3 s gap after a mid-song start over a held mix:\n");
    const double cases[][2] = {{-50.0, -90.0}, {-50.0, -80.0}, {-55.0, -90.0}, {-55.0, -85.0}};
    for (const auto& c : cases) {
        const double peak = c[0], roomRms = c[1];
        SoundEngine e(kRate);
        e.setAutoGain(true);
        Room room(roomRms, 3);
        Song s;
        s.bassHold = 0.6;
        s.pad = 0.08;
        s.peakDbfs = peak;
        const auto run = play(e, [&](double t) { return room.at() + (t < 30.0 || t >= 33.0 ? s.at(t) : 0.0); }, 45.0);
        double closed = 0.0, maxClosed = 0.0;
        for (const Frame& fr : run) {
            if (fr.t > 29.0 && fr.t < 34.0) {
                closed = fr.f.loudnessM <= 0.0f ? closed + 1.0 / kFps : 0.0;
                maxClosed = std::max(maxClosed, closed);
            }
        }
        const Lifted l = lifted(run, 33.0);
        std::printf("  song %.0f dBFS, room %.0f dBFS RMS: gain %+.1f dB at 29 s, gate shut %.2f s in the gap, after it %+.1f dB, %d beats\n",
                    peak, roomRms, run[29 * 60 - 1].gainDb, maxClosed, l.gainDb, l.beats);
        CHECK(maxClosed >= 2.0, "song %.0f dBFS, room %.0f dBFS: the gate shut only %.2f s of the gap", peak, roomRms, maxClosed);
        // The next song earns its gain again (a sure beat held 3 s): its beats fire once the gate opens on it.
        CHECK(l.gainDb >= 20.0f && l.beats >= 6, "after the gap: %+.1f dB, %d beats", l.gainDb, l.beats);
    }
}

// 12. The floor no longer follows the room up by itself, so the end of the music must be told some other way: a
// song played over a steady sound louder than the prior (a fan: flat; a mains hum: tonal), then stops. The steady
// sound is no more music after the song than before it: the gain falls to where it leaves it under the gate, which
// shuts within 3 s and stays shut, as without the gain.
void testSongEndsOverSteadySound() {
    std::printf("a song stops over a fan or a hum:\n");
    for (bool hum : {false, true}) {
        for (double level : {-72.0, -66.0}) {
            SoundEngine e(kRate);
            e.setAutoGain(true);
            SoundEngine off(kRate);
            Room room(-92.0, 3), fan(level, 11), room2(-92.0, 3), fan2(level, 11);
            Song s;
            s.bassHold = 0.6;
            s.peakDbfs = -40.0;
            Song s2 = s;
            // A hum at `level` RMS: 100 Hz and its next two harmonics.
            const auto steady = [&](double t, Room& noise) {
                if (!hum) return noise.at();
                return amp(level) * 0.8 * (std::sin(kTau * 100.0 * t) + 0.6 * std::sin(kTau * 200.0 * t) + 0.4 * std::sin(kTau * 300.0 * t));
            };
            const auto on = play(e, [&](double t) { return room.at() + steady(t, fan) + (t < 20.0 ? s.at(t) : 0.0); }, 45.0);
            const auto ref = play(off, [&](double t) { return room2.at() + steady(t, fan2) + (t < 20.0 ? s2.at(t) : 0.0); }, 45.0);
            double lastOpen = 0.0, lastOpenOff = 0.0;
            for (size_t i = 0; i < on.size(); i++) {
                if (on[i].f.loudnessM > 0.0f) lastOpen = on[i].t;
                if (ref[i].f.loudnessM > 0.0f) lastOpenOff = ref[i].t;
            }
            const float during = on[static_cast<size_t>(std::lround(19.0 * kFps)) - 1].gainDb;
            std::printf("  %s at %.0f dBFS RMS: gain %+.1f dB in the song, %+.1f dB at 45 s; gate last open at %.2f s (gain off %.2f s)\n",
                        hum ? "hum" : "fan", level, during, on.back().gainDb, lastOpen, lastOpenOff);
            CHECK(during > 6.0f, "the song over a %s was not lifted (%+.1f dB)", hum ? "hum" : "fan", during);
            CHECK(lastOpen <= std::max(23.0, lastOpenOff), "the %s at %.0f dBFS kept the gate open until %.2f s (gain off %.2f s)",
                  hum ? "hum" : "fan", level, lastOpen, lastOpenOff);
        }
    }
}

// Sounds of a lived-in room, none of them music, over a -85 dBFS RMS room (about 45 dB SPL on an Unprocessed mic): the
// re-review's probes. Each has attacks and stands well over the room, so each passes for music by level alone.
struct Rng {
    uint32_t s;
    double u() {
        s = s * 1664525u + 1013904223u;
        return static_cast<double>(s >> 8) / 16777216.0;
    }
    double n() { return 2.0 * u() - 1.0; }
};
// A voice: 100-160 Hz with 20 harmonics, syllables of 80-250 ms, phrases of 1.5-2.5 s, pauses of 0.4-0.9 s.
std::function<double(double)> speech(double levelDbfs, uint32_t seed) {
    auto rng = std::make_shared<Rng>(Rng{seed});
    auto room = std::make_shared<Room>(-85.0, seed + 99);
    auto syl = std::make_shared<std::array<double, 4>>(std::array<double, 4>{0.0, 0.0, 2.0, 120.0});  // end, next, phrase end, f0
    return [=](double t) {
        auto& [sylEnd, next, phraseEnd, f0] = *syl;
        if (t > next) {
            if (t > phraseEnd) {
                next = t + 0.4 + 0.5 * rng->u();
                phraseEnd = next + 1.5 + rng->u();
            } else {
                sylEnd = t + 0.08 + 0.17 * rng->u();
                next = sylEnd + 0.03 + 0.08 * rng->u();
                f0 = 100.0 + 60.0 * rng->u();
            }
        }
        double v = room->at();
        if (t < sylEnd) {
            double s = 0.0;
            for (int h = 1; h <= 20; h++) s += std::sin(kTau * f0 * h * t) / h;
            const double env = std::sin(std::numbers::pi * std::clamp((sylEnd - t) / 0.15, 0.0, 1.0));
            v += amp(levelDbfs) * 0.6 * env * (s + 0.2 * rng->n());
        }
        return v;
    };
}
// Irregular hits (claps, knocks): about `rate` a second, each decaying over `decay` s, noise or a `lowHz` body.
std::function<double(double)> hits(double levelDbfs, double rate, double decay, double lowHz, uint32_t seed) {
    auto rng = std::make_shared<Rng>(Rng{seed});
    auto room = std::make_shared<Room>(-85.0, seed + 7);
    auto at = std::make_shared<std::array<double, 2>>(std::array<double, 2>{0.5, -10.0});  // next, last
    return [=](double t) {
        auto& [next, last] = *at;
        if (t >= next) {
            last = t;
            next = t + (0.5 + rng->u()) / rate;
        }
        const double a = t - last;
        const double body = lowHz > 0.0 ? std::sin(kTau * lowHz * a) : rng->n();
        return room->at() + amp(levelDbfs) * std::exp(-a / decay) * body;
    };
}
// An air conditioner: a 120 Hz hum with hiss, its blades beating at 0.8 Hz and the compressor clicking every 7 s.
std::function<double(double)> airConditioner(double levelDbfs) {
    auto rng = std::make_shared<Rng>(Rng{5});
    auto room = std::make_shared<Room>(-85.0, 13);
    return [=](double t) {
        double tone = 0.0;
        for (int h = 1; h <= 6; h++) tone += std::sin(kTau * 120.0 * h * t + h) / h;
        const double am = (0.7 + 0.3 * std::sin(kTau * 0.8 * t)) * (std::fmod(t, 7.0) < 0.15 ? 2.0 : 1.0);
        return room->at() + amp(levelDbfs) * am * (0.6 * tone + 0.3 * rng->n());
    };
}

// 13. Only music earns the big gain. Talk, a TV, claps, knocks and an air conditioner all have attacks and stand well
// over the room, so they are lifted no further than the cap for sound that is not yet music (about +14 dB), never
// toward the target: the picture moves about as little as without the gain, and no beat is invented.
void testRoomSoundsAreNotMusic() {
    std::printf("room sounds with no music (room -85 dBFS RMS), 60 s each:\n");
    struct Case {
        const char* name;
        std::function<std::function<double(double)>()> make;
    };
    const Case cases[] = {
        {"conversation, 60 dB SPL", [] { return speech(-64.0, 1); }},
        {"TV speech, 65 dB SPL", [] { return speech(-59.0, 3); }},
        {"claps, about 2 a second", [] { return hits(-40.0, 2.0, 0.015, 0.0, 4); }},
        {"door knocks, about 3 a second", [] { return hits(-55.0, 3.0, 0.03, 180.0, 6); }},
        {"air conditioner, 0.8 Hz beat", [] { return airConditioner(-68.0); }},
    };
    for (const Case& c : cases) {
        SoundEngine on(kRate);
        on.setAutoGain(true);
        SoundEngine off(kRate);
        const auto a = c.make();
        const auto b = c.make();
        const auto runOn = play(on, a, 60.0);
        const auto runOff = play(off, b, 60.0);
        float maxGain = 0.0f, maxS = 0.0f, maxSOff = 0.0f, maxDrive = 0.0f, maxDriveOff = 0.0f;
        int beats = 0, beatsOff = 0;
        double open = 0.0, openOff = 0.0;
        for (size_t i = 0; i < runOn.size(); i++) {
            const GeodeSoundFrame& f = runOn[i].f;
            const GeodeSoundFrame& g = runOff[i].f;
            maxGain = std::max(maxGain, runOn[i].gainDb);
            maxS = std::max(maxS, f.loudnessS);
            maxSOff = std::max(maxSOff, g.loudnessS);
            maxDrive = std::max(maxDrive, f.drive);
            maxDriveOff = std::max(maxDriveOff, g.drive);
            beats += f.beat > 0.0f ? 1 : 0;
            beatsOff += g.beat > 0.0f ? 1 : 0;
            open += f.loudnessM > 0.0f ? 1.0 / kFps : 0.0;
            openOff += g.loudnessM > 0.0f ? 1.0 / kFps : 0.0;
        }
        std::printf("  %-30s gain max %+5.1f dB | gate open %5.1f s (off %5.1f) | loudnessS max %.2f (off %.2f) | drive max %.2f (off %.2f) | %d beats (off %d)\n",
                    c.name, maxGain, open, openOff, maxS, maxSOff, maxDrive, maxDriveOff, beats, beatsOff);
        CHECK(maxGain <= 15.0f, "%s was lifted %+.1f dB, as music", c.name, maxGain);
        CHECK(maxDrive <= maxDriveOff + 0.10f && maxS <= maxSOff + 0.15f,
              "%s moved the picture: drive %.2f (off %.2f), loudnessS %.2f (off %.2f)", c.name, maxDrive, maxDriveOff, maxS, maxSOff);
        CHECK(beats <= beatsOff + 10, "%s fired %d beats (off %d)", c.name, beats, beatsOff);
    }
}

// 14. A voice in the gap between two songs ("that was great, what's next?", 1.2 s at 60 dB SPL) is no song: it is not
// heard through the last song's gain, and the gap still closes the gate for the 2 s that start the next song fresh.
// Also a room loud enough (-75 dBFS RMS) that the room alone is only some 10 dB under a moderate song. Each gap starts
// the music over exactly once: the musical epoch moves on by one from song to song, whether a voice spoke in the gap
// or not, and in a 10 s gap with the voice 3 s into it.
void testVoiceInTheGap() {
    std::printf("a gap between two songs, with and without a voice in it:\n");
    // song peak, room, voice, gap length, voice start (into the gap)
    const double cases[][5] = {{-55.0, -85.0, 1, 4.0, 1.0}, {-45.0, -85.0, 1, 4.0, 1.0}, {-55.0, -80.0, 1, 4.0, 1.0},
                               {-45.0, -80.0, 1, 4.0, 1.0}, {-35.0, -85.0, 1, 4.0, 1.0}, {-45.0, -75.0, 0, 4.0, 1.0},
                               {-45.0, -75.0, 1, 4.0, 1.0}, {-45.0, -85.0, 1, 10.0, 3.0}, {-45.0, -85.0, 0, 10.0, 3.0}};
    for (const auto& c : cases) {
        const double peak = c[0], roomRms = c[1];
        const bool voice = c[2] > 0.0;
        const double gapEnd = 30.0 + c[3], voiceAt = 30.0 + c[4];
        for (bool gained : {false, true}) {
            SoundEngine e(kRate);
            e.setAutoGain(gained);
            Room room(roomRms, 3);
            Noise hat;
            hat.state = 11;
            Rng breath{21};
            const auto sig = [&](double t) {
                double x = room.at();
                if (t < 30.0 || t >= gapEnd) {
                    const double ph = std::fmod(t, 0.5), e8 = std::fmod(t, 0.25);
                    x += amp(peak) * (0.9 * std::exp(-ph * 14.0) * std::sin(kTau * 55.0 * t) + 0.12 * std::exp(-e8 * 60.0) * hat.next() +
                                      0.25 * (0.6 + 0.4 * std::exp(-ph * 3.0)) * std::sin(kTau * 82.4 * t) +
                                      0.08 * (std::sin(kTau * 220.0 * t) + std::sin(kTau * 277.2 * t) + std::sin(kTau * 329.6 * t)));
                } else if (voice && t >= voiceAt && t < voiceAt + 1.2) {
                    const double sp = std::fmod(t - voiceAt, 0.2);
                    if (sp < 0.15) {
                        double s = 0.0;
                        for (int h = 1; h <= 20; h++) s += std::sin(kTau * 130.0 * h * t) / h;
                        x += amp(-64.0) * 0.6 * std::sin(std::numbers::pi * sp / 0.15) * (s + 0.2 * breath.n());
                    }
                }
                return x;
            };
            uint32_t epochA = 0;
            const auto run = play(e, sig, gapEnd + 11.0, [&](int i) {
                if (i == static_cast<int>(29.5 * kFps)) epochA = e.epoch();
            });
            const uint32_t epochs = e.epoch() - epochA;
            double closed = 0.0, maxClosed = 0.0;
            for (const Frame& fr : run) {
                if (fr.t > 29.5 && fr.t < gapEnd + 0.5) {
                    closed = fr.f.loudnessM <= 0.0f ? closed + 1.0 / kFps : 0.0;
                    maxClosed = std::max(maxClosed, closed);
                }
            }
            const Lifted l = lifted(run, gapEnd);
            std::printf("  song %.0f dBFS, room %.0f dBFS RMS, %2.0f s gap, %-8s gain %-3s: gate shut %.2f s in the gap; after it %+.1f dB, %d beats; %u new epoch(s)\n",
                        peak, roomRms, c[3], voice ? "voice" : "no voice", gained ? "on" : "off", maxClosed, l.gainDb, l.beats, epochs);
            if (!gained) continue;
            CHECK(maxClosed >= 2.0, "song %.0f, room %.0f, %s: the gate shut only %.2f s of the %.0f s gap", peak, roomRms,
                  voice ? "a voice in the gap" : "no voice", maxClosed, c[3]);
            CHECK(epochs == 1, "song %.0f, room %.0f, %.0f s gap, %s: the music started over %u times, not once", peak, roomRms, c[3],
                  voice ? "a voice in the gap" : "no voice", epochs);
        }
    }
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
    testMidSongStart();
    testPadIntro();
    testSources();
    testMidSongGap();
    testSongEndsOverSteadySound();
    testRoomSoundsAreNotMusic();
    testVoiceInTheGap();
    if (failures == 0) std::printf("auto_gain_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
