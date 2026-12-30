// Host test for the operators of what a sound graph hears beyond the frame (core/sound/ops: SharpBass, Split, BandPan),
// built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/ops_detail_test.cpp core/sound/Fft.cpp core/sound/Pffft.cpp -o ops_detail_test
//
// Each refuses inputs of the wrong number or width, starts over on reset() exactly as when new, allocates nothing a hop,
// and says the plain thing about plain input.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <new>
#include <numbers>
#include <span>
#include <string_view>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/SoundDetail.hpp"
#include "sound/ops/BandPan.hpp"
#include "sound/ops/SharpBass.hpp"
#include "sound/ops/Split.hpp"

namespace {
std::atomic<long> allocations{0};
}  // namespace

// Counted, so a hop can be shown to make none; out of line for the reason cast_audio_test.cpp gives.
[[gnu::noinline]] void* operator new(std::size_t n) {
    allocations.fetch_add(1, std::memory_order_relaxed);
    if (void* p = std::malloc(n != 0 ? n : 1)) return p;
    throw std::bad_alloc();
}
[[gnu::noinline]] void operator delete(void* p) noexcept { std::free(p); }
[[gnu::noinline]] void operator delete(void* p, std::size_t) noexcept { std::free(p); }

using namespace geode::sound;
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
constexpr int kN = 2048;
constexpr int kBinCount = kN / 2 + 1;
constexpr float kTau = 2.0f * std::numbers::pi_v<float>;
constexpr float kFromStart[] = {1.0f};

using Channels = std::vector<std::vector<float>>;

// An operator with its wires: inputs to fill, outputs to read.
struct Rig {
    Operator& op;
    Channels in;
    Channels out;
    std::vector<std::span<const float>> ins;
    std::vector<std::span<float>> outs;
    int64_t position = 0;

    Rig(Operator& o, const std::vector<int>& widths, size_t outputs, std::span<const float> settings = {}) : op(o) {
        std::vector<int> outWidths(outputs, 0);
        CHECK(op.configure(kFormat, settings, widths, outWidths), "the widths it asks for");
        for (int w : widths) in.emplace_back(static_cast<size_t>(w), 0.0f);
        for (int w : outWidths) {
            CHECK(w > 0, "every output's width is written");
            out.emplace_back(static_cast<size_t>(w), -99.0f);
        }
        ins.assign(in.begin(), in.end());
        outs.assign(out.begin(), out.end());
    }
    void step() {
        position += kFormat.hop;
        // A test may have put another buffer in an input's place.
        std::copy(in.begin(), in.end(), ins.begin());
        const long before = allocations.load();
        op.step({position, static_cast<float>(kFormat.hop) / kFormat.rate}, ins, outs);
        CHECK(allocations.load() == before, "a hop allocates nothing");
    }
};

float noise(uint32_t& seed) {
    seed = seed * 1664525u + 1013904223u;
    return static_cast<float>(seed >> 8) / 16777216.0f;
}

// Wrong widths are refused one by one; the outputs of a run on noise, gate open and shut, are finite, 0 behind the gate
// but for the outputs in `held`, and the same after reset() as from a new operator.
template <class Op>
void testContract(const char* name, const std::vector<int>& widths, int flowPort, int held, std::span<const float> settings = {}) {
    Op op;
    std::vector<int> out(Op::kOutputs, 0);
    for (size_t i = 0; i < widths.size(); i++) {
        std::vector<int> wrong = widths;
        wrong[i]++;
        CHECK(!op.configure(kFormat, settings, wrong, out), "%s: input %zu one too wide", name, i);
        wrong[i] = 0;
        CHECK(!op.configure(kFormat, settings, wrong, out), "%s: input %zu empty", name, i);
    }
    std::vector<int> count = widths;
    count.pop_back();
    CHECK(!op.configure(kFormat, settings, count, out), "%s: an input short", name);
    count = widths;
    count.push_back(1);
    CHECK(!op.configure(kFormat, settings, count, out), "%s: an input over", name);
    CHECK(!op.configure({0.0f, 512}, settings, widths, out), "%s: no rate", name);
    CHECK(!op.configure({48000.0f, 0}, settings, widths, out), "%s: no hop", name);

    const auto play = [&](Rig& rig, uint32_t seed) {
        Channels all;
        for (int h = 0; h < 60; h++) {
            const float swell = 0.1f * static_cast<float>(h + 1) / 60.0f;
            for (auto& set : rig.in) {
                for (float& v : set) v = swell * noise(seed);
            }
            const bool silent = h / 10 == 3;
            std::vector<float>& flow = rig.in[static_cast<size_t>(flowPort)];
            std::fill(flow.begin(), flow.end(), 0.0f);
            flow[flow::kSilent] = silent ? 1.0f : 0.0f;
            rig.step();
            for (size_t o = 0; o < rig.out.size(); o++) {
                for (float v : rig.out[o]) {
                    CHECK(std::isfinite(v) && v != -99.0f, "%s: every channel written, hop %d", name, h);
                    CHECK(!silent || static_cast<int>(o) == held || v == 0.0f, "%s: 0 behind the gate, output %zu", name, o);
                }
                all.push_back(rig.out[o]);
            }
        }
        return all;
    };
    Rig rig(op, widths, Op::kOutputs, settings);
    const Channels first = play(rig, 1);
    play(rig, 2);
    op.reset();
    CHECK(play(rig, 1) == first, "%s: reset() is as new", name);
}

// The registry's row names every port, makes the operator, and its settings' defaults are what no settings mean.
template <class Op>
void testType(const net::OperatorType& type, const char* name, const std::vector<int>& widths) {
    CHECK(std::string_view(type.name) == name, "its name in a file");
    CHECK(type.minInputs == Op::kInputs && type.maxInputs == Op::kInputs, "%s: every input is needed", name);
    CHECK(std::count(type.inputs, type.inputs + std::strlen(type.inputs), '|') + 1 == Op::kInputs, "%s: every input has a name", name);
    CHECK(std::count(type.outputs, type.outputs + std::strlen(type.outputs), '|') + 1 == Op::kOutputs, "%s: every output has one", name);
    std::vector<float> settings;
    for (const net::SettingInfo& s : type.settings) settings.push_back(s.fallback);
    std::vector<int> out(Op::kOutputs, 0);
    CHECK(type.make()->configure(kFormat, settings, widths, out), "%s: runs on its defaults", name);
}

const std::vector<int> kSharpBassIn = {kBinCount, kBinCount, kN + 1, 1, flow::kWidth};
const std::vector<int> kSplitIn = {kBinCount, flow::kWidth};
const std::vector<int> kBandPanIn = {kN, kN, kN, kN, flow::kWidth};

void testContracts() {
    testContract<SharpBass>("SharpBass", kSharpBassIn, SharpBass::kFlow, SharpBass::kAxis);
    testContract<Split>("Split, added", kSplitIn, Split::kFlow, Split::kHas);
    testContract<Split>("Split, from the start", kSplitIn, Split::kFlow, Split::kHas, kFromStart);
    testContract<BandPan>("BandPan", kBandPanIn, BandPan::kFlow, -1);

    testType<SharpBass>(kSharpBassType, "sharpBass", kSharpBassIn);
    testType<Split>(kSplitType, "split", kSplitIn);
    testType<BandPan>(kBandPanType, "bandPan", kBandPanIn);

    // Too short an FFT for the fine points.
    std::vector<int> three(SharpBass::kOutputs, 0);
    CHECK(!SharpBass().configure(kFormat, {}, std::vector<int>{17, 17, 33, 1, flow::kWidth}, three), "an FFT of 32");
    CHECK(SharpBass().configure(kFormat, {}, std::vector<int>{33, 33, 65, 1, flow::kWidth}, three), "one of 64");
    std::vector<int> four(Split::kOutputs, 0);
    CHECK(!Split().configure(kFormat, std::vector<float>{1.0f, 0.0f}, kSplitIn, four), "a setting over");
}

std::vector<float> hann(int n) {
    std::vector<float> w(static_cast<size_t>(n));
    for (int i = 0; i < n; i++) w[static_cast<size_t>(i)] = 0.5f - 0.5f * std::cos(kTau * static_cast<float>(i) / static_cast<float>(n));
    return w;
}

std::vector<float> tone(float hz, float size, int n) {
    std::vector<float> v(static_cast<size_t>(n));
    for (int i = 0; i < n; i++) v[static_cast<size_t>(i)] = size * std::sin(kTau * hz * static_cast<float>(i) / kFormat.rate);
    return v;
}

// The point a frequency lies in.
int pointOf(float hz) {
    const float fine = 0.5f * kFormat.rate / kN;
    int i = 0;
    while (i + 1 < SoundDetail::kPoints && SoundDetail::edgeHz(i + 1, fine, 20000.0f) <= hz) i++;
    return i;
}

void testSharpBass() {
    SharpBass op;
    Rig rig(op, kSharpBassIn, SharpBass::kOutputs);
    // A steady tone of half a full scale, through both FFTs as the engine makes them.
    const auto hear = [&](float hz) {
        std::vector<float> longer = tone(hz, 0.5f, 2 * kN);
        std::vector<float> shorter(longer.end() - kN, longer.end());
        const std::vector<float> longWindow = hann(2 * kN);
        const std::vector<float> window = hann(kN);
        for (size_t i = 0; i < longer.size(); i++) longer[i] *= longWindow[i];
        for (size_t i = 0; i < shorter.size(); i++) shorter[i] *= window[i];
        Fft(2 * kN).magnitudes(longer.data(), rig.in[SharpBass::kLongMag].data());
        Fft(kN).magnitudes(shorter.data(), rig.in[SharpBass::kMag].data());
        for (float& m : rig.in[SharpBass::kMag]) m *= 4.0f / kN;
        rig.in[SharpBass::kTilted] = rig.in[SharpBass::kMag];
        rig.in[SharpBass::kPeak][0] = 0.5f;
        rig.step();
    };
    const std::vector<float>& power = rig.out[SharpBass::kPower];
    const auto loudest = [&] { return static_cast<int>(std::max_element(power.begin(), power.end()) - power.begin()); };
    for (const float hz : {47.0f, 70.0f, 200.0f, 3000.0f}) {
        hear(hz);
        CHECK(std::abs(loudest() - pointOf(hz)) <= 1, "%.0f Hz is in point %d, not %d", static_cast<double>(hz), pointOf(hz), loudest());
        float all = 0.0f;
        for (float p : power) all += p;
        CHECK(std::fabs(all - 0.25f) < 0.03f, "half of a full scale is a quarter of its power: %.3f at %.0f Hz", static_cast<double>(all), static_cast<double>(hz));
        for (float v : rig.out[SharpBass::kLevel]) CHECK(v >= 0.0f && v <= 1.0f, "a level is 0 to 1");
    }
    CHECK(rig.out[SharpBass::kAxis][SharpBass::kFineHz] == 24000.0f / kN, "a fine point is a bin of the long FFT");
    CHECK(rig.out[SharpBass::kAxis][SharpBass::kTopHz] == 20000.0f, "up to 20 kHz");
}

void testSplit() {
    Split op;
    Rig rig(op, kSplitIn, Split::kOutputs, kFromStart);
    const float& drums = rig.out[Split::kDrums][0];
    const float& notes = rig.out[Split::kNotes][0];
    const float& has = rig.out[Split::kHas][0];
    std::vector<float>& mag = rig.in[Split::kMag];

    rig.step();
    CHECK(has == 1.0f, "from the start it waits for nothing");
    // One held line is a note, a flat burst over it a drum.
    mag[100] = 0.5f;
    for (int h = 0; h < 20; h++) rig.step();
    CHECK(drums < 0.01f && notes > 0.99f, "a held line is notes: %.3f, %.3f", static_cast<double>(drums), static_cast<double>(notes));
    for (float& m : mag) m += 0.2f;
    rig.step();
    CHECK(drums > 0.95f, "a burst is drums: %.3f", static_cast<double>(drums));
    CHECK(std::fabs(drums * drums + notes * notes - 1.0f) < 1.0e-3f, "the squares add up to the whole's");
    CHECK(rig.out[Split::kDrum][90] > 0.95f, "in the points too");

    // Added in the middle of the song: nothing for eight hops, the ninth as if it had always been there.
    Split late;
    Rig other(late, kSplitIn, Split::kOutputs);
    uint32_t seed = 7;
    const auto both = [&](const char* when) {
        for (int h = 1; h <= Split::kSplitHops; h++) {
            for (float& m : mag) m = 0.1f * noise(seed);
            other.in[Split::kMag] = mag;
            rig.step();
            other.step();
            const bool ready = h == Split::kSplitHops;
            CHECK(other.out[Split::kHas][0] == (ready ? 1.0f : 0.0f), "%s: it answers on the ninth hop, not %d", when, h);
            if (!ready) CHECK(other.out[Split::kDrums][0] == 0.0f && other.out[Split::kNotes][0] == 0.0f, "%s: 0 until then", when);
        }
        CHECK(other.out[Split::kDrum] == rig.out[Split::kDrum], "%s: then as if it had always been there", when);
    };
    both("added");
    late.reset();
    both("reset");
    // A song that starts over: configured again for it, on the same widths, without a new buffer.
    std::vector<int> widths(Split::kOutputs, 0);
    const long before = allocations.load();
    CHECK(late.configure(kFormat, kFromStart, kSplitIn, widths), "configured again");
    CHECK(allocations.load() == before, "which allocates nothing");
    other.step();
    CHECK(other.out[Split::kHas][0] == 1.0f, "and waits for nothing");
}

void testBandPan() {
    BandPan op;
    Rig rig(op, kBandPanIn, BandPan::kOutputs);
    rig.in[BandPan::kWindow] = hann(kN);
    const std::vector<float>& window = rig.in[BandPan::kWindow];
    Fft fft(kN);
    const auto hear = [&](float leftHz, float leftSize, float rightHz, float rightSize) {
        rig.in[BandPan::kLeft] = tone(leftHz, leftSize, kN);
        rig.in[BandPan::kRight] = tone(rightHz, rightSize, kN);
        std::vector<float> mono(kN);
        for (size_t i = 0; i < mono.size(); i++) mono[i] = 0.5f * (rig.in[BandPan::kLeft][i] + rig.in[BandPan::kRight][i]) * window[i];
        const float* bins = fft.transform(mono.data());
        std::copy(bins, bins + kN, rig.in[BandPan::kBins].begin());
        rig.step();
    };
    const std::vector<float>& pan = rig.out[BandPan::kPan];
    const auto at = [&](float hz) { return pan[static_cast<size_t>(pointOf(hz))]; };
    hear(500.0f, 0.3f, 4000.0f, 0.3f);
    CHECK(at(500.0f) < -0.99f, "left is -1: %.3f", static_cast<double>(at(500.0f)));
    CHECK(at(4000.0f) > 0.99f, "right is 1: %.3f", static_cast<double>(at(4000.0f)));
    hear(1000.0f, 0.4f, 1000.0f, 0.3f);
    CHECK(std::fabs(at(1000.0f) + 0.28f) < 0.01f, "a little left: %.3f", static_cast<double>(at(1000.0f)));
    hear(1000.0f, 0.3f, 1000.0f, 0.3f);
    CHECK(std::all_of(pan.begin(), pan.end(), [](float v) { return v == 0.0f; }), "mono has no side");
}

}  // namespace

int main() {
    testContracts();
    testSharpBass();
    testSplit();
    testBandPan();
    if (failures == 0) std::printf("ops_detail_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
