#pragma once
#include <array>
#include <cstdint>
#include <vector>

#include "sound/AnalysisSettings.hpp"
#include "sound/DetailRing.hpp"
#include "sound/Fft.hpp"
#include "sound/SoundDetail.hpp"

namespace geode::sound {

// Works out a hop's SoundDetail from what the engine has already computed for it, and keeps the last seconds of them.
// Built by whoever asks for the detail (it allocates), then lent to the engine, whose thread alone calls the rest: nothing
// there allocates, locks or logs.
//
// The drums/notes split is median filtering (D. Fitzgerald, "Harmonic/percussive separation using median filtering",
// DAFx-10, 2010), heard from the past only: a bin that has held for the last nine hops is a note, one whose neighbours
// are as loud as it is a drum, and each bin's power is shared out between the two. It is not a stem separation: a new
// note's start counts as a drum for a few hops, and a drum that rings counts more and more as a note.
class Detailer {
public:
    // Hops the split looks back over, this one included, and bins across; in the bass fewer.
    static constexpr int kSplitHops = 9;
    static constexpr int kSplitBins = 31;
    static constexpr int kSplitBinsLow = 9;

    // `keptHops` in the ring, 0 for none (last() alone).
    Detailer(AnalysisSettings settings, int keptHops);

    // What the engine hands over once its hop is computed. `mag`, `tilted` and `bins` (re, im in turn) are the short FFT's,
    // n/2 + 1 of each; `fine` is the long one's magnitudes, not yet scaled, n + 1 of them.
    struct Hop {
        const float* mag;
        const float* tilted;
        const float* bins;
        const float* fine;
        const float* left;
        const float* right;
        const float* window;
        float peak;   // what the frame's spectrum is measured against
        bool silent;  // the gate is closed: `fine` is stale, and everything reads 0
    };
    void configure(int sampleRateHz);
    // What is needed from the next hop on. The split added in the middle of a song first hears kSplitHops hops, or the
    // song's held notes would all read as a drum hit; `fromStart` (nothing heard yet) has nothing to wait for.
    void need(uint32_t needs, bool fromStart);
    uint32_t needs() const { return needs_; }
    // A start over (a seek, a new source).
    void clear();
    // The index the next hop is published under; later ones count up from it.
    void nextIndex(uint64_t index) { index_ = index; }
    void hop(const Hop& in);

    const SoundDetail& last() const { return out_; }
    const DetailRing* ring() const { return keeps_ ? &ring_ : nullptr; }

private:
    struct Range {
        int from;
        int to;  // exclusive
    };
    struct Edge {
        int from;
        int to;       // inclusive
        float first;  // the share of each end bin inside; first alone when they are one bin
        float last;
    };
    void points(const Hop& in);
    float bassGain(const Hop& in) const;
    void split(const Hop& in);
    void heldMedian();
    template <int Width>
    void broadMedian(const float* mag, int from, int to);
    void pan(const Hop& in);

    const int n_;
    const int bins_;
    const float fineScale_;  // a full-scale sine's bin reads 1
    const float hopSamples_;
    const bool keeps_;
    DetailRing ring_;
    Fft sideFft_;
    int lastBin_ = 1;  // the highest a point reads
    float binHz_ = 0.0f;
    float hopSeconds_ = 0.0f;
    int splitLow_ = 1;  // where the wider median begins
    int splitFrom_ = 0;
    int splitTo_ = 0;
    // The short FFT's bins of each point: a fine point lies on one, or half way between two.
    std::array<Range, SoundDetail::kPoints> pointBins_{};
    std::array<Edge, SoundDetail::kWidePoints> wideEdges_{};
    std::array<float, SoundDetail::kFinePoints> fineTilt_{};

    uint32_t needs_ = 0;
    uint64_t index_ = 0;
    int splitWait_ = 0;
    int pastAt_ = 0;
    float splitPeak_ = 0.0f;
    std::vector<float> past_;   // kSplitHops rows of magnitudes
    std::vector<float> held_;   // each bin's median over them
    std::vector<float> broad_;  // and over its neighbours
    std::vector<float> drum_;   // each bin's drum share
    std::vector<float> side_;
    SoundDetail out_{};
};

}  // namespace geode::sound
