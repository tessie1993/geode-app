#pragma once
#include <algorithm>
#include <vector>

#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Contrast.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// Contrast as an operator: how clean or rough each octave from 100 Hz up sounds.
//
//   port          width       meaning
//   in  longMag   n + 1       the long spectrum as the FFT leaves it, |X| of 2n Hann-windowed samples, unscaled. Stale
//                             while the gate is closed, so not read then
//   in  flow      flow::      kSilent and kNewSong are read
//   out bands     7           0 noise, rough or dense … 1 clean tones; holds while the octave is empty or all is silent
//   out present   7           1 while the octave sounds, 0 while its value is only held
//   out overall   1           the sounding octaves' mean, louder ones counting more; holds too
//
// A new song: everything starts over. An octave it leaves empty would else show the last song's texture all through.
class ContrastOp final : public Operator {
public:
    enum Input { kLongMag, kFlow, kInputs };
    enum Output { kBands, kPresent, kOverall, kOutputs };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kLongMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        const SpectrumSpec spec = spectrumOf(format, width);
        contrast_.configure(spec);
        scale_ = 4.0f / static_cast<float>(spec.size);
        mag_.assign(static_cast<size_t>(width), 0.0f);
        out[kBands] = out[kPresent] = Contrast::kBands;
        out[kOverall] = 1;
        return true;
    }

    void reset() override { contrast_.reset(); }
    // For a boundary between two hops; on one, flow::kNewSong says it.
    void newSong() { contrast_.reset(); }

    void step(const Hop&, In in, Out outs) override {
        const bool silent = on(in[kFlow][flow::kSilent]);
        if (on(in[kFlow][flow::kNewSong])) newSong();
        if (!silent) std::transform(in[kLongMag].begin(), in[kLongMag].end(), mag_.begin(), [this](float m) { return m * scale_; });
        Contrast::Out now;
        contrast_.step(mag_.data(), silent, now);
        std::copy(now.band.begin(), now.band.end(), outs[kBands].begin());
        std::copy(now.present.begin(), now.present.end(), outs[kPresent].begin());
        outs[kOverall][0] = now.overall;
    }

private:
    Contrast contrast_;
    std::vector<float> mag_;  // the long spectrum, a full-scale sine reading 1
    float scale_ = 1.0f;
};

inline constexpr net::OperatorType kContrastType{"contrast", 2, 2, "longMag|flow", "bands|present|overall", {}, net::make<ContrastOp>};

}  // namespace geode::sound::ops
