#pragma once
#include <algorithm>
#include <array>
#include <cmath>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// The frame's spectrum: the loudest bin in each of 64 log-spaced bands, 0..1 of a slow peak.
//
//   port         width       meaning
//   in  tilted   n/2 + 1     the tilted spectrum
//   in  flow     flow::      the hop's state
//   out row      64          20 Hz to 20 kHz; all 0 while silent
//   out peak     1           the slow peak the row is measured against; holds while silent
class SpectrumRow final : public Operator {
public:
    enum Input { kTilted, kFlow, kInputs };
    enum Output { kRow, kPeak, kOutputs };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kTilted];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        out[kRow] = GEODE_SOUND_SPECTRUM_POINTS;
        out[kPeak] = 1;
        const SpectrumSpec spec = spectrumOf(format, width);
        for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) spectrumBins_[i] = spectrumPointBins(spec, i);
        reset();
        return true;
    }

    void reset() override { spectrumPeak_ = kPeakFloor; }

    void step(const Hop& hop, In in, Out outs) override {
        const float dt = hop.seconds;
        const std::span<const float> tilted = in[kTilted];
        const std::span<float> out = outs[kRow];
        // Behind the gate the row is empty and the peak holds: left to decay, it would fall to the noise
        // floor and stretch that to full scale while everything else reads silence.
        if (on(in[kFlow][flow::kSilent])) {
            std::fill(out.begin(), out.end(), 0.0f);
            outs[kPeak][0] = spectrumPeak_;
            return;
        }
        float frameMax = 0.0f;
        for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) {
            float v = 0.0f;
            for (int k = spectrumBins_[i].from; k < spectrumBins_[i].to; k++) v = std::max(v, tilted[k]);
            out[i] = v;
            frameMax = std::max(frameMax, v);
        }
        // A slow peak (2 s half-life) rather than the long mean: textures want 0..1, and a hit should touch 1.
        spectrumPeak_ = std::max({frameMax, spectrumPeak_ * std::exp(-dt * kLn2 / 2.0f), kPeakFloor});
        for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) out[i] = clamp01(out[i] / spectrumPeak_);
        outs[kPeak][0] = spectrumPeak_;
    }

private:
    static constexpr float kLn2 = 0.69314718f;
    static constexpr float kPeakFloor = 1e-6f;

    std::array<BinRange, GEODE_SOUND_SPECTRUM_POINTS> spectrumBins_{};
    float spectrumPeak_ = kPeakFloor;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kSpectrumRowType{
    "spectrumRow", SpectrumRow::kInputs, SpectrumRow::kInputs, "tilted|flow", "row|peak", {}, net::make<SpectrumRow>, nullptr, nullptr,
    ";peak"};

}  // namespace geode::sound::ops
