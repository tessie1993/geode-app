// Host test: the beat-grid waves and band spikes appended to the reaction sources, and the sources before them
// held to what main shipped. core/tests/react_sources_main.txt is every earlier source's catalogue row and its
// values over a fixed run of wild frames, written by this test's --write on main before the new sources existed.
// Built with the runner's own compiler in CI (core/tests/host-tests.txt: beat_sources_test).
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <sstream>
#include <string>
#include <vector>

#include "sound/Emotion.hpp"
#include "sound/SoundFrame.h"
#include "viz/modulation/Reactions.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

constexpr int kMainSources = 159;
constexpr int kWildFrames = 400;
constexpr int kSnapshotEvery = 40;

struct Lcg {
    std::uint32_t s;
    float next() {
        s = s * 1664525u + 1013904223u;
        return static_cast<float>(s >> 8) / 16777216.0f;
    }
};

std::string row(int i) {
    const ReactSourceInfo& s = reactSourceInfo(static_cast<ReactSource>(i));
    return "row|" + std::to_string(i) + "|" + s.name + "|" + s.label + "|" + s.group + "|" + (s.event ? "1" : "0") + "|" +
           std::to_string(static_cast<int>(s.circle)) + "|" + std::to_string(reactSourceField(static_cast<ReactSource>(i)));
}

// Every earlier source's value at each snapshot of a seeded run of frames, some with a feeling, at mixed frame rates.
std::vector<std::string> wildValues() {
    std::vector<std::string> out;
    ReactSignals s;
    Lcg g{12345u};
    const float dts[] = {1.0f / 60.0f, 1.0f / 30.0f, 1.0f / 144.0f};
    for (int n = 0; n < kWildFrames; ++n) {
        GeodeSoundFrame f{};
        float* x = reinterpret_cast<float*>(&f);
        for (int k = 0; k < GEODE_SOUND_SCALARS + GEODE_SOUND_EQ_BANDS; ++k) x[k] = g.next() < 0.3f ? 0.0f : 4.0f * g.next() - 0.5f;
        geode::sound::Emotion::State feel;
        feel.valence = 2.0f * g.next() - 1.0f;
        feel.energy = g.next();
        feel.tension = g.next();
        feel.sharpness = 2.0f * g.next() - 1.0f;
        for (float& v : feel.gems) v = g.next();
        feel.degreeAccent = g.next() < 0.2f ? g.next() : 0.0f;
        s.step(f, dts[n % 3], n % 2 == 0 ? &feel : nullptr);
        if ((n + 1) % kSnapshotEvery != 0) continue;
        for (int i = 0; i < kMainSources; ++i) {
            char line[96];
            std::snprintf(line, sizeof line, "value|%d|%d|%.9g", n, i, static_cast<double>(s.value(static_cast<ReactSource>(i))));
            out.emplace_back(line);
        }
    }
    return out;
}

int write(const char* path) {
    std::ofstream out(path, std::ios::binary);
    for (int i = 0; i < kMainSources; ++i) out << row(i) << "\n";
    for (const std::string& v : wildValues()) out << v << "\n";
    return out.good() ? 0 : 1;
}

void earlierSourcesAsMainShippedThem(const char* path) {
    std::ifstream in(path, std::ios::binary);
    check(in.good(), std::string("the fixture reads: ") + path);
    std::vector<std::string> rows;
    std::vector<std::string> values;
    for (std::string line; std::getline(in, line);) (line.rfind("row|", 0) == 0 ? rows : values).push_back(line);
    check(static_cast<int>(rows.size()) == kMainSources, "the fixture lists main's sources");
    check(kReactSourceCount >= kMainSources, "sources are only ever appended");
    for (int i = 0; i < kMainSources && i < static_cast<int>(rows.size()); ++i) {
        check(row(i) == rows[static_cast<size_t>(i)], "source " + std::to_string(i) + " is as main had it: " + row(i) + " vs " + rows[static_cast<size_t>(i)]);
    }
    const std::vector<std::string> now = wildValues();
    check(now.size() == values.size(), "the wild run has main's snapshots");
    for (size_t k = 0; k < now.size() && k < values.size(); ++k) {
        int n0 = 0, i0 = 0, n1 = 0, i1 = 0;
        double v0 = 0.0, v1 = 0.0;
        std::sscanf(values[k].c_str(), "value|%d|%d|%lf", &n0, &i0, &v0);
        std::sscanf(now[k].c_str(), "value|%d|%d|%lf", &n1, &i1, &v1);
        if (n0 != n1 || i0 != i1 || std::fabs(v0 - v1) > 1e-5) {
            check(false, "source " + std::to_string(i0) + " reads as main did at frame " + std::to_string(n0) + ": " + now[k] + " vs " + values[k]);
        }
    }
}

double frac(double x) { return x - std::floor(x); }

constexpr float kBpm = 128.0f;
constexpr float kDt = 1.0f / 60.0f;
constexpr double kPi = 3.14159265358979323846;

// A 4/4 grid `beats` in (32 to the phrase): the phases, counts and the beat triggers Rhythm gives at that point.
GeodeSoundFrame grid(double beats, double lastBeats, float conf, float bpm = kBpm) {
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bpm = bpm;
    f.beatConf = conf;
    const double b = frac(beats / 32.0) * 32.0;
    f.beatPhase = static_cast<float>(frac(b));
    f.barPhase = static_cast<float>(frac(b / 4.0));
    f.phrasePhase = static_cast<float>(b / 32.0);
    f.beatCount = static_cast<float>(std::fmod(std::floor(beats), 4096.0));
    f.barCount = static_cast<float>(std::fmod(std::floor(beats / 4.0), 4096.0));
    if (std::floor(beats) != std::floor(lastBeats)) f.beat = conf;
    return f;
}

float cosWave(double phase) { return static_cast<float>(0.5 + 0.5 * std::cos(2.0 * kPi * phase)); }
float triWave(double phase) { return static_cast<float>(std::fabs(1.0 - 2.0 * frac(phase))); }

struct Wave {
    ReactSource source;
    double beats;  // its period; 0 for the phrase ramp
    bool sine;
};
constexpr Wave kWaves[] = {
    {ReactSource::BeatSin1, 1, true}, {ReactSource::BeatSin2, 2, true}, {ReactSource::BeatSin4, 4, true}, {ReactSource::BeatSin8, 8, true},
    {ReactSource::BeatTri1, 1, false}, {ReactSource::BeatTri2, 2, false}, {ReactSource::BeatTri4, 4, false}, {ReactSource::BeatTri8, 8, false},
    {ReactSource::BarSin, 4, true}, {ReactSource::PhraseRamp, 0, false},
};

float expected(const Wave& w, double beats) {
    if (w.beats == 0) return static_cast<float>(frac(beats / 32.0));
    const double phase = frac(beats / w.beats);
    return w.sine ? cosWave(phase) : triWave(phase);
}

std::string nameOf(ReactSource s) { return reactSourceInfo(s).name; }

// The most a wave may move in one frame: its steepest slope over the frame's beats, plus what the fade adds.
float stepBound(const Wave& w) {
    const double slope = w.beats == 0 ? 1.0 / 32.0 : (w.sine ? kPi : 2.0) / w.beats;
    return static_cast<float>(1.25 * slope * kBpm / 60.0 * kDt) + 0.015f;
}

// How far apart two readings of a wave are; the phrase ramp's are on its circle.
float apart(const Wave& w, float a, float b) {
    const float d = std::fabs(a - b);
    return w.beats == 0 ? std::min(d, 1.0f - d) : d;
}

// Locked: each wave is its shape on the music's own grid (BeatSin4 one cycle a bar), continuous frame to frame
// (the phrase ramp's wrap aside), across the phrase's end.
void wavesRideTheGrid() {
    ReactSignals s;
    double beats = 0.0;
    double last = -1.0;
    for (int n = 0; n < 120; ++n) {  // two seconds to lock and fade in
        s.step(grid(beats, last, 0.9f), kDt);
        last = beats;
        beats += kBpm / 60.0 * kDt;
    }
    std::vector<float> prev(std::size(kWaves), -1.0f);
    int peaks = 0;
    float before = -1.0f;
    bool rising = false;
    const double start = beats;
    while (beats < start + 40.0) {
        s.step(grid(beats, last, 0.9f), kDt);
        for (size_t k = 0; k < std::size(kWaves); ++k) {
            const Wave& w = kWaves[k];
            const float v = s.value(w.source);
            check(apart(w, v, expected(w, beats)) < 2e-3f, nameOf(w.source) + " reads its shape on the grid at beat " + std::to_string(beats) + ": " + std::to_string(v));
            if (prev[k] >= 0.0f) check(apart(w, v, prev[k]) <= stepBound(w), nameOf(w.source) + " moves without a jump");
            check(v >= 0.0f && v <= 1.0f, "a wave stays in 0..1");
            prev[k] = v;
        }
        const float bar = s.value(ReactSource::BeatSin4);
        if (before >= 0.0f && bar < before && rising) ++peaks;
        rising = before >= 0.0f && bar > before;
        before = bar;
        last = beats;
        beats += kBpm / 60.0 * kDt;
    }
    check(peaks == 10, "BeatSin4 peaks once a bar: " + std::to_string(peaks) + " peaks in ten bars");
}

// Unlocked (the certainty gone, or no tempo): every wave glides to 0.5 over about a second, no jump, and comes
// back on the grid where the music is when it locks again.
void wavesRestWhileUnlocked() {
    for (const bool noTempo : {false, true}) {
        ReactSignals s;
        double beats = 0.0;
        double last = -1.0;
        float moved = 0.0f;
        float away = 0.0f;
        const auto run = [&](float conf, float bpm, int frames) {
            moved = 0.0f;
            away = 0.0f;
            for (int n = 0; n < frames; ++n) {
                std::vector<float> was;
                for (const Wave& w : kWaves) was.push_back(s.value(w.source));
                s.step(grid(beats, last, conf, bpm), kDt);
                for (size_t k = 0; k < std::size(kWaves); ++k) {
                    const float v = s.value(kWaves[k].source);
                    moved = std::max(moved, apart(kWaves[k], v, was[k]) - stepBound(kWaves[k]));
                    away = std::max(away, std::fabs(v - 0.5f));
                }
                last = beats;
                beats += kBpm / 60.0 * kDt;
            }
        };
        run(0.9f, kBpm, 180);
        check(away > 0.45f, "locked, the waves swing");
        const float conf = noTempo ? 0.9f : 0.05f;
        const float bpm = noTempo ? 0.0f : kBpm;
        run(conf, bpm, 12);
        check(away > 0.3f, "a fifth of a second unlocked, the fade has only begun");
        check(moved <= 0.0f, "the fade begins without a jump");
        run(conf, bpm, 24);
        check(away > 0.02f && away < 0.45f, "half a second unlocked, the waves are on their way to 0.5");
        run(conf, bpm, 36);
        check(moved <= 0.0f, "the fade ends without a jump");
        run(conf, bpm, 60);
        check(away < 1e-6f, noTempo ? "with no tempo every wave rests at 0.5" : "unlocked, every wave rests at 0.5");
        run(0.9f, kBpm, 30);
        check(moved <= 0.0f, "locking again fades back in without a jump");
        run(0.9f, kBpm, 90);
        for (const Wave& w : kWaves) {
            check(apart(w, s.value(w.source), expected(w, last)) < 2e-3f, nameOf(w.source) + " comes back in phase with the grid");
        }
    }
}

// Rhythm can re-snap its phase while locked: the waves follow the new grid without jumping to it.
void wavesGlideOverASnap() {
    ReactSignals s;
    double beats = 0.0;
    double last = -1.0;
    for (int n = 0; n < 180; ++n) {
        s.step(grid(beats, last, 0.9f), kDt);
        last = beats;
        beats += kBpm / 60.0 * kDt;
    }
    beats += 0.45;  // the grid jumps almost half a beat
    float moved = 0.0f;
    for (int n = 0; n < 60; ++n) {
        const float was = s.value(ReactSource::BeatSin1);
        s.step(grid(beats, last, 0.9f), kDt);
        moved = std::max(moved, std::fabs(s.value(ReactSource::BeatSin1) - was));
        last = beats;
        beats += kBpm / 60.0 * kDt;
    }
    check(moved < 0.35f, "a snapped grid is glided over, not jumped (straight there would move it 0.7): " + std::to_string(moved));
    check(std::fabs(s.value(ReactSource::BeatSin1) - cosWave(last)) < 2e-3f, "a second on, the wave is on the new grid");
}

// Spikes: the band's fast envelope over its own running mean, less one. A steady band reads 0, a rise reads high, a
// ghost of a rise reads small: no trigger floor and no halving.
void spikesReadOnlyRises() {
    ReactSignals s;
    GeodeSoundFrame f{};
    f.bass = f.mid = f.treble = f.bassAtt = f.midAtt = f.trebleAtt = 1.0f;
    for (int n = 0; n < 120; ++n) s.step(f, kDt);
    check(s.value(ReactSource::BassSpike) < 0.02f && s.value(ReactSource::MidSpike) < 0.02f && s.value(ReactSource::TrebleSpike) < 0.02f,
          "a steady band reads no spike");
    check(std::fabs(s.value(ReactSource::BassAtt) - 0.5f) < 1e-6f, "where the relative source it comes from reads 0.5");
    f.bass = f.bassAtt = 2.5f;
    s.step(f, kDt);
    check(s.value(ReactSource::BassSpike) > 0.5f, "a step up in the bass spikes it");
    check(s.value(ReactSource::MidSpike) < 0.02f && s.value(ReactSource::TrebleSpike) < 0.02f, "and no other band");
    f.bass = f.bassAtt = 1.2f;
    f.mid = f.midAtt = 1.6f;
    f.treble = f.trebleAtt = 0.4f;
    s.step(f, kDt);
    check(std::fabs(s.value(ReactSource::BassSpike) - 0.2f) < 1e-5f, "a ghost of a rise reads small, not lifted to a floor");
    check(std::fabs(s.value(ReactSource::MidSpike) - 0.6f) < 1e-5f, "a firmer rise reads more");
    check(s.value(ReactSource::TrebleSpike) == 0.0f, "a fall reads no spike");
    f.trebleAtt = 9.0f;
    s.step(f, kDt);
    check(s.value(ReactSource::TrebleSpike) == 1.0f, "a slam reads full");
}

void newSourcesAreLabelledAndGrouped() {
    for (const Wave& w : kWaves) {
        const ReactSourceInfo& info = reactSourceInfo(w.source);
        check(std::string(info.group) == "BEAT_GRID" && !info.event, std::string(info.name) + " is a level in the Beat grid section");
        check(reactSourceField(w.source) < 0, "a wave is worked out from the frame, not read off one field");
    }
    for (const ReactSource spike : {ReactSource::BassSpike, ReactSource::MidSpike, ReactSource::TrebleSpike}) {
        check(std::string(reactSourceInfo(spike).group) == "LEVELS" && !reactSourceInfo(spike).event, nameOf(spike) + " is a level in Levels");
    }
    check(nameOf(ReactSource::BeatSin4) == "BEAT_SIN_4" && nameOf(ReactSource::BassSpike) == "BASS_SPIKE", "the new sources' saved names");
    check(kReactSourceCount == kMainSources + 13, "thirteen sources appended");
    check(hand::momentOf(ReactSource::BassSpike) == static_cast<int>(Moment::Bass), "the bass spike is the Bass moment's");
}

}  // namespace

int main(int argc, char** argv) {
    if (argc == 3 && std::string(argv[1]) == "--write") return write(argv[2]);
    if (argc != 2) {
        std::printf("usage: beat_sources_test FIXTURE | --write FIXTURE\n");
        return 2;
    }
    earlierSourcesAsMainShippedThem(argv[1]);
    wavesRideTheGrid();
    wavesRestWhileUnlocked();
    wavesGlideOverASnap();
    spikesReadOnlyRises();
    newSourcesAreLabelledAndGrouped();
    if (failures != 0) {
        std::printf("%d FAILED\n", failures);
        return 1;
    }
    std::printf("beat_sources_test OK\n");
    return 0;
}
