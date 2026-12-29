#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>

#include "sound/SoundDetail.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// The points of a SoundDetail over the short spectrum: which of its bins each one hears. SharpBass, Split and BandPan
// all speak of the same ones.
struct DetailPoints {
    float binHz = 0.0f;
    float fineHz = 0.0f;  // a bin of the long FFT
    float topHz = 0.0f;   // where the last point ends: 20 kHz, or half a slower track's rate
    int lastBin = 1;      // the highest a point reads
    // The short FFT's bins of each point: a fine point lies on one, or half way between two.
    std::array<BinRange, SoundDetail::kPoints> bins{};

    // The shortest FFT that has every bin the fine points and the bass gain read.
    static constexpr int kLeastSize = 64;
    static bool fit(const Format& format, int width) { return spectrumFits(format, width) && 2 * (width - 1) >= kLeastSize; }

    void configure(const SpectrumSpec& spec) {
        binHz = spec.binHz();
        fineHz = 0.5f * binHz;
        topHz = std::min(20000.0f, 0.5f * spec.rate);
        lastBin = std::clamp(static_cast<int>(std::ceil(topHz / binHz)), 1, spec.size / 2 - 1);
        for (int i = 0; i < SoundDetail::kFinePoints; i++) {
            const int from = std::max((i + 1) / 2, 1);
            bins[static_cast<size_t>(i)] = {from, std::max((i + 2) / 2, from) + 1};
        }
        for (int i = SoundDetail::kFinePoints; i < SoundDetail::kPoints; i++) {
            BinRange& r = bins[static_cast<size_t>(i)];
            r.from = binOf(edgeHz(i));
            r.to = std::clamp(static_cast<int>(std::ceil(edgeHz(i + 1) / binHz)), r.from + 1, lastBin + 1);
        }
    }
    float edgeHz(int i) const { return SoundDetail::edgeHz(i, fineHz, topHz); }
    int binOf(float hz) const { return std::clamp(static_cast<int>(std::ceil(hz / binHz)), 1, lastBin); }
};

// The spectrum in points, sharp in the bass: SoundDetail's 32 fine points of one bin of the long FFT each, then its 64
// wide ones of an even step of pitch each from the short one. Remembers nothing.
//
//   port         width       meaning
//   in  mag      n/2 + 1     the untilted spectrum
//   in  tilted   n/2 + 1     the tilted spectrum
//   in  longMag  n + 1       the long FFT's magnitudes, not scaled; stale while silent, and not read then
//   in  peak     1           what the frame's spectrum is measured against: SpectrumRow's
//   in  flow     flow::      the hop's state
//   out level    96          the loudest bin of each point, 0..1 against the peak; all 0 while silent
//   out power    96          all the sound in the point, a full-scale sine is 1; all 0 while silent
//   out axis     2           where the points lie: SoundDetail's fineHz and topHz, for its edgeHz()
class SharpBass final : public Operator {
public:
    enum Input { kMag, kTilted, kLongMag, kPeak, kFlow, kInputs };
    enum Output { kLevel, kPower, kAxis, kOutputs };
    enum AxisChannel { kFineHz, kTopHz, kAxisWidth };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kMag];
        if (!DetailPoints::fit(format, width) || !widthsAre(in, {width, width, 2 * (width - 1) + 1, 1, flow::kWidth})) return false;
        out[kLevel] = SoundDetail::kPoints;
        out[kPower] = SoundDetail::kPoints;
        out[kAxis] = kAxisWidth;
        const SpectrumSpec spec = spectrumOf(format, width);
        points_.configure(spec);
        fineScale_ = 2.0f / static_cast<float>(spec.size);
        const auto tiltAt = [](float hz) { return -0.02f * std::log(1.0f - std::min(hz, kTiltTop * 511.0f / 512.0f) / kTiltTop); };
        for (int i = 0; i < SoundDetail::kFinePoints; i++) {
            fineTilt_[static_cast<size_t>(i)] = tiltAt(static_cast<float>(i + 1) * points_.fineHz);
        }
        for (int i = 0; i < SoundDetail::kWidePoints; i++) {
            const float lo = points_.edgeHz(SoundDetail::kFinePoints + i);
            const float hi = points_.edgeHz(SoundDetail::kFinePoints + i + 1);
            // Bin k covers k - 0.5 to k + 0.5.
            const float a = lo / points_.binHz + 0.5f;
            const float b = hi / points_.binHz + 0.5f;
            Edge& e = wideEdges_[static_cast<size_t>(i)];
            e.from = std::clamp(static_cast<int>(a), 1, points_.lastBin);
            e.to = std::clamp(static_cast<int>(std::ceil(b)) - 1, e.from, points_.lastBin);
            e.first = e.to == e.from ? std::min(b - a, 1.0f) : std::clamp(static_cast<float>(e.from + 1) - a, 0.0f, 1.0f);
            e.last = std::clamp(b - static_cast<float>(e.to), 0.0f, 1.0f);
        }
        return true;
    }

    void reset() override {}

    void step(const Hop&, In in, Out outs) override {
        const std::span<float> level = outs[kLevel];
        const std::span<float> powers = outs[kPower];
        outs[kAxis][kFineHz] = points_.fineHz;
        outs[kAxis][kTopHz] = points_.topHz;
        if (on(in[kFlow][flow::kSilent])) {
            std::fill(level.begin(), level.end(), 0.0f);
            std::fill(powers.begin(), powers.end(), 0.0f);
            return;
        }
        const float* mag = in[kMag].data();
        const float* tilted = in[kTilted].data();
        const float* fine = in[kLongMag].data();
        const float perPeak = 1.0f / std::max(in[kPeak][0], 1.0e-6f);
        const float gain = bassGain(mag, fine);
        for (int i = 0; i < SoundDetail::kFinePoints; i++) {
            const size_t at = static_cast<size_t>(i);
            const float m = fine[i + 1] * fineScale_ * gain;
            level[at] = std::min(m * fineTilt_[at] * perPeak, 1.0f);
            powers[at] = m * m / kHannSpread;
        }
        for (int i = 0; i < SoundDetail::kWidePoints; i++) {
            const size_t at = static_cast<size_t>(SoundDetail::kFinePoints + i);
            const BinRange& r = points_.bins[at];
            float loudest = 0.0f;
            for (int k = r.from; k < r.to; k++) loudest = std::max(loudest, tilted[k]);
            level[at] = std::min(loudest * perPeak, 1.0f);
            const Edge& e = wideEdges_[static_cast<size_t>(i)];
            float power = e.first * mag[e.from] * mag[e.from];
            for (int k = e.from + 1; k < e.to; k++) power += mag[k] * mag[k];
            if (e.to > e.from) power += e.last * mag[e.to] * mag[e.to];
            powers[at] = power / kHannSpread;
        }
    }

private:
    struct Edge {
        int from;
        int to;       // inclusive
        float first;  // the share of each end bin inside; first alone when they are one bin
        float last;
    };

    static constexpr float kTiltTop = 22050.0f;
    // A sine through a Hann window spreads over bins whose powers add up to this times its peak's.
    static constexpr float kHannSpread = 1.5f;
    // Under this a sum of powers is nothing: -120 dB.
    static constexpr float kNothing = 1.0e-12f;
    // The bass the two FFTs are weighed against each other over (bassGain), in long bins: past the last fine point,
    // then less and less, so that a tone near the end counts the same in both however wide each smears it.
    static constexpr int kBassFull = SoundDetail::kFinePoints + 2;
    static constexpr int kBassEnd = kBassFull + 14;
    static_assert(kBassEnd + 8 <= DetailPoints::kLeastSize);
    static constexpr float bassWeight(int bin) {
        return bin <= kBassFull ? 1.0f : static_cast<float>(kBassEnd - bin) / static_cast<float>(kBassEnd - kBassFull);
    }
    // What is left of a loud tone past the bass is -30 dB of it at the most: not to be weighed.
    static constexpr float kBassSmear = 1.0e-3f;
    // At a hit's first hop the short FFT hears up to this times the long one's power.
    static constexpr float kMostGain = 64.0f;

    // The long FFT says where in the bass the sound is, and the short one how much of it there is now: by itself the
    // long one hears every kick 20 to 30 ms late. A steady sound has the same power in both, and this is 1.
    float bassGain(const float* mag, const float* fine) const {
        float now = 0.0f;
        float over = 0.0f;
        float near = 0.0f;
        for (int bin = 1; bin < kBassEnd; bin++) {
            const float m = fine[bin] * fineScale_;
            over += bassWeight(bin) * m * m;
        }
        for (int bin = 2; bin <= kBassEnd + 8; bin += 2) {
            const float p = mag[bin / 2] * mag[bin / 2];
            if (bin < kBassEnd) now += bassWeight(bin) * p;
            near += p;
        }
        const float smear = kBassSmear * near + kNothing;
        return std::sqrt(std::min((now + smear) / (over + smear), kMostGain));
    }

    DetailPoints points_;
    float fineScale_ = 0.0f;  // a full-scale sine's bin reads 1
    std::array<Edge, SoundDetail::kWidePoints> wideEdges_{};
    std::array<float, SoundDetail::kFinePoints> fineTilt_{};
};

inline constexpr net::OperatorType kSharpBassType{
    "sharpBass", 5, 5, "mag|tilted|longMag|peak|flow", "level|power|axis", {}, net::make<SharpBass>};

}  // namespace geode::sound::ops
