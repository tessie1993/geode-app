// Host test for the operators round the newer analyses (core/sound/ops: DrumOnsetsOp, ContrastOp, PartialsOp,
// BassChordOp), built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/ops_new_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp -o ops_new_test
//
// Each refuses inputs of the wrong number or width, says exactly what the plain class says of the same sound, never
// reads the long spectrum while silent, and starts over on reset(), and on a new song as far as its header says. What
// the plain classes make of music is their own tests' to hold.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <limits>
#include <memory>
#include <numbers>
#include <span>
#include <string_view>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/ops/BassChordOp.hpp"
#include "sound/ops/ContrastOp.hpp"
#include "sound/ops/DrumOnsetsOp.hpp"
#include "sound/ops/PartialsOp.hpp"

using namespace geode::sound::ops;
using geode::sound::Fft;
using geode::sound::net::OperatorType;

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
constexpr Format kFormat{48000.0f, 512};
constexpr int kShort = 2048;
constexpr int kLong = 4096;

using Set = std::vector<float>;
using Trace = std::vector<Set>;  // a hop's outputs side by side, hop after hop

// The words of "a|b|c". (The registry's own count would link every operator there is.)
int wordsIn(std::string_view words) { return 1 + static_cast<int>(std::count(words.begin(), words.end(), '|')); }

// An operator with its wires on.
struct Rig {
    std::unique_ptr<Operator> op;
    Set spectrum;
    Set flow = Set(flow::kWidth, 0.0f);
    std::vector<Set> out;

    Rig(const OperatorType& type, int width) : op(type.make()), spectrum(static_cast<size_t>(width), 0.0f) {
        std::vector<int> widths(static_cast<size_t>(wordsIn(type.outputs)), 0);
        CHECK(op->configure(kFormat, {}, std::array{width, static_cast<int>(flow::kWidth)}, widths), "%s: the widths it asks for", type.name);
        for (const int w : widths) out.emplace_back(static_cast<size_t>(std::max(w, 0)), -99.0f);
    }
    Set step() {
        const std::array<std::span<const float>, 2> ins = {spectrum, flow};
        const std::vector<std::span<float>> outs(out.begin(), out.end());
        // Every channel must be written on every hop.
        for (Set& set : out) std::fill(set.begin(), set.end(), std::nanf(""));
        op->step({0, static_cast<float>(kFormat.hop) / kFormat.rate}, ins, outs);
        Set all;
        for (const Set& set : out) all.insert(all.end(), set.begin(), set.end());
        return all;
    }
};

double noise(int64_t i) {
    uint32_t h = static_cast<uint32_t>(i) * 2654435761u;
    h = (h ^ (h >> 15)) * 2246822519u;
    h ^= h >> 13;
    return static_cast<double>(h) / 2147483648.0 - 1.0;
}

// Two chords over their bass notes, and drums of noise and a low thump; silent from 1.2 to 1.5 s.
double music(int64_t i) {
    const double t = static_cast<double>(i) / 48000.0;
    if (t > 1.2 && t < 1.5) return 0.0;
    double v = 0.0;
    const std::array<double, 4> hz = t < 0.7 ? std::array{65.41, 261.63, 329.63, 392.0} : std::array{87.31, 261.63, 349.23, 440.0};
    for (const double f : hz) {
        for (int h = 1; h <= 6; h++) v += 0.06 / h * std::sin(kTau * f * h * t);
    }
    const double s = std::fmod(t, 0.37);
    return v + 0.4 * std::exp(-s / 0.08) * std::sin(kTau * 60.0 * s) + 0.2 * std::exp(-s / 0.03) * noise(i);
}

// The magnitudes of a signal as the FFT leaves them, and whether the hop was silent.
struct Hops {
    std::vector<Set> raw;
    std::vector<bool> silent;
};

Hops spectra(int size, double seconds) {
    const auto n = static_cast<size_t>(size);
    const auto hop = static_cast<size_t>(kFormat.hop);
    Fft fft(size);
    Set ring(n, 0.0f), windowed(n), mag(n / 2 + 1);
    Hops hops;
    int64_t at = 0;
    while (static_cast<double>(at) < seconds * 48000.0) {
        std::move(ring.begin() + static_cast<std::ptrdiff_t>(hop), ring.end(), ring.begin());
        float peak = 0.0f;
        for (size_t i = 0; i < hop; i++) {
            ring[n - hop + i] = static_cast<float>(music(at++));
            peak = std::max(peak, std::fabs(ring[n - hop + i]));
        }
        for (size_t i = 0; i < n; i++) windowed[i] = ring[i] * static_cast<float>(0.5 - 0.5 * std::cos(kTau * static_cast<double>(i) / size));
        fft.magnitudes(windowed.data(), mag.data());
        hops.raw.push_back(mag);
        hops.silent.push_back(peak < 1e-5f);
    }
    return hops;
}

Set scaled(const Set& raw, int size) {
    Set mag = raw;
    for (float& m : mag) m *= 4.0f / static_cast<float>(size);
    return mag;
}

const Hops& shortHops() {
    static const Hops hops = [] {
        Hops made = spectra(kShort, 2.0);
        for (Set& s : made.raw) s = scaled(s, kShort);  // the front end hands the short one on in scale
        return made;
    }();
    return hops;
}
const Hops& longHops() {
    static const Hops hops = spectra(kLong, 2.0);
    return hops;
}

template <size_t N>
void add(Set& all, const std::array<float, N>& values) {
    all.insert(all.end(), values.begin(), values.end());
}
template <size_t N>
void add(Set& all, const std::array<bool, N>& values) {
    for (const bool v : values) all.push_back(v ? 1.0f : 0.0f);
}

// The plain classes' answers, in the order of the operators' outputs.
Set listed(const DrumOnsets::Out& o) {
    Set all;
    add(all, o.hit), add(all, o.flux), add(all, o.secondsSince);
    return all;
}
Set listed(const Contrast::Out& o) {
    Set all;
    add(all, o.band), add(all, o.present);
    all.push_back(o.overall);
    return all;
}
Set listed(const Partials::Out& o) {
    Set all;
    add(all, o.hz), add(all, o.pitch), add(all, o.level), add(all, o.age), add(all, o.active), add(all, o.birth);
    all.insert(all.end(), {static_cast<float>(o.count), o.tonalness});
    return all;
}
Set listed(const BassChord::Out& o) {
    Set all = {o.bassMidi, o.bassClass, o.bassConfidence, o.chordRoot, o.chordQuality, o.chordConfidence, o.changed, o.tuning};
    add(all, o.chroma);
    return all;
}

// Plays the whole sound; on hop `newSong` the flow says so. A long spectrum is spoilt while silent: nobody may read it.
Trace play(Rig& rig, const Hops& hops, bool isLong, int newSong = -1) {
    Trace trace;
    for (size_t h = 0; h < hops.raw.size(); h++) {
        rig.spectrum = hops.raw[h];
        if (isLong && hops.silent[h]) std::fill(rig.spectrum.begin(), rig.spectrum.end(), std::nanf(""));
        rig.flow[flow::kSilent] = hops.silent[h] ? 1.0f : 0.0f;
        rig.flow[flow::kNewSong] = static_cast<int>(h) == newSong ? 1.0f : 0.0f;
        trace.push_back(rig.step());
    }
    return trace;
}

// The same through the plain class, `atNewSong` called before hop `newSong`.
template <class Plain>
Trace playPlain(const Hops& hops, int size, bool scale, int newSong = -1, const std::function<void(Plain&)>& atNewSong = {}) {
    Plain plain;
    plain.configure({kFormat.rate, size, static_cast<float>(kFormat.hop) / kFormat.rate});
    typename Plain::Out out;
    Trace trace;
    for (size_t h = 0; h < hops.raw.size(); h++) {
        if (static_cast<int>(h) == newSong) atNewSong(plain);
        const Set mag = scale ? scaled(hops.raw[h], size) : hops.raw[h];
        plain.step(mag.data(), hops.silent[h], out);
        trace.push_back(listed(out));
    }
    return trace;
}

template <class Plain>
void testOperator(const OperatorType& type, std::string_view name, const std::vector<int>& outputs, int size, bool isLong,
                  const std::function<void(Plain&)>& atNewSong) {
    const int width = size / 2 + 1;
    CHECK(type.name == name, "%s", type.name);
    CHECK(type.minInputs == 2 && type.maxInputs == 2 && wordsIn(type.inputs) == 2, "%s: two inputs", type.name);

    // Wrong inputs are refused.
    const std::unique_ptr<Operator> op = type.make();
    std::vector<int> made(outputs.size(), 0);
    constexpr int kFlowWidth = flow::kWidth;
    CHECK(op->configure(kFormat, {}, std::array{width, kFlowWidth}, made) && made == outputs, "%s: its outputs' widths", type.name);
    for (const auto& [spectrum, flow] : {std::pair{width + 1, kFlowWidth}, {width - 1, kFlowWidth}, {0, kFlowWidth}, {1, kFlowWidth}, {width, kFlowWidth + 1}, {width, 0}}) {
        CHECK(!op->configure(kFormat, {}, std::array{spectrum, flow}, made), "%s took a spectrum of %d and a flow of %d", type.name, spectrum, flow);
    }
    CHECK(!op->configure(kFormat, {}, std::array{width}, made), "%s: an input short", type.name);
    CHECK(!op->configure(kFormat, {}, std::array{width, kFlowWidth, 1}, made), "%s: an input over", type.name);
    CHECK(!op->configure({0.0f, 512}, {}, std::array{width, kFlowWidth}, made), "%s: no rate", type.name);
    CHECK(!op->configure({48000.0f, 0}, {}, std::array{width, kFlowWidth}, made), "%s: no hop", type.name);
    std::vector<int> fewer(outputs.size() - 1, 0);
    CHECK(!op->configure(kFormat, {}, std::array{width, kFlowWidth}, fewer), "%s: an output short", type.name);

    // What it says is the plain class's word, silence included.
    const Hops& hops = isLong ? longHops() : shortHops();
    CHECK(std::count(hops.silent.begin(), hops.silent.end(), true) > 20, "the sound has a silence in it");
    Rig rig(type, width);
    const Trace first = play(rig, hops, isLong);
    const Trace plain = playPlain<Plain>(hops, size, isLong);
    CHECK(first == plain, "%s is not what the plain class says", type.name);
    CHECK(first.front() != first[60] && first[60] != first.back(), "%s: something happens", type.name);
    for (size_t h = 0; h < first.size(); h++) {
        CHECK(std::all_of(first[h].begin(), first[h].end(), [](float v) { return std::isfinite(v); }), "%s: hop %zu is not finite", type.name, h);
    }

    // It remembers, and reset() forgets it all.
    CHECK(play(rig, hops, isLong) != first, "%s: it remembers", type.name);
    rig.op->reset();
    CHECK(play(rig, hops, isLong) == first, "%s: reset() is as new", type.name);

    // A new song, in the middle of the sound: what the plain class does when told before that hop.
    constexpr int kAt = 80;
    rig.op->reset();
    const Trace other = play(rig, hops, isLong, kAt);
    CHECK(other == playPlain<Plain>(hops, size, isLong, kAt, atNewSong), "%s: a new song is not started before its hop", type.name);
    CHECK(std::equal(other.begin(), other.begin() + kAt, first.begin()) && other != first, "%s: a new song changes nothing", type.name);

    // A broken spectrum: finite while it lasts and after.
    for (const float bad : {std::nanf(""), std::numeric_limits<float>::infinity(), 1e30f, 3e38f}) {
        rig.op->reset();
        for (size_t h = 0; h < 100; h++) {
            rig.spectrum = hops.raw[h];
            rig.flow[flow::kSilent] = 0.0f;
            if (h >= 50 && h < 55) {
                for (size_t k = h % 7; k < rig.spectrum.size(); k += 7) rig.spectrum[k] = bad;
            }
            const Set all = rig.step();
            CHECK(std::all_of(all.begin(), all.end(), [](float v) { return std::isfinite(v); }), "%s: %g on hop %zu", type.name, static_cast<double>(bad), h);
        }
    }

    // Every size the engine may be set to runs: configured again, it is as new at that size.
    for (int n = 256; n <= 32768; n *= 2) {
        CHECK(rig.op->configure(kFormat, {}, std::array{n / 2 + 1, kFlowWidth}, made) && made == outputs, "%s at %d samples", type.name, n);
        rig.spectrum.assign(static_cast<size_t>(n / 2 + 1), 0.01f);
        rig.flow.assign(flow::kWidth, 0.0f);
        const Set all = rig.step();
        CHECK(std::all_of(all.begin(), all.end(), [](float v) { return std::isfinite(v); }), "%s at %d samples", type.name, n);
    }
}

// The long spectrum comes unscaled. A 220 Hz tone at -88 dBFS is under the floor of Partials, one at -108 under
// BassChord's; read without the scale, both would be loud.
void testTheScale() {
    const auto tone = [](Rig& rig, float amplitude) {
        const float raw = amplitude * kLong / 4.0f;
        rig.spectrum[19] = raw;
        rig.spectrum[18] = rig.spectrum[20] = 0.5f * raw;
        Set all;
        for (int h = 0; h < 40; h++) all = rig.step();
        return all;
    };
    constexpr size_t kCount = 6 * Partials::kSlots;
    for (const bool heard : {false, true}) {
        Rig tones(kPartialsType, kLong / 2 + 1);
        CHECK((tone(tones, heard ? 4e-4f : 4e-5f)[kCount] == 1.0f) == heard, "partials: a tone %s the floor", heard ? "over" : "under");
        Rig bass(kBassChordType, kLong / 2 + 1);
        CHECK((tone(bass, heard ? 4e-5f : 4e-6f)[BassChordOp::kBassConfidence] > 0.5f) == heard, "bassChord: a tone %s the floor", heard ? "over" : "under");
    }
}

// What a new song leaves and what it takes, in the words of the headers.
void testNewSong() {
    constexpr int kAt = 80;  // 0.85 s, the first chord still held
    Rig chords(kBassChordType, kLong / 2 + 1);
    const Trace chord = play(chords, longHops(), true, kAt);
    CHECK(chord[kAt - 1][3] == 0.0f && chord[kAt][3] == -1.0f, "the chord is forgotten: %.0f, then %.0f", static_cast<double>(chord[kAt - 1][3]),
          static_cast<double>(chord[kAt][3]));
    Rig tones(kPartialsType, kLong / 2 + 1);
    const Trace partial = play(tones, longHops(), true, kAt);
    constexpr size_t kCount = 6 * Partials::kSlots;
    CHECK(partial[kAt - 1][kCount] > 3.0f && partial[kAt][kCount] >= partial[kAt - 1][kCount] - 1.0f, "the tones play on: %.0f, then %.0f",
          static_cast<double>(partial[kAt - 1][kCount]), static_cast<double>(partial[kAt][kCount]));
    // Said in the middle of a held sound, it is no hit.
    Rig drums(kDrumOnsetsType, kShort / 2 + 1);
    std::fill(drums.spectrum.begin(), drums.spectrum.end(), 0.01f);
    for (int h = 0; h < 100; h++) drums.step();
    drums.flow[flow::kNewSong] = 1.0f;
    drums.step();
    drums.flow[flow::kNewSong] = 0.0f;
    for (int h = 0; h < 5; h++) {
        const Set all = drums.step();
        CHECK(all[0] == 0.0f && all[1] == 0.0f && all[2] == 0.0f, "a new song in a held sound hits");
    }
}

}  // namespace

int main() {
    constexpr int kSlots = Partials::kSlots;
    testOperator<DrumOnsets>(kDrumOnsetsType, "drumOnsets", {3, 3, 3}, kShort, false, [](DrumOnsets& p) { p.newSong(); });
    testOperator<Contrast>(kContrastType, "contrast", {7, 7, 1}, kLong, true, [](Contrast& p) { p.reset(); });
    testOperator<Partials>(kPartialsType, "partials", {kSlots, kSlots, kSlots, kSlots, kSlots, kSlots, 2}, kLong, true, [](Partials& p) { p.newSong(); });
    testOperator<BassChord>(kBassChordType, "bassChord", {3, 4, 1, 12}, kLong, true, [](BassChord& p) { p.reset(); });
    testTheScale();
    testNewSong();
    if (failures == 0) std::printf("ops_new_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
