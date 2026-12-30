#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstring>
#include <vector>

#include "sound/SoundDetail.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"
#include "sound/ops/SharpBass.hpp"

namespace geode::sound::ops {

// Drums against held notes, by median filtering (D. Fitzgerald, "Harmonic/percussive separation using median filtering",
// DAFx-10, 2010), heard from the past only: a bin that has held for the last nine hops is a note, one whose neighbours
// are as loud as it is a drum, and each bin's power is shared out between the two. It is not a stem separation: a new
// note's start counts as a drum for a few hops, and a drum that rings counts more and more as a note.
//
//   port         width       meaning
//   in  mag      n/2 + 1     the untilted spectrum
//   in  flow     flow::      the hop's state
//   out drums    1           the hop's loudness that is drums, 0..1 against the loudest hop of the last seconds
//   out notes    1           and that is held notes; their squares add up to the whole's
//   out drum     96          the share of each SoundDetail point's power that is drums, 0..1
//   out has      1           1 when this hop is answered, 0 while waiting (SoundDetail::has's kDetailSplit)
// The first three are 0 while silent and while waiting.
//
//   setting      default     meaning
//   fromStart    0           1: the operator is there from the song's first hop, and answers from its first step on.
//                            0: it is added in the middle of a song. After configure() and after reset() it first hears
//                            kSplitHops hops and answers on the last of them, or the song's held notes would all read
//                            as a drum hit.
// A reset() keeps the setting. When the song itself starts over (a seek) there is nothing to wait for: configure() again
// with fromStart 1, which on the same widths allocates nothing.
class Split final : public Operator {
public:
    enum Input { kMag, kFlow, kInputs };
    enum Output { kDrums, kNotes, kDrum, kHas, kOutputs };
    enum Setting { kFromStart, kSettings };

    // Hops the split looks back over, this one included, and bins across; in the bass fewer.
    static constexpr int kSplitHops = 9;
    static constexpr int kSplitBins = 31;
    static constexpr int kSplitBinsLow = 9;

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || (!settings.empty() && settings.size() != kSettings)) return false;
        const int width = in[kMag];
        if (!DetailPoints::fit(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        out[kDrums] = 1;
        out[kNotes] = 1;
        out[kDrum] = SoundDetail::kPoints;
        out[kHas] = 1;
        fromStart_ = !settings.empty() && on(settings[kFromStart]);
        points_.configure(spectrumOf(format, width));
        splitFrom_ = points_.binOf(kSplitLowHz);
        splitTo_ = points_.binOf(kSplitHighHz);
        splitLow_ = points_.binOf(kSplitNarrowHz);
        bins_ = width;
        past_.resize(static_cast<size_t>(kSplitHops * bins_));
        held_.assign(static_cast<size_t>(bins_), 0.0f);
        broad_.assign(static_cast<size_t>(bins_), 0.0f);
        drum_.assign(static_cast<size_t>(bins_), 0.0f);
        reset();
        return true;
    }

    void reset() override {
        std::fill(past_.begin(), past_.end(), 0.0f);
        pastAt_ = 0;
        splitPeak_ = 0.0f;
        splitWait_ = fromStart_ ? 0 : kSplitHops;
    }

    void step(const Hop& hop, In in, Out outs) override {
        const float* mag = in[kMag].data();
        const std::span<float> share = outs[kDrum];
        std::memcpy(past_.data() + static_cast<size_t>(pastAt_ * bins_), mag, static_cast<size_t>(bins_) * sizeof(float));
        pastAt_ = (pastAt_ + 1) % kSplitHops;
        if (splitWait_ > 0) splitWait_--;
        outs[kHas][0] = splitWait_ > 0 ? 0.0f : 1.0f;
        if (on(in[kFlow][flow::kSilent]) || splitWait_ > 0) {
            outs[kDrums][0] = 0.0f;
            outs[kNotes][0] = 0.0f;
            std::fill(share.begin(), share.end(), 0.0f);
            return;
        }
        heldMedian();
        broadMedian<kSplitBinsLow>(mag, 0, splitLow_);
        broadMedian<kSplitBins>(mag, splitLow_, points_.lastBin + 1);
        for (size_t k = 0; k <= static_cast<size_t>(points_.lastBin); k++) {
            const float held = held_[k] * held_[k];
            const float broad = broad_[k] * broad_[k];
            drum_[k] = broad / (broad + held + kNothing);
        }
        // Power times frequency: every octave counts the same.
        float drums = 0.0f;
        float notes = 0.0f;
        for (int k = splitFrom_; k <= splitTo_; k++) {
            const float p = mag[k] * mag[k] * static_cast<float>(k);
            drums += p * drum_[static_cast<size_t>(k)];
            notes += p * (1.0f - drum_[static_cast<size_t>(k)]);
        }
        splitPeak_ = std::max({std::sqrt(drums + notes), splitPeak_ * std::exp(-hop.seconds * kLn2 / kPeakHalfLife), 1.0e-6f});
        outs[kDrums][0] = std::min(std::sqrt(drums) / splitPeak_, 1.0f);
        outs[kNotes][0] = std::min(std::sqrt(notes) / splitPeak_, 1.0f);
        pointShares(mag, share);
    }

private:
    static constexpr float kSplitLowHz = 30.0f;
    static constexpr float kSplitHighHz = 16000.0f;
    // Under this a kick is a hump of a few bins, and only close neighbours tell it from a bass note's single peak.
    static constexpr float kSplitNarrowHz = 250.0f;
    static constexpr float kPeakHalfLife = 2.0f;  // as the frame's spectrum's
    static constexpr float kLn2 = 0.69314718f;
    // Under this a sum of powers is nothing: -120 dB.
    static constexpr float kNothing = 1.0e-12f;

    void pointShares(const float* mag, std::span<float> share) const {
        for (size_t i = 0; i < share.size(); i++) {
            float drums = 0.0f;
            float all = kNothing;
            for (int k = points_.bins[i].from; k < points_.bins[i].to; k++) {
                const float p = mag[k] * mag[k];
                drums += p * drum_[static_cast<size_t>(k)];
                all += p;
            }
            share[i] = drums / all;
        }
    }

    static void sortPair(float* a, float* b, int count) {
        for (int i = 0; i < count; i++) {
            const float lo = std::min(a[i], b[i]);
            b[i] = std::max(a[i], b[i]);
            a[i] = lo;
        }
    }

    // The median of each bin's last kSplitHops magnitudes, by a sorting network over blocks of bins, so the compiler works
    // on four or more at once (the exchanges are Paeth's for nine, "Median finding on a 3x3 grid", Graphics Gems, 1990).
    void heldMedian() {
        static_assert(kSplitHops == 9, "the network is for nine");
        constexpr int kPairs[][2] = {{1, 2}, {4, 5}, {7, 8}, {0, 1}, {3, 4}, {6, 7}, {1, 2}, {4, 5}, {7, 8}, {0, 3},
                                     {5, 8}, {4, 7}, {3, 6}, {1, 4}, {2, 5}, {4, 7}, {4, 2}, {6, 4}, {4, 2}};
        constexpr int kBlock = 64;
        float rows[kSplitHops][kBlock];
        for (int from = 0; from <= points_.lastBin; from += kBlock) {
            const int count = std::min(kBlock, bins_ - from);
            for (int h = 0; h < kSplitHops; h++) {
                std::memcpy(rows[h], past_.data() + static_cast<size_t>(h * bins_ + from), static_cast<size_t>(count) * sizeof(float));
            }
            for (const auto& pair : kPairs) sortPair(rows[pair[0]], rows[pair[1]], count);
            std::memcpy(held_.data() + from, rows[4], static_cast<size_t>(count) * sizeof(float));
        }
    }

    // The median of `Width` bins around each of [from, to), mirrored at both ends of the spectrum: a sorted window moved on
    // a bin at a time.
    template <int Width>
    void broadMedian(const float* mag, int from, int to) {
        constexpr int kReach = Width / 2;
        const int last = bins_ - 1;
        const auto at = [&](int k) { return mag[k < 0 ? -k : k > last ? 2 * last - k : k]; };
        std::array<float, Width> window;
        for (int i = 0; i < Width; i++) window[static_cast<size_t>(i)] = at(from + i - kReach);
        std::sort(window.begin(), window.end());
        for (int k = from; k < to; k++) {
            broad_[static_cast<size_t>(k)] = window[kReach];
            const float out = at(k - kReach);
            const float in = at(k + 1 + kReach);
            size_t i = 0;
            while (i + 1 < window.size() && window[i] < out) i++;
            for (; i + 1 < window.size() && window[i + 1] < in; i++) window[i] = window[i + 1];
            for (; i > 0 && window[i - 1] > in; i--) window[i] = window[i - 1];
            window[i] = in;
        }
    }

    DetailPoints points_;
    bool fromStart_ = false;
    int bins_ = 0;
    int splitLow_ = 1;  // where the wider median begins
    int splitFrom_ = 0;
    int splitTo_ = 0;
    int splitWait_ = 0;
    int pastAt_ = 0;
    float splitPeak_ = 0.0f;
    std::vector<float> past_;   // kSplitHops rows of magnitudes
    std::vector<float> held_;   // each bin's median over them
    std::vector<float> broad_;  // and over its neighbours
    std::vector<float> drum_;   // each bin's drum share
};

inline constexpr net::SettingInfo kSplitSettings[] = {net::flag("fromStart", false)};
inline constexpr net::OperatorType kSplitType{"split", 2, 2, "mag|flow", "drums|notes|drum|has", kSplitSettings, net::make<Split>};

}  // namespace geode::sound::ops
