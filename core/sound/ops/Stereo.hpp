#pragma once
#include <algorithm>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// The stereo image over the window. Both channels hold while silent.
//
//   port         width       meaning
//   in  left     n           the window's samples, oldest first, before the Hann window
//   in  right    n
//   in  flow     flow::      the hop's state
//   out stereo   Channel     stereoWidth 0..1, the side's share of the energy (0 = mono); stereoPan -1 left .. 1 right
class Stereo final : public Operator {
public:
    enum Input { kLeft, kRight, kFlow, kInputs };
    enum Output { kStereo, kOutputs };
    enum Channel { kStereoWidth, kStereoPan, kWidth };

    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int n = in[kLeft];
        if (n < 1 || !widthsAre(in, {n, n, flow::kWidth})) return false;
        out[kStereo] = kWidth;
        n_ = n;
        reset();
        return true;
    }

    void reset() override {
        width_ = 0.0f;
        pan_ = 0.0f;
    }

    void step(const Hop& hop, In in, Out outs) override {
        const float dt = hop.seconds;
        const std::span<const float> left = in[kLeft];
        const std::span<const float> right = in[kRight];
        if (!on(in[kFlow][flow::kSilent])) {
            double eL = 0.0;
            double eR = 0.0;
            double eMid = 0.0;
            double eSide = 0.0;
            for (int i = 0; i < n_; i++) {
                const double l = left[i];
                const double r = right[i];
                eL += l * l;
                eR += r * r;
                eMid += 0.25 * (l + r) * (l + r);
                eSide += 0.25 * (l - r) * (l - r);
            }
            width_ = follow(width_, eMid + eSide > 0.0 ? static_cast<float>(eSide / (eMid + eSide)) : 0.0f, 0.1f, dt);
            pan_ = follow(pan_, eL + eR > 0.0 ? static_cast<float>((eR - eL) / (eL + eR)) : 0.0f, 0.1f, dt);
        }
        outs[kStereo][kStereoWidth] = clamp01(width_);
        outs[kStereo][kStereoPan] = std::clamp(pan_, -1.0f, 1.0f);
    }

private:
    int n_ = 0;
    float width_ = 0.0f;
    float pan_ = 0.0f;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kStereoType{
    "stereo", Stereo::kInputs, Stereo::kInputs, "left|right|flow", "stereo", {}, net::make<Stereo>, nullptr, nullptr,
    "stereoWidth|stereoPan"};

}  // namespace geode::sound::ops
