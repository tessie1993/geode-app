// Host test: the beat-grid waves and band spikes among the reaction sources, and every source that main also has held
// to what it shipped. core/tests/react_sources_main.txt is each such source's catalogue row and its values over a
// fixed run of wild frames, by name, written by this test's --write on the code before the frequency ranges came in.
// Built with the runner's own compiler in CI (core/tests/host-tests.txt: beat_sources_test).
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include "sound/Emotion.hpp"
#include "sound/OutputPolicy.hpp"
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

constexpr int kWildFrames = 400;
constexpr int kSnapshotEvery = 40;

struct Lcg {
    std::uint32_t s;
    float next() {
        s = s * 1664525u + 1013904223u;
        return static_cast<float>(s >> 8) / 16777216.0f;
    }
};

std::string nameOf(int i) { return reactSourceInfo(static_cast<ReactSource>(i)).name; }

std::string row(int i) {
    const ReactSourceInfo& s = reactSourceInfo(static_cast<ReactSource>(i));
    return "row|" + nameOf(i) + "|" + s.label + "|" + s.group + "|" + (s.event ? "1" : "0") + "|" + std::to_string(static_cast<int>(s.circle));
}

// Every source's value at each snapshot of a seeded run of frames, some with a feeling, at mixed frame rates. Each
// field of the frame has its own run of numbers, drawn from its name, so a field that comes or goes changes no other.
std::vector<std::string> wildValues() {
    std::vector<std::string> out;
    ReactSignals s;
    Lcg g{12345u};
    const float dts[] = {1.0f / 60.0f, 1.0f / 30.0f, 1.0f / 144.0f};
    std::vector<Lcg> own;
    for (const geode::sound::policy::Row& r : geode::sound::policy::kOutputs) {
        std::uint32_t h = 2166136261u;
        for (const char* c = r.name; *c != 0; ++c) h = (h ^ static_cast<unsigned char>(*c)) * 16777619u;
        own.push_back({h});
    }
    for (int n = 0; n < kWildFrames; ++n) {
        GeodeSoundFrame f{};
        for (std::size_t k = 0; k < own.size(); ++k) {
            const geode::sound::policy::Row& r = geode::sound::policy::kOutputs[k];
            float* x = reinterpret_cast<float*>(reinterpret_cast<char*>(&f) + r.offset);
            for (int i = 0; i < r.count && i < GEODE_SOUND_EQ_BANDS; ++i) x[i] = own[k].next() < 0.3f ? 0.0f : 4.0f * own[k].next() - 0.5f;
        }
        geode::sound::Emotion::State feel;
        feel.valence = 2.0f * g.next() - 1.0f;
        feel.energy = g.next();
        feel.tension = g.next();
        feel.sharpness = 2.0f * g.next() - 1.0f;
        for (float& v : feel.gems) v = g.next();
        feel.degreeAccent = g.next() < 0.2f ? g.next() : 0.0f;
        s.step(f, dts[n % 3], n % 2 == 0 ? &feel : nullptr);
        if ((n + 1) % kSnapshotEvery != 0) continue;
        for (int i = 0; i < kReactSourceCount; ++i) {
            char line[96];
            std::snprintf(line, sizeof line, "value|%d|%s|%.9g", n, nameOf(i).c_str(), static_cast<double>(s.value(static_cast<ReactSource>(i))));
            out.emplace_back(line);
        }
    }
    return out;
}

int write(const char* path) {
    std::ofstream out(path, std::ios::binary);
    for (int i = 0; i < kReactSourceCount; ++i) out << row(i) << "\n";
    for (const std::string& v : wildValues()) out << v << "\n";
    return out.good() ? 0 : 1;
}

// A line up to its last '|', and the number after it.
std::pair<std::string, double> split(const std::string& line) {
    const std::size_t at = line.rfind('|');
    return {line.substr(0, at), std::strtod(line.c_str() + at + 1, nullptr)};
}

void earlierSourcesAsMainShippedThem(const char* path) {
    std::ifstream in(path, std::ios::binary);
    check(in.good(), std::string("the fixture reads: ") + path);
    std::set<std::string> rows;
    for (int i = 0; i < kReactSourceCount; ++i) rows.insert(row(i));
    std::map<std::string, double> now;
    for (const std::string& v : wildValues()) now.insert(split(v));
    int held = 0;
    for (std::string line; std::getline(in, line);) {
        ++held;
        if (line.rfind("row|", 0) == 0) {
            check(rows.count(line) == 1, "a source is as main had it: " + line);
            continue;
        }
        const auto [key, value] = split(line);
        const auto here = now.find(key);
        check(here != now.end() && std::fabs(here->second - value) <= 1e-5, "a source reads as main did: " + line);
    }
    check(held > 1000, "the fixture holds main's sources");
}

double frac(double x) { return x - std::floor(x); }

constexpr float kBpm = 128.0f;
constexpr float kDt = 1.0f / 60.0f;
constexpr double kPi = 3.14159265358979323846;
// How long the waves take to fade out or in when the beat is lost or found, and to dip over a jump of the grid.
constexpr float kFadeSeconds = 1.0f;
constexpr float kDipSeconds = 0.15f;

// Rhythm's frame `beats` into the music, on a bar of `meter` beats and a phrase of eight bars: the phases and counts.
GeodeSoundFrame grid(double beats, float conf, float bpm, int meter) {
    GeodeSoundFrame f{};
    f.drive = 1.0f;
    f.bpm = bpm;
    f.beatConf = conf;
    const double phrase = 8.0 * meter;
    const double b = frac(beats / phrase) * phrase;
    f.beatPhase = static_cast<float>(frac(b));
    f.barPhase = static_cast<float>(frac(b / meter));
    f.phrasePhase = static_cast<float>(b / phrase);
    f.beatCount = static_cast<float>(std::fmod(std::floor(beats), 4096.0));
    f.barCount = static_cast<float>(std::fmod(std::floor(beats / meter), 4096.0));
    return f;
}

float cosWave(double phase) { return static_cast<float>(0.5 + 0.5 * std::cos(2.0 * kPi * phase)); }
float triWave(double phase) { return static_cast<float>(std::fabs(1.0 - 2.0 * frac(phase))); }

enum class Span { Beats, Bar, Phrase };
struct Wave {
    ReactSource source;
    Span span;
    double beats;  // the period, for Span::Beats
    bool sine;
};
constexpr Wave kWaves[] = {
    {ReactSource::BeatSin1, Span::Beats, 1, true}, {ReactSource::BeatSin2, Span::Beats, 2, true},
    {ReactSource::BeatSin4, Span::Beats, 4, true}, {ReactSource::BeatSin8, Span::Beats, 8, true},
    {ReactSource::BeatTri1, Span::Beats, 1, false}, {ReactSource::BeatTri2, Span::Beats, 2, false},
    {ReactSource::BeatTri4, Span::Beats, 4, false}, {ReactSource::BeatTri8, Span::Beats, 8, false},
    {ReactSource::BarSin, Span::Bar, 0, true}, {ReactSource::PhraseRamp, Span::Phrase, 0, false},
};

double periodOf(const Wave& w, int meter) { return w.span == Span::Beats ? w.beats : w.span == Span::Bar ? meter : 8.0 * meter; }

float expected(const Wave& w, double beats, int meter) {
    const double phase = frac(beats / periodOf(w, meter));
    if (w.span == Span::Phrase) return static_cast<float>(phase);
    return w.sine ? cosWave(phase) : triWave(phase);
}

std::string nameOf(ReactSource s) { return reactSourceInfo(s).name; }

// The most a wave may move in one frame: its steepest slope over the frame's beats (a quarter over for the pull onto
// the grid), plus the most a smoothstep fade over `fadeSeconds` adds.
float stepBound(const Wave& w, float bpm, int meter, float fadeSeconds) {
    const double slope = (w.span == Span::Phrase ? 1.0 : w.sine ? kPi : 2.0) / periodOf(w, meter);
    return static_cast<float>(1.25 * slope * bpm / 60.0 * kDt + 0.5 * 1.5 * kDt / fadeSeconds + 1e-3);
}

// How far apart two readings of a wave are; the phrase ramp's are on its circle.
float apart(const Wave& w, float a, float b) {
    const float d = std::fabs(a - b);
    return w.span == Span::Phrase ? std::min(d, 1.0f - d) : d;
}

// The music, and the grid Rhythm reads off it: `shift` beats from where the music is (a re-slotted downbeat, a new
// phrase start, the free-running hit clock before the lock).
struct Player {
    ReactSignals s;
    double beats = 0.0;
    double shift = 0.0;
    float bpm = kBpm;
    float conf = 0.9f;
    int meter = 4;
    float dt = kDt;
    float fadeSeconds = kFadeSeconds;
    // The most any wave moved in a frame past its stepBound, and the BeatSin1 reading of every frame.
    float excess = -1.0f;
    std::vector<float> sin1;

    double onGrid() const { return beats + shift; }
    void run(int frames) {
        for (int n = 0; n < frames; ++n) {
            std::array<float, std::size(kWaves)> was{};
            for (size_t k = 0; k < std::size(kWaves); ++k) was[k] = s.value(kWaves[k].source);
            beats += bpm / 60.0 * (std::isfinite(dt) ? dt : 0.0f);
            s.step(grid(onGrid(), conf, bpm, meter), dt);
            for (size_t k = 0; k < std::size(kWaves); ++k) {
                const float v = s.value(kWaves[k].source);
                check(std::isfinite(v) && v >= 0.0f && v <= 1.0f, nameOf(kWaves[k].source) + " stays in 0..1");
                if (!sin1.empty()) excess = std::max(excess, apart(kWaves[k], v, was[k]) - stepBound(kWaves[k], bpm, meter, fadeSeconds));
            }
            sin1.push_back(s.value(ReactSource::BeatSin1));
        }
    }
    // BeatSin1's peaks over the last `frames` frames.
    int peaks(int frames) const {
        int count = 0;
        for (size_t i = sin1.size() - static_cast<size_t>(frames) + 1; i + 1 < sin1.size(); ++i) {
            if (sin1[i] > sin1[i - 1] && sin1[i] >= sin1[i + 1]) ++count;
        }
        return count;
    }
    bool onTheGrid(const std::string& what) const {
        bool ok = true;
        for (const Wave& w : kWaves) {
            const float v = s.value(w.source);
            const bool here = apart(w, v, expected(w, onGrid(), meter)) < 2e-3f;
            check(here, nameOf(w.source) + " " + what + ": " + std::to_string(v) + " vs " + std::to_string(expected(w, onGrid(), meter)));
            ok = ok && here;
        }
        return ok;
    }
};

// Locked: each wave is its shape on the music's own grid (BeatSin4 one cycle a bar), continuous frame to frame,
// across the phrase's end.
void wavesRideTheGrid() {
    Player p;
    p.run(180);  // a second to trust the lock, a second to fade in
    p.excess = -1.0f;
    int peaks = 0;
    float before = -1.0f;
    bool rising = false;
    const double start = p.beats;
    while (p.beats < start + 40.0) {
        p.run(1);
        p.onTheGrid("reads its shape on the grid at beat " + std::to_string(p.beats));
        const float bar = p.s.value(ReactSource::BeatSin4);
        if (before >= 0.0f && bar < before && rising) ++peaks;
        rising = before >= 0.0f && bar > before;
        before = bar;
    }
    check(p.excess <= 0.0f, "locked, no wave jumps: " + std::to_string(p.excess));
    check(peaks == 10, "BeatSin4 peaks once a bar: " + std::to_string(peaks) + " peaks in ten bars");
}

// Unlocked (the certainty gone, or no tempo): every wave glides to 0.5 over about a second, no jump, and comes
// back on the grid where the music is when it locks again.
void wavesRestWhileUnlocked() {
    for (const bool noTempo : {false, true}) {
        Player p;
        float away = 0.0f;
        const auto run = [&](int frames) {
            away = 0.0f;
            p.excess = -1.0f;
            for (int n = 0; n < frames; ++n) {
                p.run(1);
                for (const Wave& w : kWaves) away = std::max(away, std::fabs(p.s.value(w.source) - 0.5f));
            }
        };
        run(180);
        check(away > 0.45f, "locked, the waves swing");
        if (noTempo) p.bpm = 0.0f;
        else p.conf = 0.05f;
        run(12);
        check(away > 0.3f, "a fifth of a second unlocked, the fade has only begun");
        check(p.excess <= 0.0f, "the fade begins without a jump");
        run(24);
        check(away > 0.02f && away < 0.45f, "half a second unlocked, the waves are on their way to 0.5");
        run(36);
        check(p.excess <= 0.0f, "the fade ends without a jump");
        run(60);
        check(away < 1e-6f, noTempo ? "with no tempo every wave rests at exactly 0.5" : "unlocked, every wave rests at exactly 0.5");
        p.bpm = kBpm;
        p.conf = 0.9f;
        run(54);
        check(away < 1e-6f, "the beat is trusted again only after a second, as Rhythm locks");
        run(126);
        check(p.excess <= 0.0f, "locking again fades back in without a jump");
        p.onTheGrid("comes back in phase with the grid");
    }
}

// Rhythm moves its grid while locked, by part of a beat (a phase re-snap) or by whole beats (a new phrase start, a
// re-slotted downbeat): the waves dip to 0.5, move there, and come back, never racing through the beats between.
void gridShiftsNeverStrobe() {
    for (const double shift : {0.45, 1.0, 2.0, 4.0, 13.0, 16.0}) {
        Player p;
        p.run(240);
        p.excess = -1.0f;
        p.fadeSeconds = kDipSeconds;
        p.shift = shift;
        p.run(30);
        const std::string at = " after a shift of " + std::to_string(shift) + " beats";
        check(p.excess <= 0.0f, "no wave jumps" + at + ": " + std::to_string(p.excess));
        check(p.peaks(30) <= 2, "BeatSin1 peaks no faster than the beat (1.07 beats in the half second)" + at + ": " + std::to_string(p.peaks(30)));
        p.run(30);
        p.onTheGrid("is on the new grid half a second on" + at);
    }
}

// Song start: the certainty passes the lock line at once, but Rhythm runs on its hit clock (beat = one hit) for its
// lock delay and only then gives the grid, somewhere else. The waves wait out the same second and never strobe.
void songStartWaitsForTheLock() {
    Player p;
    p.conf = 0.5f;
    p.fadeSeconds = kDipSeconds;
    const auto hitClock = [&p] { p.shift = -0.1 * p.beats + 5.3; };
    for (int n = 0; n < 60; ++n) {
        hitClock();
        p.run(1);
        if (n < 59) check(p.s.value(ReactSource::BeatSin1) == 0.5f, "for Rhythm's lock delay the waves rest at 0.5");
    }
    p.shift = 13.6;
    p.run(30);
    check(p.excess <= 0.0f, "no wave jumps as Rhythm locks: " + std::to_string(p.excess));
    check(p.peaks(30) <= 2, "BeatSin1 peaks no faster than the beat (1.07 beats in the half second) as Rhythm locks: " + std::to_string(p.peaks(30)));
    p.run(90);
    p.onTheGrid("is on the grid once it has faded in");
}

// 3/4: the metre is read off the bar, the waves move to the three-beat grid without a jump, and every one is
// continuous across the 24-beat phrase's wrap.
void threeFourHasItsOwnGrid() {
    Player p;
    p.run(240);
    p.excess = -1.0f;
    p.fadeSeconds = kDipSeconds;
    p.meter = 3;
    p.run(60);
    check(p.excess <= 0.0f, "switching to 3/4 moves no wave in a jump: " + std::to_string(p.excess));
    p.fadeSeconds = kFadeSeconds;
    p.excess = -1.0f;
    const double start = p.beats;
    while (p.beats < start + 30.0) {
        p.run(1);
        p.onTheGrid("reads its shape on the 3/4 grid at beat " + std::to_string(p.onGrid()));
    }
    check(p.excess <= 0.0f, "in 3/4 no wave jumps, across the phrase's wrap: " + std::to_string(p.excess));
}

// A tempo change (Rhythm's beat slows from 128 to 100 BPM) only changes how fast the waves run.
void tempoChangeKeepsThePhase() {
    Player p;
    p.run(240);
    p.excess = -1.0f;
    p.bpm = 100.0f;
    for (int n = 0; n < 120; ++n) {
        p.run(1);
        p.onTheGrid("stays on the grid through a tempo change");
    }
    check(p.excess <= 0.0f, "a tempo change moves no wave in a jump");
}

// A frame with no time (dt 0, or NaN, read as 0) moves nothing; the next real frame carries on in phase.
void stillFramesMoveNothing() {
    for (const float still : {0.0f, NAN}) {
        Player p;
        p.run(240);
        std::array<float, std::size(kWaves)> was{};
        for (size_t k = 0; k < std::size(kWaves); ++k) was[k] = p.s.value(kWaves[k].source);
        p.dt = still;
        p.run(3);
        for (size_t k = 0; k < std::size(kWaves); ++k) {
            check(p.s.value(kWaves[k].source) == was[k], nameOf(kWaves[k].source) + " holds still on a frame with no time");
        }
        p.dt = kDt;
        p.excess = -1.0f;
        p.run(30);
        check(p.excess <= 0.0f, "after a still frame no wave jumps");
        p.onTheGrid("is in phase after still frames");
    }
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
        check(info.circle == (w.span == Span::Phrase ? Circle::Phase : Circle::None),
              std::string(info.name) + (w.span == Span::Phrase ? " is a phase: a route follows it round the phrase's wrap" : " is a level"));
    }
    for (const ReactSource spike : {ReactSource::BassSpike, ReactSource::MidSpike, ReactSource::TrebleSpike}) {
        check(std::string(reactSourceInfo(spike).group) == "LEVELS" && !reactSourceInfo(spike).event, nameOf(spike) + " is a level in Levels");
    }
    check(nameOf(ReactSource::BeatSin4) == "BEAT_SIN_4" && nameOf(ReactSource::BassSpike) == "BASS_SPIKE", "the new sources' saved names");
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
    gridShiftsNeverStrobe();
    songStartWaitsForTheLock();
    threeFourHasItsOwnGrid();
    tempoChangeKeepsThePhase();
    stillFramesMoveNothing();
    spikesReadOnlyRises();
    newSourcesAreLabelledAndGrouped();
    if (failures != 0) {
        std::printf("%d FAILED\n", failures);
        return 1;
    }
    std::printf("beat_sources_test OK\n");
    return 0;
}
