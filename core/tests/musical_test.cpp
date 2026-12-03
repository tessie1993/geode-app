// Host test for the musical layer (core/sound: Rhythm, Harmony, Form) and the musical intelligence
// database's scale catalogue (core/sound/ScaleTable.inc), built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Icore core/tests/musical_test.cpp core/sound/*.cpp -o musical_test && ./musical_test
// Synthetic signals only, so every number here is reproducible.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <functional>
#include <numbers>
#include <string>
#include <utility>
#include <vector>

#include "sound/Form.hpp"
#include "sound/Harmony.hpp"
#include "sound/Rhythm.hpp"
#include "sound/SoundEngine.hpp"

using namespace geode::sound;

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

double hzOf(double midi) { return 440.0 * std::pow(2.0, (midi - 69.0) / 12.0); }

// Writes exactly the audio up to each frame's end, then steps: what the export path does.
GeodeSoundFrame run(SoundEngine& e, const std::function<float(double)>& signal, double seconds, double fps = 60.0) {
    const int rate = e.sampleRateHz();
    std::vector<float> buf;
    GeodeSoundFrame f{};
    int64_t done = 0;
    for (int i = 1; i <= static_cast<int>(seconds * fps); i++) {
        const int64_t end = std::llround(i * rate / fps);
        buf.resize(static_cast<size_t>(2 * (end - done)));
        for (int64_t s = done; s < end; s++) buf[2 * (s - done)] = buf[2 * (s - done) + 1] = signal(static_cast<double>(s) / rate);
        e.write(buf.data(), static_cast<int>(end - done), 2);
        done = end;
        e.step(static_cast<float>(1.0 / fps), f);
    }
    return f;
}

// The catalogue as the docs list it: ids unique, every mask holds its root, Ionian first.
void testCatalogue() {
    CHECK(scaleCount() == 46, "%d scales", scaleCount());
    CHECK(std::string(scaleInfo(0).id) == "ionian", "%s", scaleInfo(0).id);
    for (int i = 0; i < scaleCount(); i++) {
        const ScaleInfo& s = scaleInfo(i);
        CHECK((s.mask & 1u) != 0, "%s has no root", s.id);
        CHECK(s.brightness >= -1.0f && s.brightness <= 1.0f && s.tension >= 0.0f && s.tension <= 1.0f, "%s out of range", s.id);
        for (int j = 0; j < i; j++) CHECK(std::string(s.id) != scaleInfo(j).id, "%s twice", s.id);
    }
}

// A melody walking a scale over a drone on its root names that scale, on that root.
void testScales() {
    struct Case {
        const char* id;
        int root;
        std::vector<int> steps;
    };
    const Case cases[] = {
        {"ionian", 60, {0, 2, 4, 5, 7, 9, 11}},     {"aeolian", 57, {0, 2, 3, 5, 7, 8, 10}},
        {"dorian", 62, {0, 2, 3, 5, 7, 9, 10}},     {"lydian", 65, {0, 2, 4, 6, 7, 9, 11}},
        {"phrygian", 64, {0, 1, 3, 5, 7, 8, 10}},   {"minor_pentatonic", 57, {0, 3, 5, 7, 10}},
        {"whole_tone", 60, {0, 2, 4, 6, 8, 10}},    {"harmonic_minor", 64, {0, 2, 3, 5, 7, 8, 11}},
    };
    float lydianBright = 0.0f;
    float phrygianBright = 1.0f;
    for (const Case& c : cases) {
        SoundEngine e(44100);
        // The reading every two seconds, printed only when the last one is wrong: where it went astray.
        std::string trail;
        GeodeSoundFrame f{};
        for (int part = 0; part < 10; part++) {
            f = run(e, [&, part](double t) {
                t += 2.0 * part;
                const int step = c.steps[static_cast<size_t>(t / 0.25) % c.steps.size()];
                const double hz = hzOf(c.root + step);
                // The drone marks the root, so it sits where the chroma listens (Harmony hears 250–2000 Hz):
                // A3 is 220 Hz, and the A cases drone an octave up instead of going unheard.
                const double drone = hzOf(hzOf(c.root) < 250.0 ? c.root + 12 : c.root);
                return static_cast<float>(0.2 * std::sin(kTau * hz * t) + 0.1 * std::sin(2 * kTau * hz * t) + 0.12 * std::sin(kTau * drone * t));
            }, 2.0);
            char at[64];
            std::snprintf(at, sizeof at, " %ds:%s/%ld", 2 * part + 2, f.scale >= 0.0f ? scaleInfo(static_cast<int>(f.scale)).id : "-",
                          std::lround(f.scaleRoot * 12.0f));
            trail += at;
        }
        const char* got = f.scale >= 0.0f ? scaleInfo(static_cast<int>(f.scale)).id : "-";
        CHECK(std::string(got) == c.id, "%s on %d read as %s;%s", c.id, c.root, got, trail.c_str());
        CHECK(std::lround(f.scaleRoot * 12.0f) == c.root % 12, "%s root %f", c.id, f.scaleRoot * 12.0f);
        CHECK(f.scaleFit > 0.5f, "%s fit %f", c.id, f.scaleFit);
        if (std::string(c.id) == "lydian") lydianBright = f.scaleBrightness;
        if (std::string(c.id) == "phrygian") phrygianBright = f.scaleBrightness;
    }
    CHECK(lydianBright > 0.8f && phrygianBright < 0.3f, "lydian %f, phrygian %f", lydianBright, phrygianBright);
}

// Kick-like click tracks with an accented first beat: tempo within 2%, locked, every beat trigger within
// 50 ms of a click from 10 s on, every downbeat on an accented click, and the beat phase on the click: its
// mean signed offset from the clicks within 5 ms (beat triggers land on frames, 17 ms apart; the phase is
// read at the frame's own instant, so it says where the oscillator puts the beat).
//
// No tempo is preferred: the ten tempos span the range music is made in, each must be read as itself
// (never its half or double), and all ten are treated alike: the same confidence within 0.1 and the first
// beat within a second of each other. A tracker that weighs tempos fails the ends of this list.
void testClickTracks() {
    float confLow = 1.0f;
    float confHigh = 0.0f;
    double lockFirst = 1e9;
    double lockLast = 0.0;
    for (double bpm : {60.0, 75.0, 90.0, 100.0, 110.0, 128.0, 140.0, 150.0, 174.0, 190.0}) {
        const double period = 60.0 / bpm;
        SoundEngine e(44100);
        int beats = 0;
        int aligned = 0;
        int downs = 0;
        int downAligned = 0;
        std::string trail;  // every downbeat and musical event, printed only on a failure
        double offset = 0.0;  // the beat phase's signed lead over the clicks, s, summed over locked frames
        int phased = 0;
        GeodeSoundFrame last{};
        const int rate = e.sampleRateHz();
        std::vector<float> buf;
        int64_t done = 0;
        double lockAt = -1.0;
        bool guessedEarly = false;
        for (int i = 1; i <= 60 * 20; i++) {
            const int64_t end = std::llround(i * rate / 60.0);
            buf.resize(static_cast<size_t>(2 * (end - done)));
            for (int64_t s = done; s < end; s++) {
                const double t = static_cast<double>(s) / rate;
                const int k = static_cast<int>(t / period);
                const double u = t - k * period;
                const double amp = k % 4 == 0 ? 0.8 : 0.35;
                const float v = static_cast<float>(amp * std::exp(-u * 25.0) * std::sin(kTau * 60.0 * u) +
                                                   0.3 * std::exp(-u * 200.0) * std::sin(kTau * 3000.0 * u));
                buf[2 * (s - done)] = buf[2 * (s - done) + 1] = v;
            }
            e.write(buf.data(), static_cast<int>(end - done), 2);
            done = end;
            e.step(1.0f / 60.0f, last);
            const double t = i / 60.0;
            if (last.beat > 0.0f && lockAt < 0.0) lockAt = t;
            // Two beats of any tempo cannot have been heard yet: there is no tempo, and nothing counts.
            if (t < 2.0 * period && (last.bpm != 0.0f || last.beatCount != 0.0f || last.beat > 0.0f)) guessedEarly = true;
            // The trail covers the whole run (beat count in brackets), so a failure shows where the bar
            // stood before the checked stretch and what moved it.
            if (last.downbeat > 0.0f || last.harmonicChange > 0.0f || last.drop > 0.0f || last.sectionChange > 0.0f) {
                const char* what = last.downbeat > 0.0f ? "down" : last.drop > 0.0f ? "drop" : last.sectionChange > 0.0f ? "section" : "harm";
                char at[64];
                std::snprintf(at, sizeof at, " %s %.3f[%.0f] (%+.3f)", what, t, last.beatCount, std::remainder(t, 4.0 * period));
                trail += at;
            }
            if (t <= 10.0) continue;
            if (last.beatConf > 0.35f) {
                offset += std::remainder(static_cast<double>(last.beatPhase) - t / period, 1.0) * period;
                phased++;
            }
            if (last.beat > 0.0f) {
                beats++;
                if (std::fabs(std::remainder(t, period)) < 0.05) aligned++;
            }
            if (last.downbeat > 0.0f) {
                downs++;
                if (std::fabs(std::remainder(t, 4.0 * period)) < 0.05) downAligned++;
            }
        }
        const int expected = static_cast<int>(10.0 / period);
        const double lead = phased > 0 ? offset / phased : 1.0;
        std::printf("  click %3.0f BPM read %7.2f, confidence %.2f, first beat at %.2f s, beat phase %+.1f ms from the clicks\n", bpm,
                    last.bpm, last.beatConf, lockAt, 1000.0 * lead);
        CHECK(!guessedEarly, "%.0f BPM: a tempo or a beat before two clicks were heard", bpm);
        confLow = std::min(confLow, last.beatConf);
        confHigh = std::max(confHigh, last.beatConf);
        lockFirst = std::min(lockFirst, lockAt);
        lockLast = std::max(lockLast, lockAt);
        CHECK(std::fabs(lead) < 0.005, "%.0f BPM: the beat phase runs %+.1f ms from the clicks", bpm, 1000.0 * lead);
        CHECK(std::fabs(last.bpm / bpm - 1.0) < 0.02, "%.0f BPM read %.2f", bpm, last.bpm);
        CHECK(last.beatConf > 0.35f, "%.0f BPM confidence %f", bpm, last.beatConf);
        CHECK(beats >= expected - 1 && aligned == beats, "%.0f BPM: %d beats (%d expected), %d on a click", bpm, beats, expected, aligned);
        CHECK(downs >= expected / 4 - 1 && downAligned == downs, "%.0f BPM: %d downbeats, %d on beat one;%s", bpm, downs, downAligned,
              trail.c_str());
    }
    CHECK(confHigh - confLow < 0.1f, "confidence differs by tempo: %.2f to %.2f", confLow, confHigh);
    CHECK(lockFirst > 0.0 && lockLast - lockFirst < 1.0, "the first beat comes at %.2f to %.2f s, depending on the tempo", lockFirst, lockLast);
}

// The ambiguous case, where a tempo bias shows: a click on every beat and a quieter one on every "and".
// Both the beat and its double are in the signal, and only the evidence may choose between them. The same
// pattern is played at eight tempos, slow enough that both levels are inside the search range, so the pair
// sits below, around and above every tempo a tracker could be centred on. The level read must be the
// same at all eight: a pull toward any centre reads the double at the slow end and the beat at the fast
// end. A quiet "and" reads as the beat everywhere, a loud one as its double everywhere.
void testNoTempoCentre() {
    std::printf("no tempo centre:\n");
    for (double andGain : {0.2, 0.9}) {
        double first = 0.0;
        std::string read;
        bool same = true;
        for (double bpm : {45.0, 56.0, 68.0, 80.0, 95.0, 112.0, 126.0, 144.0}) {
            const double period = 60.0 / bpm;
            SoundEngine e(44100);
            const GeodeSoundFrame f = run(e, [&](double t) {
                const double u = std::fmod(t, period);
                const double v = std::fmod(t + 0.5 * period, period);
                auto click = [](double x) {
                    return std::exp(-x * 25.0) * std::sin(kTau * 60.0 * x) + 0.4 * std::exp(-x * 200.0) * std::sin(kTau * 3000.0 * x);
                };
                return static_cast<float>(0.7 * (click(u) + andGain * click(v)));
            }, 16.0);
            const double level = f.bpm / bpm;
            char one[32];
            std::snprintf(one, sizeof one, " %.0f:x%.2f", bpm, level);
            read += one;
            if (first == 0.0) first = level;
            same = same && std::fabs(level / first - 1.0) < 0.02;
        }
        std::printf("  and at %.1f:%s\n", andGain, read.c_str());
        CHECK(same, "the level read depends on the tempo (and at %.1f):%s", andGain, read.c_str());
        const double expected = andGain < 0.5 ? 1.0 : 2.0;
        CHECK(std::fabs(first / expected - 1.0) < 0.02, "and at %.1f read x%.2f of the beat, x%.0f expected", andGain, first, expected);
    }
}

// The level is the evidence's, never the order of the lags: a pulse with a quiet one between its beats (a
// seventh of its height in the onset envelope) is read as the pulse, not its double, and with the one between
// as loud as the beat it is read as the double. Band powers go straight into Rhythm, so the envelope's
// heights are exact.
void testLevelByEvidence() {
    std::printf("level by evidence:\n");
    const int rate = 44100;
    const int hop = 512;
    const double hopSeconds = static_cast<double>(hop) / rate;
    for (double bpm : {71.0, 97.0}) {
        for (float between : {0.07f, 1.0f}) {
            Rhythm r;
            r.configure(rate, hop);
            const double half = 30.0 / bpm;
            for (int64_t h = 0; h < static_cast<int64_t>(12.0 / hopSeconds); h++) {
                // The half beat that begins within this hop, if one does: even ones are beats, odd ones between.
                const int64_t k = static_cast<int64_t>(std::floor(static_cast<double>(h + 1) * hopSeconds / half));
                const bool begins = k > static_cast<int64_t>(std::floor(static_cast<double>(h) * hopSeconds / half));
                std::array<float, Rhythm::kBands> power{};
                power.fill(1e-4f);
                if (begins) power.fill(k % 2 == 0 ? 1.0f : between);
                r.hop(power);
            }
            GeodeSoundFrame f{};
            r.read(0, 0.0f, f);
            const double level = f.bpm / bpm;
            const double expected = between < 0.5f ? 1.0 : 2.0;
            std::printf("  %.0f BPM, between at %.2f: read %.2f (x%.2f)\n", bpm, static_cast<double>(between), static_cast<double>(f.bpm), level);
            CHECK(std::fabs(level / expected - 1.0) < 0.02, "%.0f BPM, between at %.2f: read x%.2f of the beat, x%.0f expected", bpm,
                  static_cast<double>(between), level, expected);
        }
    }
}

// Nothing to hear a tempo in: there is none. No number stands in for it, and nothing counts beats.
void testNoTempoIsNoTempo() {
    SoundEngine silent(44100);
    const GeodeSoundFrame quiet = run(silent, [](double) { return 0.0f; }, 12.0);
    CHECK(quiet.bpm == 0.0f && quiet.beatCount == 0.0f && quiet.barCount == 0.0f && quiet.beatConf == 0.0f,
          "silence: %.1f BPM, %.0f beats, %.0f bars, confidence %.2f", quiet.bpm, quiet.beatCount, quiet.barCount, quiet.beatConf);
    SoundEngine tone(44100);
    const GeodeSoundFrame held = run(tone, [](double t) { return static_cast<float>(0.3 * std::sin(kTau * 220.0 * t)); }, 12.0);
    CHECK(held.bpm == 0.0f && held.beatCount == 0.0f && held.barCount == 0.0f, "a held tone: %.1f BPM, %.0f beats, %.0f bars", held.bpm,
          held.beatCount, held.barCount);
}

// I–vi–IV–V in C, two seconds a chord: C major, and a harmonic change near most chord changes.
void testChordProgression() {
    const int chords[4][3] = {{60, 64, 67}, {57, 60, 64}, {53, 57, 60}, {55, 59, 62}};
    SoundEngine e(44100);
    const int rate = e.sampleRateHz();
    std::vector<float> buf;
    int64_t done = 0;
    GeodeSoundFrame f{};
    int changes = 0;
    int nearBoundary = 0;
    for (int i = 1; i <= 60 * 32; i++) {
        const int64_t end = std::llround(i * rate / 60.0);
        buf.resize(static_cast<size_t>(2 * (end - done)));
        for (int64_t s = done; s < end; s++) {
            const double t = static_cast<double>(s) / rate;
            const int* c = chords[static_cast<int>(t / 2.0) % 4];
            double v = 0.0;
            for (int n = 0; n < 3; n++) {
                const double hz = hzOf(c[n] + 12);
                v += 0.1 * std::sin(kTau * hz * t) + 0.04 * std::sin(2 * kTau * hz * t);
            }
            buf[2 * (s - done)] = buf[2 * (s - done) + 1] = static_cast<float>(v);
        }
        e.write(buf.data(), static_cast<int>(end - done), 2);
        done = end;
        e.step(1.0f / 60.0f, f);
        const double t = i / 60.0;
        if (t > 8.0 && f.harmonicChange > 0.0f) {
            changes++;
            const double since = std::fmod(t, 2.0);
            if (since < 0.8) nearBoundary++;
        }
    }
    CHECK(std::lround(f.keyRoot * 12.0f) == 0 && f.keyMajor > 0.5f, "key root %f major %f", f.keyRoot * 12.0f, f.keyMajor);
    CHECK(changes >= 9 && nearBoundary == changes, "%d harmonic changes in 12 boundaries, %d near one", changes, nearBoundary);
    float seventh = f.tension;
    SoundEngine cluster(44100);
    const GeodeSoundFrame g = run(cluster, [](double t) {
        double v = 0.0;
        for (int n : {60, 61, 62, 66}) v += 0.1 * std::sin(kTau * hzOf(n + 12) * t);
        return static_cast<float>(v);
    }, 6.0);
    CHECK(g.tension > seventh + 0.2f, "a cluster (%f) is tenser than triads (%f)", g.tension, seventh);
}

struct Noise {
    uint32_t state = 7;
    float next() {
        state = state * 1664525u + 1013904223u;
        return static_cast<float>(state >> 8) / 8388608.0f - 1.0f;
    }
};

// 141 BPM: a verse (kick, bass, hats) for 14 bars, an 8-bar build (no kick or bass; rising noise, a rising
// sweep and a snare roll that doubles every two bars), then the drop (kick and a louder bass) for 16 s.
// The kick and bass are at 56.4 Hz, 24 cycles a beat, so every beat is the same sound: off a whole number
// of cycles, the kick adds to the bass on one beat and cancels it on the next, a song whose beats alternate
// loud and soft, which the evidence reads at half the tempo.
void testBuildAndDrop() {
    SoundEngine e(44100);
    Noise noise;
    const double p = 60.0 / 141.0;
    const double hz = 24.0 / p;
    const double buildAt = 14 * 4 * p;
    const double dropAt0 = 22 * 4 * p;
    const int frames = static_cast<int>((dropAt0 + 16.0) * 60.0);
    const int dropStateFrame = static_cast<int>((dropAt0 + 2.0) * 60.0);
    const int dropIdFrame = static_cast<int>((dropAt0 + 10.0) * 60.0);
    float buildPeak = 0.0f;
    bool sawBuildState = false;
    double dropAt = -1.0;
    int dropState = -1;
    float verseId = -1.0f;
    float dropId = -1.0f;
    float weakestDrop = 2.0f;
    const int rate = e.sampleRateHz();
    std::vector<float> buf;
    int64_t done = 0;
    GeodeSoundFrame f{};
    for (int i = 1; i <= frames; i++) {
        const int64_t end = std::llround(i * rate / 60.0);
        buf.resize(static_cast<size_t>(2 * (end - done)));
        for (int64_t s = done; s < end; s++) {
            const double t = static_cast<double>(s) / rate;
            const double u = std::fmod(t, p);
            double v = 0.0;
            if (t < buildAt || t >= dropAt0) {
                v += 0.6 * std::exp(-u * 20.0) * std::sin(kTau * hz * u);
                v += 0.25 * std::sin(kTau * hz * t) * (t >= dropAt0 ? 1.4 : 1.0);
                v += 0.05 * std::exp(-std::fmod(t, p / 2) * 300.0) * noise.next();
            } else {
                const double x = (t - buildAt) / (dropAt0 - buildAt);
                v += (0.02 + 0.2 * x) * noise.next();
                v += 0.05 * std::sin(kTau * (1000.0 + 5000.0 * x) * t);
                const double div = x < 0.25 ? p : x < 0.5 ? p / 2 : x < 0.75 ? p / 4 : p / 8;
                const double r = std::fmod(t, div);
                v += (0.2 + 0.3 * x) * std::exp(-r * 60.0) * (0.7 * noise.next() + 0.3 * std::sin(kTau * 200.0 * r));
            }
            buf[2 * (s - done)] = buf[2 * (s - done) + 1] = static_cast<float>(v);
        }
        e.write(buf.data(), static_cast<int>(end - done), 2);
        done = end;
        e.step(1.0f / 60.0f, f);
        const double t = i / 60.0;
        if (t > buildAt + 4.0 && t < dropAt0) {
            buildPeak = std::max(buildPeak, f.buildUp);
            sawBuildState = sawBuildState || std::lround(f.sectionState) == GEODE_SECTION_BUILD;
        }
        if (t > buildAt - 4.0 && t < buildAt) verseId = f.sectionId;
        if (f.drop > 0.0f && dropAt < 0.0) dropAt = t;
        if (f.drop > 0.0f) weakestDrop = std::min(weakestDrop, f.drop);
        if (i == dropStateFrame) dropState = static_cast<int>(std::lround(f.sectionState));
        if (i == dropIdFrame) dropId = f.sectionId;
    }
    CHECK(buildPeak > 0.5f, "build-up peaked at %f", buildPeak);
    CHECK(sawBuildState, "the section state never read Build");
    CHECK(dropAt >= dropAt0 && dropAt < dropAt0 + 0.5, "drop at %f, the drop starts at %f", dropAt, dropAt0);
    CHECK(dropState == GEODE_SECTION_DROP, "state %d after the drop", dropState);
    CHECK(dropId == verseId, "the drop's kick and bass (%f) are the verse's material (%f)", dropId, verseId);
    // Form's one floor: an event fires at kEventFloor..1 or not at all (a 0.3 never reaches a consumer).
    CHECK(weakestDrop >= Form::kEventFloor && weakestDrop <= 1.0f, "a drop fired at %f, outside kEventFloor..1", weakestDrop);
}

// A B A, 12 bars each at 93 BPM: A a C major pad with kick and hats, B an F# pad over a low buzz. The
// change into B and back into A fires within two bars, nowhere else, and A comes back under its own id.
void testSectionsReturn() {
    SoundEngine e(44100);
    Noise noise;
    const double p = 60.0 / 93.0;
    const double bLen = 12 * 4 * p;
    std::vector<double> changes;
    float idA = -1.0f;
    float idB = -1.0f;
    float idA2 = -1.0f;
    float weakest = 2.0f;
    const int rate = e.sampleRateHz();
    std::vector<float> buf;
    int64_t done = 0;
    GeodeSoundFrame f{};
    for (int i = 1; i <= static_cast<int>(3 * bLen * 60.0); i++) {
        const int64_t end = std::llround(i * rate / 60.0);
        buf.resize(static_cast<size_t>(2 * (end - done)));
        for (int64_t s = done; s < end; s++) {
            const double t = static_cast<double>(s) / rate;
            const double u = std::fmod(t, p);
            const bool b = t >= bLen && t < 2 * bLen;
            double v = 0.5 * std::exp(-u * 20.0) * std::sin(kTau * 50.0 * u);
            for (int n : b ? std::vector<int>{66, 70, 73} : std::vector<int>{60, 64, 67}) v += 0.06 * std::sin(kTau * hzOf(n + 12) * t);
            if (b) {
                v += 0.15 * (std::fmod(t * 82.0, 1.0) * 2.0 - 1.0);
            } else {
                v += 0.06 * std::exp(-std::fmod(t, p / 2) * 300.0) * noise.next();
            }
            buf[2 * (s - done)] = buf[2 * (s - done) + 1] = static_cast<float>(v);
        }
        e.write(buf.data(), static_cast<int>(end - done), 2);
        done = end;
        e.step(1.0f / 60.0f, f);
        const double t = i / 60.0;
        if (f.sectionChange > 0.0f) changes.push_back(t);
        if (f.sectionChange > 0.0f) weakest = std::min(weakest, f.sectionChange);
        if (f.drop > 0.0f) weakest = std::min(weakest, f.drop);
        if (i == static_cast<int>((bLen - 2.0) * 60.0)) idA = f.sectionId;
        if (i == static_cast<int>((2 * bLen - 2.0) * 60.0)) idB = f.sectionId;
        if (i == static_cast<int>((3 * bLen - 2.0) * 60.0)) idA2 = f.sectionId;
    }
    bool intoB = false;
    bool backToA = false;
    bool stray = false;
    for (double t : changes) {
        if (t >= bLen && t <= bLen + 8 * p + 0.5) {
            intoB = true;
        } else if (t >= 2 * bLen && t <= 2 * bLen + 8 * p + 0.5) {
            backToA = true;
        } else {
            stray = true;
        }
    }
    CHECK(intoB && backToA && !stray, "%zu section changes; into B %d, back to A %d, stray %d", changes.size(), intoB, backToA, stray);
    CHECK(idA == idA2 && idA != idB, "ids A %f, B %f, A again %f", idA, idB, idA2);
    CHECK(weakest >= Form::kEventFloor, "an event fired at %f, under Form's floor", weakest);
}

// The same input gives the same frames, bit for bit (live and export agree).
// One frame the way a live renderer takes it: the frame's audio is written, then (when the player named a
// track boundary since the last frame) trackBoundary(), then the step (the live frame's feed, then
// Renderer::beginFrame).
void frameOf(SoundEngine& e, const std::function<float(double)>& signal, int i, bool boundary, GeodeSoundFrame& f,
             std::vector<float>& buf) {
    const int rate = e.sampleRateHz();
    const int64_t from = std::llround((i - 1) * rate / 60.0);
    const int64_t end = std::llround(i * rate / 60.0);
    buf.resize(static_cast<size_t>(2 * (end - from)));
    for (int64_t s = from; s < end; s++) buf[2 * (s - from)] = buf[2 * (s - from) + 1] = signal(static_cast<double>(s) / rate);
    e.write(buf.data(), static_cast<int>(end - from), 2);
    if (boundary) e.trackBoundary();
    e.step(1.0f / 60.0f, f);
}

// Clicks at `bpm` from `start` (the same click as testClickTracks), the downbeat loud.
float clicks(double t, double start, double bpm) {
    const double period = 60.0 / bpm;
    const double local = t - start;
    const int k = static_cast<int>(local / period);
    const double u = local - k * period;
    const double amp = k % 4 == 0 ? 0.8 : 0.35;
    return static_cast<float>(amp * std::exp(-u * 25.0) * std::sin(kTau * 60.0 * u) +
                              0.3 * std::exp(-u * 200.0) * std::sin(kTau * 3000.0 * u));
}

// A gapless next track (#460): 90 BPM clicks for 20 s, then 128 BPM with no gap and no silence, so neither
// the tap's epoch nor the 2 s silence rule can tell. The engine the player named the boundary to forgets the
// tempo at once and fires a full section change; the one it was not named to still holds the old tempo on
// that frame. Twenty seconds later the named one reads the new track's own tempo.
void testTrackBoundaryTempo() {
    constexpr double kSwitch = 20.0;
    auto song = [](double t) { return t < kSwitch ? clicks(t, 0.0, 90.0) : clicks(t, kSwitch, 128.0); };
    SoundEngine named(44100);
    SoundEngine unnamed(44100);
    std::vector<float> buf;
    GeodeSoundFrame a{};
    GeodeSoundFrame b{};
    const int switchFrame = static_cast<int>(kSwitch * 60.0) + 1;  // the first frame of the new track
    int changesAfter = 0;
    for (int i = 1; i <= 60 * 40; i++) {
        const bool boundary = i == switchFrame;
        frameOf(named, song, i, boundary, a, buf);
        frameOf(unnamed, song, i, false, b, buf);
        if (boundary) {
            CHECK(a.sectionChange == 1.0f, "the boundary fires a full section change, read %f", a.sectionChange);
            CHECK(a.bpm == 0.0f && a.beatCount == 0.0f, "the tempo starts over: bpm %f, beat %f", a.bpm, a.beatCount);
            CHECK(a.sectionId == 0.0f && a.sectionBars == 0.0f, "the form starts over: section %f, bars %f", a.sectionId, a.sectionBars);
            CHECK(b.bpm > 0.0f && b.beatCount > 0.0f, "unnamed, the old tempo carries on: bpm %f, beat %f", b.bpm, b.beatCount);
        } else if (i > switchFrame && a.sectionChange > 0.0f) {
            changesAfter++;
        }
    }
    CHECK(std::fabs(a.bpm / 128.0 - 1.0) < 0.03, "the next track's own tempo: read %.2f", a.bpm);
    CHECK(changesAfter <= 1, "the boundary is one event, not a burst: %d more section changes", changesAfter);
}

// The same for the key: I–vi–IV–V in C for 24 s, then the same in F# with no gap. On the boundary frame the
// named engine's key clarity starts again from nothing while the unnamed one is still sure of C; by the end
// the named one reads F# major.
void testTrackBoundaryKey() {
    const int chords[4][3] = {{60, 64, 67}, {57, 60, 64}, {53, 57, 60}, {55, 59, 62}};
    constexpr double kSwitch = 24.0;
    auto song = [&chords](double t) {
        const int shift = t < kSwitch ? 0 : 6;
        const int* c = chords[static_cast<int>(t / 2.0) % 4];
        double v = 0.0;
        for (int n = 0; n < 3; n++) {
            const double hz = hzOf(c[n] + 12 + shift);
            v += 0.1 * std::sin(kTau * hz * t) + 0.04 * std::sin(2 * kTau * hz * t);
        }
        return static_cast<float>(v);
    };
    SoundEngine named(44100);
    SoundEngine unnamed(44100);
    std::vector<float> buf;
    GeodeSoundFrame a{};
    GeodeSoundFrame b{};
    const int switchFrame = static_cast<int>(kSwitch * 60.0) + 1;
    for (int i = 1; i <= 60 * 56; i++) {
        const bool boundary = i == switchFrame;
        frameOf(named, song, i, boundary, a, buf);
        frameOf(unnamed, song, i, false, b, buf);
        if (boundary) {
            CHECK(a.keyClarity < 0.05f, "the key starts over: clarity %f", a.keyClarity);
            CHECK(b.keyClarity > 0.25f, "unnamed, still sure of the old key: clarity %f", b.keyClarity);
            CHECK(a.scale == -1.0f && a.keyMajor == 0.5f, "no scale and no mode yet, as a reset engine: scale %f, major %f", a.scale,
                  a.keyMajor);
            CHECK(named.keptHop(0)->emotion.confidence > 0.3f, "the old song was felt: confidence %f", named.keptHop(0)->emotion.confidence);
        }
        if (i == switchFrame + 1) {
            const Emotion::State& felt = named.keptHop(0)->emotion;
            CHECK(felt.confidence == 0.0f && felt.scale == -1, "the feeling starts over with the song: confidence %f, scale %d",
                  felt.confidence, felt.scale);
            CHECK(unnamed.keptHop(0)->emotion.confidence > 0.3f, "unnamed, the old feeling carries on: confidence %f",
                  unnamed.keptHop(0)->emotion.confidence);
        }
    }
    // F# major, or its relative D# minor: the same notes, so either says the old key of C is gone.
    const long root = std::lround(a.keyRoot * 12.0f) % 12;
    CHECK((root == 6 && a.keyMajor > 0.5f) || (root == 3 && a.keyMajor <= 0.5f), "the next track's key: root %f major %f",
          a.keyRoot * 12.0f, a.keyMajor);
}

// A pause holds the song (the owner's rule, #460): 20 s of 128 BPM clicks, 5 s with nothing written (a
// paused player writes no audio), then the clicks again. With the player as the source the first frame
// back still has the tempo; with the mic or another app's audio as the source the 2 s silence rule
// re-warms, and the tempo starts over.
void testPauseHoldsTempo() {
    const std::function<float(double)> silence = [](double) { return 0.0f; };
    auto song = [](double t) { return clicks(t, 0.0, 128.0); };
    SoundEngine player(44100);
    SoundEngine capture(44100);
    player.setPlayerSource(true);
    std::vector<float> buf;
    GeodeSoundFrame a{};
    GeodeSoundFrame b{};
    const int pauseFrom = 20 * 60 + 1;
    const int pauseTo = 25 * 60;  // the last silent frame
    // Half a second back: the gate opens on a momentary loudness (400 ms), so one click in a 16 ms frame is not yet music.
    const int kBack = 30;
    for (int i = 1; i <= pauseTo + kBack; i++) {
        if (i >= pauseFrom && i <= pauseTo) {
            player.step(1.0f / 60.0f, a);  // a paused player writes nothing
            frameOf(capture, silence, i, false, b, buf);  // a quiet capture still delivers zeros
            continue;
        }
        frameOf(player, song, i, false, a, buf);
        frameOf(capture, song, i, false, b, buf);
    }
    CHECK(std::fabs(a.bpm / 128.0 - 1.0) < 0.03, "the player's pause holds the tempo: read %.2f", a.bpm);
    CHECK(a.beatCount > 0.0f, "and the beat count, read %f", a.beatCount);
    CHECK(b.bpm == 0.0f && b.beatCount == 0.0f, "a capture's silence re-warms: bpm %f, beat %f", b.bpm, b.beatCount);
}

// The same for the key: I–vi–IV–V in C for 24 s, 5 s paused (the capture hears zeros), then C again. Under the player
// the key and its clarity hold; under a capture the key's clarity starts over from nothing.
void testPauseHoldsKey() {
    const std::function<float(double)> silence = [](double) { return 0.0f; };
    const int chords[4][3] = {{60, 64, 67}, {57, 60, 64}, {53, 57, 60}, {55, 59, 62}};
    auto song = [&chords](double t) {
        const int* c = chords[static_cast<int>(t / 2.0) % 4];
        double v = 0.0;
        for (int n = 0; n < 3; n++) {
            const double hz = hzOf(c[n] + 12);
            v += 0.1 * std::sin(kTau * hz * t) + 0.04 * std::sin(2 * kTau * hz * t);
        }
        return static_cast<float>(v);
    };
    SoundEngine player(44100);
    SoundEngine capture(44100);
    player.setPlayerSource(true);
    std::vector<float> buf;
    GeodeSoundFrame a{};
    GeodeSoundFrame b{};
    const int pauseFrom = 24 * 60 + 1;
    const int pauseTo = 29 * 60;
    for (int i = 1; i <= pauseTo + 1; i++) {
        if (i >= pauseFrom && i <= pauseTo) {
            player.step(1.0f / 60.0f, a);  // a paused player writes nothing
            frameOf(capture, silence, i, false, b, buf);  // a quiet capture still delivers zeros
            continue;
        }
        frameOf(player, song, i, false, a, buf);
        frameOf(capture, song, i, false, b, buf);
    }
    CHECK(std::lround(a.keyRoot * 12.0f) % 12 == 0 && a.keyClarity > 0.25f, "the player's pause holds the key: root %f clarity %f",
          a.keyRoot * 12.0f, a.keyClarity);
    CHECK(b.keyClarity < 0.05f, "a capture's silence re-warms the key: clarity %f", b.keyClarity);
}

// The capture's re-warm after two seconds of silence is a new song for the feeling too: the next hops hear no
// confidence left from the last one.
void testRewarmStartsTheFeelingOver() {
    const std::function<float(double)> silence = [](double) { return 0.0f; };
    const int chords[4][3] = {{57, 60, 64}, {62, 65, 69}, {64, 68, 71}, {57, 60, 64}};
    auto song = [&chords](double t) {
        const int* c = chords[static_cast<int>(t / 1.0) % 4];
        double v = 0.0;
        for (int n = 0; n < 3; n++) {
            const double hz = hzOf(c[n] + 12);
            v += 0.1 * std::sin(kTau * hz * t) + 0.04 * std::sin(2 * kTau * hz * t);
        }
        return static_cast<float>(v);
    };
    SoundEngine capture(44100);
    std::vector<float> buf;
    GeodeSoundFrame f{};
    const int pauseFrom = 16 * 60 + 1;
    const int pauseTo = 20 * 60;
    float before = 0.0f;
    for (int i = 1; i <= pauseTo + 30; i++) {
        frameOf(capture, i >= pauseFrom && i <= pauseTo ? silence : song, i, false, f, buf);
        if (i == pauseFrom - 1) before = capture.keptHop(0)->emotion.confidence;
    }
    CHECK(before > 0.3f, "the first song was felt: confidence %f", before);
    const float after = capture.keptHop(0)->emotion.confidence;
    CHECK(after < 0.02f, "half a second into the next one, nothing of it is left: confidence %f", after);
}

// The musical epoch: every start over (a reset, a track boundary, the capture's re-warm) moves it on, carried by every
// hop's feeling and by step()'s; a new play (resetEmotion) and the player's pause, which keep Form's sections, do not.
void testEpochs() {
    const std::function<float(double)> silence = [](double) { return 0.0f; };
    const std::function<float(double)> song = [](double t) {
        return static_cast<float>(0.1 * std::sin(kTau * 220.0 * t) + clicks(t, 0.0, 141.0));
    };
    std::vector<float> buf;
    GeodeSoundFrame f{};
    SoundEngine e(44100);
    int i = 1;
    const auto play = [&](const std::function<float(double)>& signal, double seconds) {
        for (const int end = i + static_cast<int>(seconds * 60.0); i < end; i++) frameOf(e, signal, i, false, f, buf);
    };
    play(song, 2.0);
    const uint32_t first = e.keptHop(0)->emotion.epoch;
    CHECK(first != 0, "a running engine has an epoch: %u", first);
    CHECK(e.emotion().epoch == first, "step()'s feeling carries it: %u, %u", e.emotion().epoch, first);
    CHECK(e.keptHop(e.historyHops() - 1)->emotion.epoch == first, "every hop of it does");
    e.resetEmotion();
    play(song, 1.0);
    CHECK(e.keptHop(0)->emotion.epoch == first, "a new play is no start over: %u, %u", e.keptHop(0)->emotion.epoch, first);
    frameOf(e, song, i++, true, f, buf);
    play(song, 0.5);
    const uint32_t boundary = e.keptHop(0)->emotion.epoch;
    CHECK(boundary != first && e.emotion().epoch == boundary, "a track boundary moves it on: %u after %u", boundary, first);
    e.reset();
    play(song, 0.5);
    const uint32_t seek = e.keptHop(0)->emotion.epoch;
    CHECK(seek != boundary && seek != first, "so does a reset (a seek): %u", seek);
    play(silence, 3.0);
    CHECK(e.keptHop(0)->emotion.epoch == seek, "silence alone is no start over");
    play(song, 0.5);
    const uint32_t rewarmed = e.keptHop(0)->emotion.epoch;
    CHECK(rewarmed != seek && rewarmed != boundary && rewarmed != first, "the capture's re-warm, sound after 2 s of silence: %u", rewarmed);

    SoundEngine player(44100);
    player.setPlayerSource(true);
    i = 1;
    for (const int end = 2 * 60; i < end; i++) frameOf(player, song, i, false, f, buf);
    const uint32_t held = player.keptHop(0)->emotion.epoch;
    for (const int end = i + 3 * 60; i < end; i++) frameOf(player, silence, i, false, f, buf);
    for (const int end = i + 60; i < end; i++) frameOf(player, song, i, false, f, buf);
    CHECK(player.keptHop(0)->emotion.epoch == held, "the player's quiet moments hold it, as they hold the song");
}

// The key's mode is the held key's: at a change from C major to A minor the frame never names C minor or A major,
// keys that are not there.
void testKeyNamesItsOwnMode() {
    const int major[4][3] = {{60, 64, 67}, {65, 69, 72}, {67, 71, 74}, {60, 64, 67}};
    const int minor[4][3] = {{57, 60, 64}, {62, 65, 69}, {64, 68, 71}, {57, 60, 64}};
    constexpr double kSwitch = 20.0;
    auto song = [&](double t) {
        const int* c = (t < kSwitch ? major : minor)[static_cast<int>(t / 1.0) % 4];
        double v = 0.0;
        for (int n = 0; n < 3; n++) {
            const double hz = hzOf(c[n] + 12);
            v += 0.1 * std::sin(kTau * hz * t) + 0.04 * std::sin(2 * kTau * hz * t);
        }
        return static_cast<float>(v);
    };
    SoundEngine e(44100);
    std::vector<float> buf;
    GeodeSoundFrame f{};
    int wrong = 0;
    for (int i = 1; i <= 60 * 45; i++) {
        frameOf(e, song, i, false, f, buf);
        const long root = std::lround(f.keyRoot * 12.0f) % 12;
        const bool majorRead = f.keyMajor >= 0.5f;
        if (f.keyClarity >= 0.2f && ((root == 0 && !majorRead) || (root == 9 && majorRead))) wrong++;
    }
    CHECK(wrong == 0, "%d frames named C minor or A major", wrong);
    CHECK(std::lround(f.keyRoot * 12.0f) % 12 == 9 && f.keyMajor < 0.5f, "the new key: root %f major %f", f.keyRoot * 12.0f, f.keyMajor);
}

void testDeterministic() {
    auto music = [](double t) {
        const double beat = std::fmod(t, 0.5);
        return static_cast<float>(0.5 * std::exp(-beat * 30.0) * std::sin(kTau * 55.0 * t) + 0.1 * std::sin(kTau * hzOf(64) * t));
    };
    SoundEngine a(48000);
    SoundEngine b(48000);
    const GeodeSoundFrame fa = run(a, music, 12.0);
    const GeodeSoundFrame fb = run(b, music, 12.0);
    CHECK(std::memcmp(&fa, &fb, sizeof fa) == 0, "two runs diverged");
}


// ---- Beat tracking on synthesized grooves ------------------------------------------------------------
//
// Drum-machine voices on a bar of four beats, so a groove states where its beats are and the tracker's
// tempo and beat phase can be scored against them. Each voice is shaped like the real thing in the bands
// the tracker hears: a kick sweeps 150 → 50 Hz with a short click, a bass note is a sustained 55 Hz sine
// with its octave, hats are high-passed noise (closed: 12 ms, open: 100 ms), a snare is noise over a body.
enum class Voice { kKick, kSnare, kClosedHat, kOpenHat, kBass };

struct Part {
    Voice voice;
    double gain;
    std::vector<double> beats;  // positions in the bar, in beats, 0 ≤ b < 4
    double from = 0.0;          // seconds: the part plays only from here
};

struct Groove {
    const char* name;
    double bpm;
    std::vector<Part> parts;
    double seconds = 30.0;
    double settle = 12.0;  // beats before this are not scored, and the tracker must have locked by then
    double otherLevel = 0.0;  // another metrical level that also counts as right (half-time), BPM
    // Why the tracker still gets this groove wrong, or null. A known failure is reported, not counted,
    // and counted the day it passes, so the mark is taken off with the fix.
    const char* knownFailure = nullptr;
};

double voiceAt(Voice v, double u, double white, double hp) {
    switch (v) {
        case Voice::kKick: {
            const double phase = kTau * (50.0 * u + (100.0 / 30.0) * (1.0 - std::exp(-30.0 * u)));
            return std::exp(-u * 18.0) * std::sin(phase) + 0.3 * std::exp(-u * 200.0) * std::sin(kTau * 3000.0 * u);
        }
        case Voice::kSnare:
            return std::exp(-u * 20.0) * (0.7 * white + 0.3 * std::sin(kTau * 185.0 * u));
        case Voice::kClosedHat:
            return std::exp(-u * 80.0) * hp;
        case Voice::kOpenHat:
            return std::exp(-u * 10.0) * hp;
        case Voice::kBass: {
            const double env = std::min(1.0, u / 0.006) * (u < 0.2 ? 1.0 : std::exp(-(u - 0.2) * 60.0));
            return env * (std::sin(kTau * 55.0 * u) + 0.4 * std::sin(kTau * 110.0 * u));
        }
    }
    return 0.0;
}

struct GrooveSynth {
    const Groove& g;
    Noise noise;
    double prevWhite = 0.0;

    explicit GrooveSynth(const Groove& groove) : g(groove) {}
    float at(double t) {
        const double white = noise.next();
        const double hp = 0.5 * (white - prevWhite);
        prevWhite = white;
        const double period = 60.0 / g.bpm;
        const double bar = std::floor(t / (4.0 * period));
        double v = 0.0;
        for (const Part& p : g.parts) {
            // The part's latest hit at or before t, in this bar or the last.
            double last = -1.0;
            for (double k : {bar - 1.0, bar}) {
                for (double b : p.beats) {
                    const double te = (4.0 * k + b) * period;
                    if (te <= t && te >= p.from && te > last) last = te;
                }
            }
            if (last >= 0.0 && t - last < 1.0) v += p.gain * voiceAt(p.voice, t - last, white, hp);
        }
        return static_cast<float>(v);
    }
};

struct BeatScore {
    float bpm = 0.0f;
    double level = 0.0;     // the groove's level the reading is scored at, BPM
    double lockAt = -1.0;   // the first beat trigger, s
    int beats = 0;          // beat triggers after settle
    int onBeat = 0;         // ... within 50 ms of a beat
    int offBeat = 0;        // ... within 50 ms of the "and"
    double phaseErr = 1.0;  // mean |beatPhase − true phase| after settle, in beats
};

BeatScore listen(const Groove& g) {
    SoundEngine e(44100);
    GrooveSynth synth(g);
    const int rate = e.sampleRateHz();
    std::vector<float> buf;
    std::vector<double> beatTimes;
    std::vector<std::pair<double, float>> phases;
    GeodeSoundFrame f{};
    BeatScore s;
    int64_t done = 0;
    for (int i = 1; i <= static_cast<int>(g.seconds * 60.0); i++) {
        const int64_t end = std::llround(i * rate / 60.0);
        buf.resize(static_cast<size_t>(2 * (end - done)));
        for (int64_t k = done; k < end; k++) buf[2 * (k - done)] = buf[2 * (k - done) + 1] = synth.at(static_cast<double>(k) / rate);
        e.write(buf.data(), static_cast<int>(end - done), 2);
        done = end;
        e.step(1.0f / 60.0f, f);
        const double t = i / 60.0;
        if (f.beat > 0.0f && s.lockAt < 0.0) s.lockAt = t;
        if (t <= g.settle) continue;
        if (f.beat > 0.0f) beatTimes.push_back(t);
        phases.emplace_back(t, f.beatPhase);
    }
    s.bpm = f.bpm;
    s.level = g.bpm;
    if (g.otherLevel > 0.0 && std::fabs(std::log(s.bpm / g.otherLevel)) < std::fabs(std::log(s.bpm / g.bpm))) s.level = g.otherLevel;
    const double period = 60.0 / s.level;
    s.beats = static_cast<int>(beatTimes.size());
    for (double t : beatTimes) {
        if (std::fabs(std::remainder(t, period)) < 0.05) s.onBeat++;
        if (std::fabs(std::remainder(t - 0.5 * period, period)) < 0.05) s.offBeat++;
    }
    double err = 0.0;
    for (const auto& [t, phase] : phases) err += std::fabs(std::remainder(phase - t / period, 1.0));
    s.phaseErr = phases.empty() ? 1.0 : err / static_cast<double>(phases.size());
    std::printf("  %-26s %6.1f BPM read %7.2f  lock %5.2f s  %3d beats, %3d on, %3d on the and  phase err %.3f\n",
                g.name, g.bpm, s.bpm, s.lockAt, s.beats, s.onBeat, s.offBeat, s.phaseErr);
    return s;
}

// The groove is heard right: the tempo of one of its levels within 2 %, locked before scoring starts, a
// beat trigger on nearly every beat and 90 % of them within 50 ms of the beat, and the beat phase a
// fifth of a beat or less off on average.
void checkGroove(const Groove& g) {
    const BeatScore s = listen(g);
    const double expected = (g.seconds - g.settle) * s.level / 60.0;
    const bool tempo = std::fabs(s.bpm / s.level - 1.0) < 0.02;
    const bool locked = s.lockAt > 0.0 && s.lockAt <= g.settle;
    const bool counted = s.beats >= expected - 2.0;
    const bool onBeat = s.onBeat >= 0.9 * s.beats && s.offBeat == 0;
    const bool phase = s.phaseErr < 0.1;
    if (g.knownFailure != nullptr) {
        const bool passes = tempo && locked && counted && onBeat && phase;
        if (!passes) std::printf("    known failure: %s\n", g.knownFailure);
        CHECK(!passes, "%s now passes: take off its known-failure mark", g.name);
        return;
    }
    CHECK(tempo, "%s: %.1f BPM read %.2f", g.name, g.bpm, s.bpm);
    CHECK(locked, "%s: locked at %.2f s (by %.0f s)", g.name, s.lockAt, g.settle);
    CHECK(counted, "%s: %d beats, %.0f expected", g.name, s.beats, expected);
    CHECK(onBeat, "%s: %d beats, %d on the beat, %d on the and", g.name, s.beats, s.onBeat, s.offBeat);
    CHECK(phase, "%s: beat phase off by %.3f of a beat on average", g.name, s.phaseErr);
}

// The kick and an off-beat bass note are both rises in the low bands, and no onset function tells them
// apart: the beat needs kick events that reject bass notes, then a phase arbiter on top of them
constexpr const char* kNeedsKickModel = "the low bands hear the bass as a kick; needs a kick model and the phase arbiter";

// Two known failures (PR #300), at 77 and 93 BPM:
// a kick on every beat under an open hat on every "and" (the hat's peak 18 dB and 4 dB under the kick's),
// and a kick on 1 and 3 under a bass note on every "and", the bass quiet and loud.
void testOffbeatGrooves() {
    const std::vector<double> fours = {0, 1, 2, 3};
    const std::vector<double> ands = {0.5, 1.5, 2.5, 3.5};
    std::printf("off-beat grooves:\n");
    for (double hat : {0.1, 0.5}) {
        char name[48];
        std::snprintf(name, sizeof name, "kick 1-4, open hat %.1f", hat);
        Groove g{name, 77.0, {{Voice::kKick, 0.8, fours}, {Voice::kOpenHat, hat, ands}}};
        // A hat 4 dB under the kick on every "and" is a pulse of 8ths: the double tempo is in the signal
        // as much as the kick's, and the evidence may read either.
        if (hat > 0.3) g.otherLevel = 2.0 * g.bpm;
        checkGroove(g);
    }
    for (double bass : {0.15, 0.4}) {
        char name[48];
        std::snprintf(name, sizeof name, "kick 1+3, bass %.2f on and", bass);
        Groove g{name, 93.0, {{Voice::kKick, 0.8, {0, 2}}, {Voice::kBass, bass, ands}}};
        g.knownFailure = kNeedsKickModel;
        checkGroove(g);
    }
}

// The regression set every tracker change must keep: the common shapes of a beat, one each.
void testGrooveRegressions() {
    const std::vector<double> fours = {0, 1, 2, 3};
    const std::vector<double> eighths = {0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5};
    const std::vector<double> ands = {0.5, 1.5, 2.5, 3.5};
    std::printf("groove regressions:\n");
    checkGroove({"four on the floor", 124.0, {{Voice::kKick, 0.8, fours}, {Voice::kSnare, 0.3, {1, 3}}, {Voice::kClosedHat, 0.15, eighths}}});
    // Kick on 1 and the "and" of 3, snare on 2 and 4: the snare holds the grid.
    Groove breakbeat{"breakbeat", 96.0, {{Voice::kKick, 0.8, {0, 2.5}}, {Voice::kSnare, 0.4, {1, 3}}, {Voice::kClosedHat, 0.15, eighths}}};
    breakbeat.knownFailure = "the kicks sit 2.5 and 1.5 beats apart and the 1.5 reads as the period (64 BPM); needs kick and snare events";
    checkGroove(breakbeat);
    // Hats on the 140 grid, the kick on 1 and the snare on 3: 140 or the felt 70 are both right.
    Groove half{"half-time", 140.0, {{Voice::kKick, 0.8, {0}}, {Voice::kSnare, 0.4, {2}}, {Voice::kClosedHat, 0.15, eighths}}};
    half.otherLevel = 70.0;
    checkGroove(half);
    const std::vector<double> swung = {0, 2.0 / 3.0, 1, 5.0 / 3.0, 2, 8.0 / 3.0, 3, 11.0 / 3.0};
    checkGroove({"swung 8ths", 110.0, {{Voice::kKick, 0.8, {0, 2}}, {Voice::kSnare, 0.4, {1, 3}}, {Voice::kClosedHat, 0.2, swung}}});
    // House: a kick on every beat and the bass on every "and".
    Groove house{"off-beat bass", 124.0, {{Voice::kKick, 0.8, fours}, {Voice::kBass, 0.3, ands}, {Voice::kClosedHat, 0.1, ands}}};
    house.knownFailure = kNeedsKickModel;
    checkGroove(house);
    // Eight seconds of hats alone, then the kick: the grid lands on the kick once it comes.
    Groove intro{"hat intro, then kick", 128.0, {{Voice::kClosedHat, 0.2, eighths}, {Voice::kKick, 0.8, fours, 8.0}}};
    intro.seconds = 34.0;
    intro.settle = 18.0;
    checkGroove(intro);
}

// The mic and another app's audio arrive at whatever level the room and the phone make: an unprocessed mic
// reads 94 dB SPL as about -36 dBFS (CDD 5.11), so music at a quiet room level peaks around -55 dBFS, under
// the -55 LUFS gate. A four-on-the-floor peaking at -55 dBFS from a source other than the player must still
// lock and fire its first beat within 10 s at its own tempo (the gain lifts it once the tracker has been sure of the
// beat for 3 s, and the beat fires once the gate opens on it); the same groove from the player is heard as it is (its loudness is the
// track's, no gain), and broadband noise peaking at -80 dBFS, a room with nothing playing, never opens the
// gate or fires a beat.
void testQuietSourceAutoGain() {
    std::printf("quiet source auto gain:\n");
    const std::vector<double> fours = {0, 1, 2, 3};
    const std::vector<double> eighths = {0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5};
    const Groove g{"four on the floor", 124.0, {{Voice::kKick, 0.8, fours}, {Voice::kSnare, 0.3, {1, 3}}, {Voice::kClosedHat, 0.15, eighths}}};
    // The groove's own peak over four bars, to scale it to -55 dBFS.
    double peak = 0.0;
    {
        GrooveSynth probe(g);
        const int measured = static_cast<int>(4.0 * 4.0 * 60.0 / g.bpm * 44100.0);
        for (int k = 0; k < measured; k++) peak = std::max(peak, std::fabs(static_cast<double>(probe.at(k / 44100.0))));
    }
    const double grooveScale = std::pow(10.0, -55.0 / 20.0) / peak;
    const double noiseScale = std::pow(10.0, -80.0 / 20.0);  // Noise.next() peaks at 1
    struct Heard {
        double lockAt = -1.0;
        int beats = 0;
        bool gateOpened = false;
        GeodeSoundFrame last{};
    };
    const auto hear = [](bool player, const std::function<float(double)>& signal, double seconds) {
        SoundEngine e(44100);
        // As a live renderer sets the analysis up for its source (Renderer::beginFrame, PlayerSignals::autoGainSource).
        e.setPlayerSource(player);
        e.setAutoGain(!player);
        Heard h;
        const int rate = e.sampleRateHz();
        std::vector<float> buf;
        int64_t done = 0;
        for (int i = 1; i <= static_cast<int>(seconds * 60.0); i++) {
            const int64_t end = std::llround(i * rate / 60.0);
            buf.resize(static_cast<size_t>(2 * (end - done)));
            for (int64_t k = done; k < end; k++) buf[2 * (k - done)] = buf[2 * (k - done) + 1] = signal(static_cast<double>(k) / rate);
            e.write(buf.data(), static_cast<int>(end - done), 2);
            done = end;
            e.step(1.0f / 60.0f, h.last);
            if (h.last.beat > 0.0f) {
                h.beats++;
                if (h.lockAt < 0.0) h.lockAt = i / 60.0;
            }
            if (h.last.loudnessM > 0.0f) h.gateOpened = true;
        }
        std::printf("  %s: %.2f BPM, first beat %.2f s, %d beats, loudness M %.2f, auto gain %+.1f dB\n", player ? "player" : "other ",
                    h.last.bpm, h.lockAt, h.beats, h.last.loudnessM, e.autoGainDb());
        return h;
    };
    {
        GrooveSynth synth(g);
        const Heard h = hear(false, [&](double t) { return static_cast<float>(grooveScale * synth.at(t)); }, 20.0);
        CHECK(h.lockAt > 0.0 && h.lockAt <= 10.0, "a quiet four-on-the-floor from the mic: first beat at %.2f s (by 10 s)", h.lockAt);
        CHECK(std::fabs(h.last.bpm / g.bpm - 1.0) < 0.02, "a quiet four-on-the-floor from the mic: %.1f BPM read %.2f", g.bpm, h.last.bpm);
    }
    {
        GrooveSynth synth(g);
        const Heard h = hear(true, [&](double t) { return static_cast<float>(grooveScale * synth.at(t)); }, 20.0);
        CHECK(h.beats == 0 && !h.gateOpened, "the player's quiet track is heard as it is: %d beats, the gate %s", h.beats,
              h.gateOpened ? "opened" : "closed");
    }
    {
        Noise noise;
        const Heard h = hear(false, [&](double) { return static_cast<float>(noiseScale * noise.next()); }, 40.0);
        CHECK(h.beats == 0 && h.last.bpm == 0.0f, "noise at -80 dBFS: %d beats, %.2f BPM", h.beats, h.last.bpm);
        CHECK(!h.gateOpened, "noise at -80 dBFS opened the gate");
    }
}


// Music without a beat never locks: a pad that swells slowly, steady noise, and noise bursts at random
// times (an irregular texture on no grid). The tracker may guess a tempo; it must not fire beats.
void testBeatless() {
    std::printf("beatless:\n");
    struct Case {
        const char* name;
        std::function<float(double, Noise&)> signal;
        const char* knownFailure = nullptr;
    };
    const Case cases[] = {
        {"pad", [](double t, Noise&) {
             double v = 0.0;
             for (int n : {57, 60, 64, 69}) v += 0.08 * std::sin(kTau * hzOf(n) * t);
             return static_cast<float>(v * (0.6 + 0.4 * std::sin(kTau * 0.07 * t)));
         }},
        {"steady noise", [](double, Noise& n) { return 0.2f * n.next(); }},
        {"random bursts", [](double t, Noise& n) {
             // Bursts at Poisson times (mean gap 0.3 s, off any grid), each decaying in 40 ms.
             static const std::vector<double> starts = [] {
                 std::vector<double> s;
                 uint32_t state = 12345;
                 for (double at = 0.0; at < 60.0;) {
                     state = state * 1664525u + 1013904223u;
                     at += -0.3 * std::log((static_cast<double>(state >> 8) + 1.0) / 16777217.0);
                     s.push_back(at);
                 }
                 return s;
             }();
             const auto it = std::upper_bound(starts.begin(), starts.end(), t);
             if (it == starts.begin()) return 0.0f;
             const double u = t - *(it - 1);
             return static_cast<float>(0.5 * std::exp(-u * 25.0) * n.next() + 0.4 * std::exp(-u * 25.0) * std::sin(kTau * 70.0 * u));
         },
         "random kick-like bursts still reach the lock line now and then; the lock has no beat-support test yet"},
    };
    for (const Case& c : cases) {
        SoundEngine e(44100);
        Noise noise;
        int beats = 0;
        const int rate = e.sampleRateHz();
        std::vector<float> buf;
        GeodeSoundFrame f{};
        int64_t done = 0;
        for (int i = 1; i <= 60 * 40; i++) {
            const int64_t end = std::llround(i * rate / 60.0);
            buf.resize(static_cast<size_t>(2 * (end - done)));
            for (int64_t k = done; k < end; k++) buf[2 * (k - done)] = buf[2 * (k - done) + 1] = c.signal(static_cast<double>(k) / rate, noise);
            e.write(buf.data(), static_cast<int>(end - done), 2);
            done = end;
            e.step(1.0f / 60.0f, f);
            if (f.beat > 0.0f) beats++;
        }
        std::printf("  %-26s %d beat triggers in 40 s, confidence %.2f\n", c.name, beats, f.beatConf);
        if (c.knownFailure != nullptr) {
            if (beats > 0) std::printf("    known failure: %s\n", c.knownFailure);
            CHECK(beats > 0, "%s now passes: take off its known-failure mark", c.name);
            continue;
        }
        CHECK(beats == 0, "%s: %d beat triggers", c.name, beats);
    }
}

}  // namespace

// A pause is not a new track (#368): five seconds with nothing written (the player paused) must not
// re-warm the engine, so on resume the tempo it locked is still there. Only written silence re-warms.
void testPauseKeepsTempo() {
    const double bpm = 128.0;
    const double period = 60.0 / bpm;
    SoundEngine e(44100);
    double offset = 0.0;
    const auto click = [&](double t) {
        t += offset;
        const double u = t - std::floor(t / period) * period;
        return static_cast<float>(0.8 * std::exp(-u * 25.0) * std::sin(kTau * 60.0 * u) + 0.3 * std::exp(-u * 200.0) * std::sin(kTau * 3000.0 * u));
    };
    GeodeSoundFrame f = run(e, click, 15.0);
    offset = 15.0;
    CHECK(std::fabs(f.bpm / bpm - 1.0) < 0.02, "before the pause read %.2f", f.bpm);
    for (int i = 0; i < 5 * 60; i++) e.step(1.0f / 60.0f, f);  // paused: frames go on, no audio
    f = run(e, click, 0.5);
    CHECK(std::fabs(f.bpm / bpm - 1.0) < 0.02, "half a second after a 5 s pause read %.2f BPM (re-warmed?)", f.bpm);
}

int main() {
    testCatalogue();
    testScales();
    testClickTracks();
    testNoTempoCentre();
    testLevelByEvidence();
    testNoTempoIsNoTempo();
    testPauseKeepsTempo();
    testChordProgression();
    testBuildAndDrop();
    testSectionsReturn();
    testTrackBoundaryTempo();
    testTrackBoundaryKey();
    testPauseHoldsTempo();
    testPauseHoldsKey();
    testRewarmStartsTheFeelingOver();
    testEpochs();
    testKeyNamesItsOwnMode();
    testDeterministic();
    testOffbeatGrooves();
    testGrooveRegressions();
    testQuietSourceAutoGain();
    testBeatless();
    if (failures == 0) std::printf("musical_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
