// Host test for the frame's drums (core/sound/ops/DrumHits), heard through the whole engine: a kick with a click and
// one without are both kicks, most notes of a bass line are not, a harder hit reads higher, the user's threshold
// still counts, and every second hit starts over after a silence. The hits come at uneven times, so nothing here can
// lean on a tempo.
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/drum_hits_test.cpp core/sound/*.cpp -o drum_hits_test
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <numbers>
#include <vector>

#include "sound/SoundEngine.hpp"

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
constexpr double kSeconds = 12.0;

struct Hit {
    double at;
    float strength;
};
using Samples = std::vector<float>;

Samples silence(int rate, double seconds = kSeconds) { return Samples(static_cast<size_t>(seconds * rate)); }

// Uneven gaps, 0.37 to 0.71 s.
std::vector<double> times() {
    std::vector<double> t;
    double at = 1.0;
    for (int i = 0; at < kSeconds - 0.5; i++) {
        t.push_back(at);
        at += 0.37 + 0.34 * std::fmod(0.618 * i, 1.0);
    }
    return t;
}

// A sine that falls from `from` to 50 Hz. The click is 6 ms of noise.
void kick(Samples& x, int rate, double at, double from, double level, double click) {
    double phase = 0.0;
    uint32_t seed = 1;
    const auto first = static_cast<size_t>(at * rate);
    for (size_t i = 0; first + i < x.size(); i++) {
        const double s = static_cast<double>(i) / rate;
        if (s > 0.4) break;
        phase += kTau * (50.0 + (from - 50.0) * std::exp(-s / 0.02)) / rate;
        seed = seed * 1664525u + 1013904223u;
        const double noise = static_cast<double>(seed >> 8) / 8388608.0 - 1.0;
        const double body = std::sin(phase) * std::exp(-s / 0.13) * std::min(1.0, s / 0.002);
        x[first + i] += static_cast<float>(level * (body + click * noise * std::exp(-s / 0.006)));
    }
}

// A synth bass: six harmonics, 20 ms to rise.
void bass(Samples& x, int rate, double level) {
    static constexpr double kNotes[] = {82.4, 82.4, 98.0, 110.0, 73.4, 82.4, 123.5, 65.4};
    const auto length = static_cast<size_t>(0.43 * rate);
    for (size_t i = 0; i < x.size(); i++) {
        const double s = static_cast<double>(i % length) / rate;
        const double f = kNotes[i / length % 8];
        double v = 0.0;
        for (int h = 1; h <= 6; h++) v += std::sin(kTau * f * h * s) / std::pow(h, 1.3);
        x[i] += static_cast<float>(level * v * std::exp(-3.0 * s) * (1.0 - std::exp(-50.0 * s)));
    }
}

// `boundary`: when the player names a new song, seconds; `stall`: when nothing is written for 1.25 s.
std::vector<Hit> hits(const Samples& x, int rate, float GeodeSoundFrame::* field, float threshold = 0.6f, double boundary = -1.0,
                      double stall = -1.0) {
    SoundEngine engine(rate);
    GeodeSoundTuning tuning = engine.tuning();
    tuning.drum[0] = threshold;
    engine.setTuning(tuning);
    std::vector<Hit> out;
    int64_t seen = 0;
    const auto passes = [&](size_t i, size_t block, double at) {
        return at >= 0.0 && static_cast<double>(i) / rate < at && static_cast<double>(i + block) / rate >= at;
    };
    const size_t block = static_cast<size_t>(engine.hopSamples());
    for (size_t i = 0; i + block <= x.size(); i += block) {
        if (passes(i, block, boundary)) engine.trackBoundary();
        if (passes(i, block, stall)) {
            GeodeSoundFrame frame;
            for (int k = 0; k < 75; k++) engine.step(1.0f / 60.0f, frame);
            seen = engine.hopsRun();
        }
        engine.write(x.data() + i, static_cast<int>(block), 1);
        if (engine.hopsRun() == seen) continue;
        seen = engine.hopsRun();
        const SoundEngine::Hop* hop = engine.keptHop(0);
        if (hop->frame.*field > 0.0f) out.push_back({static_cast<double>(hop->sample) / rate, hop->frame.*field});
    }
    return out;
}

int heard(const std::vector<Hit>& got, const std::vector<double>& want) {
    int count = 0;
    for (const double t : want) {
        count += std::any_of(got.begin(), got.end(), [&](const Hit& h) { return h.at >= t && h.at < t + 0.07; });
    }
    return count;
}

void testKicks(int rate) {
    const std::vector<double> at = times();
    const int all = static_cast<int>(at.size());
    for (const double click : {0.0, 0.3}) {
        Samples x = silence(rate);
        for (const double t : at) kick(x, rate, t, 220.0, 0.4, click);
        kick(x, rate, 0.5, 220.0, 0.4, click);  // opens the loudness gate, which a kick out of nothing is behind
        const std::vector<Hit> got = hits(x, rate, &GeodeSoundFrame::kick);
        CHECK(heard(got, at) == all, "%d Hz, click %.1f: %d of %d kicks", rate, click, heard(got, at), all);
        CHECK(static_cast<int>(got.size()) <= all + 2, "%d Hz, click %.1f: %zu hits for %d kicks", rate, click, got.size(), all);
    }
    // Over the bass, at about its level.
    Samples x = silence(rate);
    for (const double t : at) kick(x, rate, t, 220.0, 0.4, 0.3);
    bass(x, rate, 0.15);
    const std::vector<Hit> got = hits(x, rate, &GeodeSoundFrame::kick);
    CHECK(heard(got, at) >= all - 1, "%d Hz over a bass: %d of %d kicks", rate, heard(got, at), all);
}

// Without the second look (a click or a punch) 16 of these 27 notes are kicks; with it 11 (at 44.1 kHz 14). A bass plucked
// hard (5 ms to rise) is still taken for a kick on most notes, as it was in the filter bank alone.
void testBassIsNoKick() {
    constexpr int rate = 48000;
    Samples x = silence(rate);
    bass(x, rate, 0.2);
    const int notes = static_cast<int>(kSeconds / 0.43);
    const int got = static_cast<int>(hits(x, rate, &GeodeSoundFrame::kick).size());
    std::printf("  %d Hz: %d kicks heard in %d bass notes\n", rate, got, notes);
    CHECK(got <= notes / 2, "%d Hz: %d kicks in %d bass notes", rate, got, notes);
}

void testStrength() {
    const std::vector<double> at = times();
    Samples x = silence(48000);
    for (size_t i = 0; i < at.size(); i++) kick(x, 48000, at[i], 220.0, i % 2 == 0 ? 0.5 : 0.15, 0.3);
    double loud = 0.0;
    double soft = 0.0;
    for (const Hit& h : hits(x, 48000, &GeodeSoundFrame::kick)) {
        for (size_t i = 0; i < at.size(); i++) {
            if (h.at >= at[i] && h.at < at[i] + 0.07) (i % 2 == 0 ? loud : soft) += h.strength;
        }
        CHECK(h.strength > 0.0f && h.strength <= 1.0f, "strength %f", static_cast<double>(h.strength));
    }
    CHECK(loud > 1.1 * soft, "loud kicks add up to %.2f, soft ones to %.2f", loud, soft);
}

void testUserThreshold() {
    const std::vector<double> at = times();
    Samples x = silence(48000);
    for (const double t : at) kick(x, 48000, t, 220.0, 0.15, 0.0);
    bass(x, 48000, 0.15);
    const size_t usual = hits(x, 48000, &GeodeSoundFrame::kick).size();
    const size_t strict = hits(x, 48000, &GeodeSoundFrame::kick, 3.0f).size();
    CHECK(strict < usual, "the strictest threshold hears %zu, the usual one %zu", strict, usual);
    // Its strict end still hears a plain kick.
    Samples plain = silence(48000);
    for (const double t : at) kick(plain, 48000, t, 220.0, 0.4, 0.3);
    const int got = heard(hits(plain, 48000, &GeodeSoundFrame::kick, 3.0f), at);
    CHECK(got >= static_cast<int>(at.size()) * 3 / 4, "the strictest threshold hears %d of %zu plain kicks", got, at.size());
}

// kick2 is every second kick, and the first after a silence is the first again.
void testCountStartsOver() {
    Samples x = silence(48000);
    for (const double t : {1.0, 1.6, 2.2, 6.0, 6.6}) kick(x, 48000, t, 220.0, 0.4, 0.3);
    const std::vector<Hit> second = hits(x, 48000, &GeodeSoundFrame::kick2);
    CHECK(second.size() == 2 && std::fabs(second[0].at - 1.6) < 0.07 && std::fabs(second[1].at - 6.6) < 0.07,
          "%zu second kicks, the first at %.2f", second.size(), second.empty() ? 0.0 : second[0].at);
}

// A song 28 dB quieter than the last, from a boundary the player names: its first kicks are heard.
void testQuietSongAfterLoud() {
    Samples x = silence(48000);
    const std::vector<double> loud = {0.6, 1.1, 1.7, 2.2, 2.8, 3.3, 3.9, 4.4, 5.0, 5.5};
    const std::vector<double> quiet = {6.6, 7.2, 7.7, 8.4};
    for (const double t : loud) kick(x, 48000, t, 220.0, 0.8, 0.3);
    for (const double t : quiet) kick(x, 48000, t, 220.0, 0.032, 0.3);
    const int got = heard(hits(x, 48000, &GeodeSoundFrame::kick, 0.6f, 6.1), quiet);
    CHECK(got >= 3, "%d of 4 kicks of the quiet song", got);
}

// A held chord that stops arriving and comes back: no drum made either edge. At 8 kHz the window is six times as long.
void testStallIsNoDrum(int rate) {
    Samples x = silence(rate, 6.0);
    for (size_t i = 0; i < x.size(); i++) {
        for (const double f : {110.0, 220.0, 277.2, 329.6, 440.0, 1000.0, 3000.0}) {
            x[i] += static_cast<float>(0.08 * std::min(1.0, i / (0.5 * rate)) * std::sin(kTau * f * static_cast<double>(i) / rate));
        }
    }
    for (const auto field : {&GeodeSoundFrame::kick, &GeodeSoundFrame::snare, &GeodeSoundFrame::hat}) {
        const std::vector<Hit> got = hits(x, rate, field, 0.6f, -1.0, 4.0);
        const auto late = std::count_if(got.begin(), got.end(), [](const Hit& h) { return h.at > 3.5; });
        CHECK(late == 0, "%d Hz: %d hits after the stall", rate, static_cast<int>(late));
    }
}

}  // namespace

int main() {
    for (const int rate : {44100, 48000, 96000}) testKicks(rate);
    testBassIsNoKick();
    testStrength();
    testUserThreshold();
    testCountStartsOver();
    testQuietSongAfterLoud();
    for (const int rate : {8000, 11025, 22050, 44100, 48000}) testStallIsNoDrum(rate);
    std::printf(failures == 0 ? "drum_hits_test: all passed\n" : "drum_hits_test: %d failed\n", failures);
    return failures == 0 ? 0 : 1;
}
