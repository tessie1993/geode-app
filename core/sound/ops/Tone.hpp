#pragma once
#include <algorithm>
#include <cmath>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// What the spectrum's shape says: where its weight and its strongest bin lie, how noisy it is, how many partials
// it holds. Every channel holds while silent.
//
//   port         width       meaning
//   in  mag      n/2 + 1     the untilted spectrum
//   in  flow     flow::      the hop's state
//   out tone     Channel     each 0..1; the frequencies (centroid, rolloff, peakFreq) on logAxis
class Tone final : public Operator {
public:
    enum Input { kMag, kFlow, kInputs };
    enum Output { kTone, kOutputs };
    enum Channel { kCentroid, kRolloff, kPeakFreq, kPeakMag, kFlatness, kDensityFast, kDensitySlow, kWidth };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        out[kTone] = kWidth;
        const SpectrumSpec spec = spectrumOf(format, width);
        n_ = spec.size;
        binHz_ = spec.binHz();
        audible_ = bins(spec, 20, 20000);
        musical_ = bins(spec, 100, 10000);
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outs) override {
        const float dt = hop.seconds;
        const std::span<const float> mag = in[kMag];
        State& s = state_;
        if (!on(in[kFlow][flow::kSilent])) {
            // Centroid, rolloff and the strongest bin, over the audible range on the untilted spectrum.
            double num = 0.0;
            double den = 0.0;
            int peak = audible_.from;
            for (int k = audible_.from; k < audible_.to; k++) {
                num += static_cast<double>(mag[k]) * k * binHz_;
                den += mag[k];
                if (mag[k] > mag[peak]) peak = k;
            }
            const float hz = den > 0.0 ? static_cast<float>(num / den) : 20.0f;
            s.centroid = follow(s.centroid, logAxis(hz), 0.05f, dt);
            double below = 0.0;
            int rolloff = audible_.to - 1;
            for (int k = audible_.from; k < audible_.to; k++) {
                below += mag[k];
                if (below >= 0.85 * den) {
                    rolloff = k;
                    break;
                }
            }
            s.rolloff = follow(s.rolloff, logAxis(static_cast<float>(rolloff) * binHz_), 0.05f, dt);
            s.peakFreq = follow(s.peakFreq, logAxis(static_cast<float>(peak) * binHz_), 0.03f, dt);
            s.peakMagPeak = std::max({mag[peak], s.peakMagPeak * std::exp(-dt * kLn2 / 3.0f), 1e-6f});
            s.peakMag = follow(s.peakMag, mag[peak] / s.peakMagPeak, 0.03f, dt);

            // Flatness and partial density over the musical middle, 100 Hz–10 kHz.
            double logSum = 0.0;
            double linSum = 0.0;
            float rangeMax = 0.0f;
            for (int k = musical_.from; k < musical_.to; k++) {
                const double p = static_cast<double>(mag[k]) * mag[k] + 1e-12;
                logSum += std::log(p);
                linSum += p;
                rangeMax = std::max(rangeMax, mag[k]);
            }
            const double count = musical_.to - musical_.from;
            // Music sits far from white noise (a raw flatness of ~0.01), so it is read in dB: -30 dB is 0, 0 dB is 1.
            const double flat = std::exp(logSum / count) / (linSum / count);
            s.flatness = follow(s.flatness, clamp01(1.0f + static_cast<float>(10.0 * std::log10(flat)) / 30.0f), 0.05f, dt);
            int peaks = 0;
            for (int k = std::max(musical_.from, 1); k < std::min(musical_.to, n_ / 2); k++) {
                if (mag[k] > mag[k - 1] && mag[k] >= mag[k + 1] && mag[k] > 0.1f * rangeMax) peaks++;
            }
            const float density = clamp01(static_cast<float>(peaks) / 48.0f);
            s.densityFast = follow(s.densityFast, density, 0.1f, dt);
            s.densitySlow = follow(s.densitySlow, density, 1.0f, dt);
        }
        const std::span<float> out = outs[kTone];
        out[kCentroid] = s.centroid;
        out[kRolloff] = s.rolloff;
        out[kPeakFreq] = s.peakFreq;
        out[kPeakMag] = clamp01(s.peakMag);
        out[kFlatness] = s.flatness;
        out[kDensityFast] = s.densityFast;
        out[kDensitySlow] = s.densitySlow;
    }

private:
    static constexpr float kLn2 = 0.69314718f;

    struct State {
        float centroid = 0.0f;
        float rolloff = 0.0f;
        float flatness = 0.0f;
        float densitySlow = 0.0f;
        float densityFast = 0.0f;
        float peakFreq = 0.0f;
        float peakMagPeak = 1e-6f;
        float peakMag = 0.0f;
    };

    int n_ = 0;
    float binHz_ = 0.0f;
    BinRange audible_;  // 20 Hz–20 kHz
    BinRange musical_;  // 100 Hz–10 kHz
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kToneType{
    "tone", Tone::kInputs, Tone::kInputs, "mag|flow", "tone", {}, net::make<Tone>, nullptr, nullptr,
    "centroid|rolloff|peakFreq|peakMag|flatness|densityFast|densitySlow"};

}  // namespace geode::sound::ops
