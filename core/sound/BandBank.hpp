#pragma once
#include <array>
#include <vector>

#include "sound/BandRows.hpp"
#include "sound/SoundFrame.h"

namespace geode::sound {

// Thirty-two overlapping filters over 40 Hz to 16 kHz, run on every sample of left and right, and what each hop of them
// says: how loud every sub-band is, which part of it rings on and which part just started, and where it sits between
// the two channels (BandRows).
//
//   left, right ─► 32 complex resonators each (four in a row: a gammatone) ─► power L, power R, L·conj(R) per hop
//     power ─► dB under the loudest sub-band of the last while ─► level ─► median of 0.2 s ─► held | sudden
//     all four ─► 0.12 s ─► pan, wide, agree, clear, first
//
// A filter per sample and not a transform: a low sub-band has its true width and a high one still answers within a
// millisecond. The steps are even on the ear's own scale and each filter is 1.25 critical bands wide, so neighbours
// overlap and a gliding tone passes from one to the next without a gap.
class BandBank {
public:
    static constexpr int kSubs = BandRows::kSubs;
    static constexpr int kRanges = GEODE_SOUND_RANGES;

    // `hopSeconds`: the duration of the hop that calls hop(). Allocates; nothing else does.
    void configure(int sampleRateHz, float hopSeconds);
    void process(float l, float r);
    // Closes the hop. `silent`: the gate is closed, so every sub-band reads as nothing.
    void hop(bool silent, BandRows& out);
    void reset();

    static float centreHz(int sub);
    // The row's sum over range `range`, its weights adding up to 1: cos^2 around the middle of its four sub-bands,
    // reaching into both neighbours, so what leaves one range arrives in the next.
    static float overRange(const BandRows::Row& row, int range);

private:
    using Row = BandRows::Row;
    struct Channel {
        std::array<Row, 4> re{};
        std::array<Row, 4> im{};
    };
    // One sample through a channel's four stages; the last stage's output in (re, im).
    void run(Channel& c, float in, Row& re, Row& im) const;
    static float median(float* values, int count);

    Row stepRe_{}, stepIm_{}, gain_{};
    Channel left_, right_;
    // Summed over the hop.
    Row powerL_{}, powerR_{}, crossRe_{}, crossIm_{};
    int samples_ = 0;
    float peak_ = 0.0f;
    // The same, smoothed for the stereo image.
    Row slowL_{}, slowR_{}, slowRe_{}, slowIm_{};
    float imageStep_ = 0.0f;
    float topDb_ = 0.0f;   // what reads as full: the loudest sub-band of the last while
    float topFall_ = 0.0f;  // dB a hop
    // The last kHeldSeconds of level, one run of hops per sub-band.
    std::vector<float> past_, scratch_;
    int pastHops_ = 1;
    int pastAt_ = 0;
};

}  // namespace geode::sound
