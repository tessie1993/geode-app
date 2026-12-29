#pragma once
#include <algorithm>
#include <cstddef>
#include <optional>
#include <vector>

#include "sound/Fft.hpp"
#include "sound/SoundDetail.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"
#include "sound/ops/SharpBass.hpp"

namespace geode::sound::ops {

// Where each SoundDetail point lies between left and right. Runs one FFT of its own, of the side signal. Remembers
// nothing.
//
//   port         width       meaning
//   in  bins     n           the short FFT's own bins, of the windowed mono, not scaled: Fft::bins(), re and im in turn
//                            (0 and n/2 are real and share the first pair, so there are n floats, not n + 2)
//   in  left     n           the hop's samples, not windowed
//   in  right    n
//   in  window   n           the window `bins` were made through
//   in  flow     flow::      the hop's state
//   out pan      96          -1 all left, 0 middle or nothing, 1 all right; all 0 while silent
class BandPan final : public Operator {
public:
    enum Input { kBins, kLeft, kRight, kWindow, kFlow, kInputs };
    enum Output { kPan, kOutputs };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int n = in[kBins];
        if (n < DetailPoints::kLeastSize || !DetailPoints::fit(format, n / 2 + 1) || !widthsAre(in, {n, n, n, n, flow::kWidth})) return false;
        out[kPan] = SoundDetail::kPoints;
        points_.configure(spectrumOf(format, n / 2 + 1));
        if (!sideFft_ || sideFft_->size() != n) sideFft_.emplace(n);
        side_.assign(static_cast<size_t>(n), 0.0f);
        return true;
    }

    void reset() override {}

    // From the mono bins M = (L + R) / 2 and the side's S = (L - R) / 2: |R|^2 - |L|^2 is -4 Re(M S*), and the two powers
    // add up to 2 (|M|^2 + |S|^2), so one more transform gives both sides of every bin.
    void step(const Hop&, In in, Out outs) override {
        const std::span<float> pan = outs[kPan];
        bool wide = false;
        if (!on(in[kFlow][flow::kSilent])) {
            const float* left = in[kLeft].data();
            const float* right = in[kRight].data();
            const float* window = in[kWindow].data();
            for (size_t i = 0; i < side_.size(); i++) {
                const float s = 0.5f * (left[i] - right[i]);
                wide = wide || s != 0.0f;
                side_[i] = s * window[i];
            }
        }
        if (!wide) {
            std::fill(pan.begin(), pan.end(), 0.0f);
            return;
        }
        const float* side = sideFft_->transform(side_.data());
        const float* mono = in[kBins].data();
        for (size_t i = 0; i < pan.size(); i++) {
            float right = 0.0f;
            float both = 0.0f;
            for (int k = points_.bins[i].from; k < points_.bins[i].to; k++) {
                const float mr = mono[2 * k];
                const float mi = mono[2 * k + 1];
                const float sr = side[2 * k];
                const float si = side[2 * k + 1];
                right -= 2.0f * (mr * sr + mi * si);
                both += mr * mr + mi * mi + sr * sr + si * si;
            }
            pan[i] = both > kNothing ? std::clamp(right / both, -1.0f, 1.0f) : 0.0f;
        }
    }

private:
    // Under this a sum of powers is nothing: -120 dB.
    static constexpr float kNothing = 1.0e-12f;

    DetailPoints points_;
    std::optional<Fft> sideFft_;
    std::vector<float> side_;
};

inline constexpr net::OperatorType kBandPanType{"bandPan", 5, 5, "bins|left|right|window|flow", "pan", {}, net::make<BandPan>};

}  // namespace geode::sound::ops
