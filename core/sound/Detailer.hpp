#pragma once
#include <array>
#include <cstdint>
#include <vector>

#include "sound/AnalysisSettings.hpp"
#include "sound/DetailRing.hpp"
#include "sound/Fft.hpp"
#include "sound/SoundDetail.hpp"
#include "sound/network/Network.hpp"
#include "sound/ops/BandPan.hpp"
#include "sound/ops/SharpBass.hpp"
#include "sound/ops/Split.hpp"

namespace geode::sound {

// Works out a hop's SoundDetail from what the engine has already computed for it, and keeps the last seconds of them.
// Built by whoever asks for the detail (it allocates), then lent to the engine, whose thread alone calls the rest: nothing
// there locks or logs, and nothing but configure() at another rate allocates.
//
// The drums/notes split is median filtering (D. Fitzgerald, "Harmonic/percussive separation using median filtering",
// DAFx-10, 2010), heard from the past only: a bin that has held for the last nine hops is a note, one whose neighbours
// are as loud as it is a drum, and each bin's power is shared out between the two. It is not a stem separation: a new
// note's start counts as a drum for a few hops, and a drum that rings counts more and more as a note.
class Detailer {
public:
    // Hops the split looks back over, this one included, and bins across; in the bass fewer.
    static constexpr int kSplitHops = ops::Split::kSplitHops;
    static constexpr int kSplitBins = ops::Split::kSplitBins;
    static constexpr int kSplitBinsLow = ops::Split::kSplitBinsLow;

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
        bool newSong = false;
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
    void splitFrom(bool start);
    void hearMusic(const Hop& in, const net::Hop& hop);

    const int n_;
    const float hopSamples_;
    const bool keeps_;
    DetailRing ring_;
    ops::SharpBass points_;
    ops::Split split_;
    ops::BandPan pan_;
    // The music network, and the buffers it is wired to: the engine's own come and go with the engine.
    std::vector<float> mag_;
    std::vector<float> fine_;
    std::array<float, ops::flow::kWidth> flow_{};
    net::Network music_;
    ops::Format format_;
    uint32_t needs_ = 0;
    uint64_t index_ = 0;
    SoundDetail out_{};
};

}  // namespace geode::sound
