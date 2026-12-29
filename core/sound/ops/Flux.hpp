#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

#include "sound/OnsetFlux.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// How much of the spectrum is new, and how much of it is high: two onset functions over 30 Hz–16 kHz, each a
// relative level (1 = typical for this song).
//
//   port         width       meaning
//   in  mag      n/2 + 1     the untilted spectrum
//   in  flow     flow::      the hop's state
//   out flux     1           the rise of each bin over its neighbourhood kFluxLag ago; 1 until there is one
//   out hfc      1           high-frequency content
class Flux final : public Operator {
public:
    enum Input { kMag, kFlow, kInputs };
    enum Output { kFlux, kHfc, kOutputs };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        out[kFlux] = 1;
        out[kHfc] = 1;
        const SpectrumSpec spec = spectrumOf(format, width);
        fluxBins_ = bins(spec, 30, 16000);
        for (int i = 0; i < GEODE_SOUND_SPECTRUM_POINTS; i++) spectrumBins_[i] = spectrumPointBins(spec, i);
        const float hopDt = spec.dt;
        fluxLag_ = std::max(1, static_cast<int>(std::lround(kFluxLag / hopDt)));
        logMag_.assign(static_cast<size_t>(width), 0.0f);
        prevLogMag_.assign(static_cast<size_t>(fluxLag_) * logMag_.size(), 0.0f);
        fluxReach_.resize(logMag_.size());
        for (size_t k = 0; k < fluxReach_.size(); k++) fluxReach_[k] = onsetflux::reachOf(static_cast<int>(k));
        reset();
        return true;
    }

    void reset() override {
        std::fill(prevLogMag_.begin(), prevLogMag_.end(), 0.0f);
        fluxHead_ = 0;
        fluxCount_ = 0;
        flux_.reset();
        hfc_.reset();
    }

    void step(const Hop& hop, In in, Out outs) override {
        const float dt = hop.seconds;
        const bool warm = on(in[kFlow][flow::kWarm]);
        const bool silent = on(in[kFlow][flow::kSilent]);
        const std::span<const float> mag = in[kMag];
        // Flux: how much louder each bin got than its neighbourhood fluxLag_ hops ago (kFluxLag), on a log scale, as a
        // relative level so the mix's loudness divides out. A fixed lag in samples, so onsets mean the same at any rate.
        // The earlier spectrum is kept maximum-filtered along frequency (sound/OnsetFlux), so a note whose pitch only
        // wobbles (vibrato, a slide) does not read as a new start on every wobble.
        const size_t stride = logMag_.size();
        float* now = logMag_.data();
        const float* then = fluxCount_ >= fluxLag_ ? prevLogMag_.data() + static_cast<size_t>(fluxHead_) * stride : nullptr;
        // The log's knee is fixed (kFluxKnee). Flux is a relative level (a rise over its own mean), so what a
        // quiet master loses in log compression it loses in the mean too; a hit's worth is judged absolutely
        // afterwards (flow::kAllowed, the drive), not here.
        //
        // The rise is averaged within each of the 64 log-spaced spectrum bands, then summed over the bands in
        // 30 Hz–16 kHz: summed over raw bins, three quarters of the weight sat above 4 kHz and the onset
        // detector was mostly a hi-hat detector.
        const float knee = kFluxKnee;
        for (int k = fluxBins_.from; k < fluxBins_.to; k++) now[k] = std::log1p(knee * mag[k]);
        float rise = 0.0f;
        if (then) {
            int prevFrom = -1;
            int prevTo = -1;
            for (const BinRange& r : spectrumBins_) {
                const int from = std::max(r.from, fluxBins_.from);
                const int to = std::min(r.to, fluxBins_.to);
                if (from >= to) continue;
                // Low log bands clamp to the same bin: a range the last band already counted is weighted once.
                if (from == prevFrom && to == prevTo) continue;
                prevFrom = from;
                prevTo = to;
                float band = 0.0f;
                for (int k = from; k < to; k++) band += std::max(0.0f, now[k] - then[k]);
                rise += band / static_cast<float>(to - from);
            }
        }
        onsetflux::maxFilter(now, prevLogMag_.data() + static_cast<size_t>(fluxHead_) * stride, fluxBins_.from, fluxBins_.to, fluxReach_.data());
        fluxHead_ = (fluxHead_ + 1) % fluxLag_;
        fluxCount_ = std::min(fluxCount_ + 1, fluxLag_);
        if (then) {
            flux_.step(rise, dt, warm, silent);
            outs[kFlux][0] = flux_.ratio();
        } else {
            outs[kFlux][0] = 1.0f;
        }

        // High-frequency content (Masri): energy weighted by bin, so a cymbal or a click outweighs a held
        // chord of the same loudness.
        double hfc = 0.0;
        for (int k = fluxBins_.from; k < fluxBins_.to; k++) hfc += static_cast<double>(k) * mag[k] * mag[k];
        hfc_.step(static_cast<float>(hfc), dt, warm, silent);
        outs[kHfc][0] = hfc_.ratio();
    }

private:
    // The log of the flux knee sits at a fixed level too (what 1/1500 of a -14 dBFS master reads).
    static constexpr float kFluxKnee = 1500.0f;
    // Flux compares each hop's spectrum against the one this long before, rounded to whole hops of the true length.
    static constexpr float kFluxLag = 1.0f / 30.0f;

    BinRange fluxBins_;  // 30 Hz–16 kHz
    std::array<BinRange, GEODE_SOUND_SPECTRUM_POINTS> spectrumBins_{};
    // The last fluxLag_ hops' log spectra, so flux compares against the one kFluxLag (1/30 s) old.
    std::vector<float> logMag_;      // this hop's, n/2 + 1
    std::vector<float> prevLogMag_;  // fluxLag_ × (n/2 + 1), oldest at fluxHead_, each maximum-filtered (sound/OnsetFlux)
    std::vector<int> fluxReach_;     // per bin, how far that filter reaches either way
    int fluxLag_ = 1;
    int fluxHead_ = 0;
    int fluxCount_ = 0;
    RelativeLevel flux_;
    RelativeLevel hfc_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kFluxType{
    "flux", Flux::kInputs, Flux::kInputs, "mag|flow", "flux|hfc", {}, net::make<Flux>, nullptr, nullptr,
    "flux;hfc"};

}  // namespace geode::sound::ops
