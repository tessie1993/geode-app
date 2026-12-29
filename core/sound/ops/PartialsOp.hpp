#pragma once
#include <algorithm>
#include <vector>

#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Partials.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// Partials as an operator: the single tones that sound, each in a slot of its own from its birth until it has faded.
//
//   port          width       meaning
//   in  longMag   n + 1       the long spectrum as the FFT leaves it, |X| of 2n Hann-windowed samples, unscaled. Stale
//                             while the gate is closed, so not read then
//   in  flow      flow::      kSilent and kNewSong are read
//   out hz        16          the slot's frequency, 50..5000; 0 when empty
//   out pitch     16          the same as a MIDI note; 0 when empty
//   out level     16          0..1 against the loudest tone of the last seconds
//   out age       16          seconds since its birth
//   out active    16          1 while the slot holds a tone, sounding or fading
//   out birth     16          1 on the one hop a tone takes the slot
//   out summary   2           Summary: how many tones sound now, 0..16, and the share of the power on them, 0..1
//
// A new song: only the loudness the tones are measured against starts over (Partials::newSong). A tone belongs to the
// sound, not the song: it ends by itself within 0.12 s, and cut off it would pop out and be born again.
class PartialsOp final : public Operator {
public:
    enum Input { kLongMag, kFlow, kInputs };
    enum Output { kHz, kPitch, kLevel, kAge, kActive, kBirth, kSummary, kOutputs };
    enum Summary { kCount, kTonalness, kSummaryWidth };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kLongMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        const SpectrumSpec spec = spectrumOf(format, width);
        partials_.configure(spec);
        scale_ = 4.0f / static_cast<float>(spec.size);
        mag_.assign(static_cast<size_t>(width), 0.0f);
        std::fill(out.begin(), out.end(), static_cast<int>(Partials::kSlots));
        out[kSummary] = kSummaryWidth;
        return true;
    }

    void reset() override { partials_.reset(); }
    // For a boundary between two hops; on one, flow::kNewSong says it.
    void newSong() { partials_.newSong(); }

    void step(const Hop&, In in, Out outs) override {
        const bool silent = on(in[kFlow][flow::kSilent]);
        if (on(in[kFlow][flow::kNewSong])) newSong();
        if (!silent) std::transform(in[kLongMag].begin(), in[kLongMag].end(), mag_.begin(), [this](float m) { return m * scale_; });
        Partials::Out now;
        partials_.step(mag_.data(), silent, now);
        std::copy(now.hz.begin(), now.hz.end(), outs[kHz].begin());
        std::copy(now.pitch.begin(), now.pitch.end(), outs[kPitch].begin());
        std::copy(now.level.begin(), now.level.end(), outs[kLevel].begin());
        std::copy(now.age.begin(), now.age.end(), outs[kAge].begin());
        for (size_t s = 0; s < now.active.size(); s++) {
            outs[kActive][s] = now.active[s] ? 1.0f : 0.0f;
            outs[kBirth][s] = now.birth[s] ? 1.0f : 0.0f;
        }
        outs[kSummary][kCount] = static_cast<float>(now.count);
        outs[kSummary][kTonalness] = now.tonalness;
    }

private:
    Partials partials_;
    std::vector<float> mag_;  // the long spectrum, a full-scale sine reading 1
    float scale_ = 1.0f;
};

inline constexpr net::OperatorType kPartialsType{
    "partials", 2, 2, "longMag|flow", "hz|pitch|level|age|active|birth|summary", {}, net::make<PartialsOp>};

}  // namespace geode::sound::ops
