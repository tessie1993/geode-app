// Host test for the operators that read the spectrum, the window and the filter bank's levels (core/sound/ops: Levels,
// SpectrumRow, Tone, Flux, Energy, Stereo), built with the runner's own compiler in CI:
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/ops_spectrum_test.cpp core/sound/Tuning.cpp -o ops_spectrum_test
//
// Each refuses inputs of the wrong number or width, starts over on reset() exactly as when new, and says the plain
// thing about plain input. That their numbers are the sound engine's own is sound_golden_test's to hold.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <span>
#include <vector>

#include "sound/Tuning.hpp"
#include "sound/ops/Energy.hpp"
#include "sound/ops/Flux.hpp"
#include "sound/ops/Levels.hpp"
#include "sound/ops/SpectrumRow.hpp"
#include "sound/ops/Stereo.hpp"
#include "sound/ops/Tone.hpp"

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
constexpr int kBins = kN / 2 + 1;

using Channels = std::vector<std::vector<float>>;

// An operator with its wires: inputs to fill, outputs to read.
struct Rig {
    Operator& op;
    Channels in;
    Channels out;
    int64_t position = 0;

    Rig(Operator& o, const std::vector<int>& widths, size_t outputs) : op(o) {
        std::vector<int> outWidths(outputs, 0);
        CHECK(op.configure(kFormat, {}, widths, outWidths), "the widths it asks for");
        for (int w : widths) in.emplace_back(static_cast<size_t>(w), 0.0f);
        for (int w : outWidths) {
            CHECK(w > 0, "every output's width is written");
            out.emplace_back(static_cast<size_t>(w), -99.0f);
        }
    }
    void step() {
        const std::vector<std::span<const float>> ins(in.begin(), in.end());
        const std::vector<std::span<float>> outs(out.begin(), out.end());
        position += kFormat.hop;
        op.step({position, static_cast<float>(kFormat.hop) / kFormat.rate}, ins, outs);
    }
};

float noise(uint32_t& seed) {
    seed = seed * 1664525u + 1013904223u;
    return static_cast<float>(seed >> 8) / 16777216.0f;
}

// Wrong widths are refused one by one; the outputs of a run on noise, gate open and shut, are finite and the same
// after reset() as from a new operator.
template <class Op>
void testContract(const char* name, const std::vector<int>& widths, size_t outputs, int flowPort) {
    Op op;
    std::vector<int> out(outputs, 0);
    for (size_t i = 0; i < widths.size(); i++) {
        std::vector<int> wrong = widths;
        wrong[i]++;
        CHECK(!op.configure(kFormat, {}, wrong, out), "%s: input %zu one too wide", name, i);
        wrong[i] = 0;
        CHECK(!op.configure(kFormat, {}, wrong, out), "%s: input %zu empty", name, i);
    }
    std::vector<int> count = widths;
    count.pop_back();
    CHECK(!op.configure(kFormat, {}, count, out), "%s: an input short", name);
    count = widths;
    count.push_back(1);
    CHECK(!op.configure(kFormat, {}, count, out), "%s: an input over", name);

    const auto play = [&](Rig& rig, uint32_t seed) {
        Channels all;
        for (int h = 0; h < 60; h++) {
            const float swell = 0.1f * static_cast<float>(h + 1) / 60.0f;
            for (auto& set : rig.in) {
                for (float& v : set) v = swell * noise(seed);
            }
            if (flowPort >= 0) {
                std::vector<float>& flow = rig.in[static_cast<size_t>(flowPort)];
                std::fill(flow.begin(), flow.end(), 0.0f);
                flow[flow::kSilent] = h / 10 == 3 ? 1.0f : 0.0f;
                flow[flow::kWarm] = h < 20 ? 1.0f : 0.0f;
            }
            rig.step();
            for (const auto& set : rig.out) {
                for (float v : set) CHECK(std::isfinite(v) && v != -99.0f, "%s: every channel written, hop %d", name, h);
                all.push_back(set);
            }
        }
        return all;
    };
    Rig rig(op, widths, outputs);
    const Channels first = play(rig, 1);
    CHECK(play(rig, 1) != first, "%s: it remembers", name);
    op.reset();
    CHECK(play(rig, 1) == first, "%s: reset() is as new", name);
}

const std::vector<int> kLevelsIn = {kBins, kBins, slice::kWidth, flow::kWidth, kTuningWidth, 1};

void testContracts() {
    testContract<Levels>("Levels", kLevelsIn, Levels::kOutputs, Levels::kFlow);
    testContract<SpectrumRow>("SpectrumRow", {kBins, flow::kWidth}, SpectrumRow::kOutputs, SpectrumRow::kFlow);
    testContract<Tone>("Tone", {kBins, flow::kWidth}, Tone::kOutputs, Tone::kFlow);
    testContract<Flux>("Flux", {kBins, flow::kWidth}, Flux::kOutputs, Flux::kFlow);
    testContract<Energy>("Energy", {1}, Energy::kOutputs, -1);
    testContract<Stereo>("Stereo", {kN, kN, flow::kWidth}, Stereo::kOutputs, Stereo::kFlow);

    Tone tone;
    std::vector<int> out(Tone::kOutputs, 0);
    const std::vector<int> in = {kBins, flow::kWidth};
    CHECK(!tone.configure({0.0f, 512}, {}, in, out), "no rate");
    CHECK(!tone.configure({48000.0f, 0}, {}, in, out), "no hop");
}

void testLevels() {
    Levels op;
    Rig rig(op, kLevelsIn, Levels::kOutputs);
    const GeodeSoundTuning t = tuning::defaults();
    const float* slots = reinterpret_cast<const float*>(&t);
    std::copy(slots, slots + kTuningWidth, rig.in[Levels::kTuning].begin());
    std::fill(rig.in[Levels::kTilted].begin(), rig.in[Levels::kTilted].end(), 0.01f);
    std::fill(rig.in[Levels::kMag].begin(), rig.in[Levels::kMag].end(), 0.01f);
    std::fill(rig.in[Levels::kSlices].begin(), rig.in[Levels::kSlices].end(), 0.1f);
    rig.in[Levels::kRms][0] = std::pow(10.0f, -30.0f / 20.0f);
    for (int h = 0; h < 400; h++) rig.step();
    const std::vector<float>& level = rig.out[Levels::kLevels];
    const std::vector<float>& shaped = rig.out[Levels::kShaped];
    for (float v : level) CHECK(std::fabs(v - 1.0f) < 0.01f, "a steady sound is typical: %.3f", static_cast<double>(v));
    CHECK(std::fabs(shaped[Levels::kLoudness] - 0.5f) < 1e-3f, "-30 dB reads a half: %.3f", static_cast<double>(shaped[Levels::kLoudness]));
    const float before = shaped[Levels::kBassTime];
    // A hit in the bass alone, ten times as loud.
    std::fill_n(rig.in[Levels::kTilted].begin(), 11, 0.1f);
    std::fill_n(rig.in[Levels::kMag].begin(), 11, 0.1f);
    rig.step();
    CHECK(level[Levels::kBass] > 3.0f && level[Levels::kBass] <= 4.0f, "the bass bends under 4: %.3f", static_cast<double>(level[Levels::kBass]));
    CHECK(level[Levels::kTreble] < 1.01f, "the treble does not hear it: %.3f", static_cast<double>(level[Levels::kTreble]));
    CHECK(rig.out[Levels::kRawVol][0] > 3.0f, "the raw volume is not limited: %.3f", static_cast<double>(rig.out[Levels::kRawVol][0]));
    CHECK(rig.out[Levels::kEq][2] > 3.0f && rig.out[Levels::kEq][12] < 1.01f, "the EQ tells 60 Hz from 5.6 kHz");
    CHECK(rig.out[Levels::kEqSum][2] >= 0.1f, "the EQ's sums are magnitudes: %.3f", static_cast<double>(rig.out[Levels::kEqSum][2]));
    CHECK(shaped[Levels::kBassTime] > before, "the bass clock runs");
}

void testSpectrumRow() {
    SpectrumRow op;
    Rig rig(op, {kBins, flow::kWidth}, SpectrumRow::kOutputs);
    rig.in[SpectrumRow::kTilted][427] = 0.5f;  // 10 kHz
    rig.step();
    const std::vector<float>& row = rig.out[SpectrumRow::kRow];
    const auto top = std::max_element(row.begin(), row.end());
    const auto at = static_cast<int>(top - row.begin());
    CHECK(*top == 1.0f && at == 57, "10 kHz is the 58th of 64 points: %d, %.3f", at, static_cast<double>(*top));
    CHECK(rig.out[SpectrumRow::kPeak][0] == 0.5f, "the peak is the loudest bin");
    rig.in[SpectrumRow::kFlow][flow::kSilent] = 1.0f;
    for (int h = 0; h < 200; h++) rig.step();
    CHECK(rig.out[SpectrumRow::kPeak][0] == 0.5f, "the peak holds while silent");
    CHECK(*std::max_element(row.begin(), row.end()) == 0.0f, "the row is empty while silent");
    rig.in[SpectrumRow::kFlow][flow::kSilent] = 0.0f;
    rig.in[SpectrumRow::kTilted][427] = 0.0f;
    rig.step();
    const float peak = rig.out[SpectrumRow::kPeak][0];
    CHECK(peak < 0.5f && peak > 0.49f, "and falls slowly after: %.4f", static_cast<double>(peak));
}

void testTone() {
    Tone op;
    Rig rig(op, {kBins, flow::kWidth}, Tone::kOutputs);
    const std::vector<float>& tone = rig.out[Tone::kTone];
    std::vector<float>& mag = rig.in[Tone::kMag];
    const auto close = [](float a, float b) { return std::fabs(a - b) < 0.01f; };
    mag[43] = 0.5f;  // 1008 Hz
    for (int h = 0; h < 200; h++) rig.step();
    const float want = logAxis(43.0f * 48000.0f / kN);
    CHECK(close(tone[Tone::kCentroid], want) && close(tone[Tone::kRolloff], want) && close(tone[Tone::kPeakFreq], want),
          "one tone is centroid, rolloff and peak at once: %.3f %.3f %.3f, not %.3f", static_cast<double>(tone[Tone::kCentroid]),
          static_cast<double>(tone[Tone::kRolloff]), static_cast<double>(tone[Tone::kPeakFreq]), static_cast<double>(want));
    CHECK(tone[Tone::kFlatness] < 0.01f, "a tone is not flat: %.3f", static_cast<double>(tone[Tone::kFlatness]));
    CHECK(close(tone[Tone::kPeakMag], 1.0f), "a held tone is at its own peak: %.3f", static_cast<double>(tone[Tone::kPeakMag]));
    const std::vector<float> held = tone;
    std::fill(mag.begin(), mag.end(), 0.1f);
    rig.in[Tone::kFlow][flow::kSilent] = 1.0f;
    rig.step();
    CHECK(tone == held, "it holds while silent");
    rig.in[Tone::kFlow][flow::kSilent] = 0.0f;
    for (int h = 0; h < 200; h++) rig.step();
    CHECK(tone[Tone::kFlatness] > 0.99f, "a flat spectrum is: %.3f", static_cast<double>(tone[Tone::kFlatness]));
}

void testFlux() {
    Flux op;
    Rig rig(op, {kBins, flow::kWidth}, Flux::kOutputs);
    std::vector<float>& mag = rig.in[Flux::kMag];
    uint32_t seed = 7;
    const auto hiss = [&] {
        for (float& v : mag) v = 0.001f + 0.001f * noise(seed);
        rig.step();
    };
    // 1/30 s is three hops of 512 at 48 kHz: until then there is nothing to compare with.
    for (int h = 0; h < 3; h++) {
        hiss();
        CHECK(rig.out[Flux::kFlux][0] == 1.0f, "hop %d has nothing to rise over", h);
    }
    for (int h = 0; h < 200; h++) hiss();
    for (float& v : mag) v = 0.05f;
    rig.step();
    CHECK(rig.out[Flux::kFlux][0] > 3.0f, "a burst is new: %.3f", static_cast<double>(rig.out[Flux::kFlux][0]));
    CHECK(rig.out[Flux::kHfc][0] > 3.0f, "and holds highs: %.3f", static_cast<double>(rig.out[Flux::kHfc][0]));
    for (int h = 0; h < 3; h++) rig.step();
    CHECK(rig.out[Flux::kFlux][0] < 0.01f, "held, it is no longer: %.3f", static_cast<double>(rig.out[Flux::kFlux][0]));
}

void testEnergy() {
    Energy op;
    Rig rig(op, {1}, Energy::kOutputs);
    const std::vector<float>& energy = rig.out[Energy::kEnergy];
    rig.step();
    CHECK(energy[Energy::kEnergyTrend] == 0.5f, "nothing yet is steady: %.3f", static_cast<double>(energy[Energy::kEnergyTrend]));
    rig.in[Energy::kRms][0] = 0.5f;
    for (int h = 0; h < 6000; h++) rig.step();
    CHECK(std::fabs(energy[Energy::kEnergyTrend] - 0.5f) < 0.01f, "a held level is steady: %.3f", static_cast<double>(energy[Energy::kEnergyTrend]));
    CHECK(std::fabs(energy[Energy::kEnergyShort] - 0.25f) < 0.001f, "the energy is the mean square: %.4f", static_cast<double>(energy[Energy::kEnergyShort]));
    rig.in[Energy::kRms][0] = 0.1f;
    for (int h = 0; h < 100; h++) rig.step();
    CHECK(energy[Energy::kEnergyTrend] < 0.2f, "a drop falls: %.3f", static_cast<double>(energy[Energy::kEnergyTrend]));
}

void testStereo() {
    Stereo op;
    Rig rig(op, {kN, kN, flow::kWidth}, Stereo::kOutputs);
    const std::vector<float>& stereo = rig.out[Stereo::kStereo];
    const auto hold = [&](float left, float right) {
        for (int i = 0; i < kN; i++) {
            const auto k = static_cast<size_t>(i);
            rig.in[Stereo::kLeft][k] = i % 2 == 0 ? left : -left;
            rig.in[Stereo::kRight][k] = i % 2 == 0 ? right : -right;
        }
        for (int h = 0; h < 200; h++) rig.step();
    };
    hold(0.5f, 0.5f);
    CHECK(stereo[Stereo::kStereoWidth] == 0.0f && stereo[Stereo::kStereoPan] == 0.0f, "mono has no width and no side");
    hold(0.0f, 0.5f);
    CHECK(stereo[Stereo::kStereoPan] > 0.99f, "right is 1: %.3f", static_cast<double>(stereo[Stereo::kStereoPan]));
    hold(0.5f, -0.5f);
    CHECK(stereo[Stereo::kStereoWidth] > 0.99f, "opposite channels are all side: %.3f", static_cast<double>(stereo[Stereo::kStereoWidth]));
    rig.in[Stereo::kFlow][flow::kSilent] = 1.0f;
    hold(0.5f, 0.5f);
    CHECK(stereo[Stereo::kStereoWidth] > 0.99f, "it holds while silent");
}

}  // namespace

int main() {
    testContracts();
    testLevels();
    testSpectrumRow();
    testTone();
    testFlux();
    testEnergy();
    testStereo();
    if (failures == 0) std::printf("ops_spectrum_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
