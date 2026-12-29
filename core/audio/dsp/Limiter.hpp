#pragma once
#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <vector>

// The library's warnings are not ours to meet (see core/sound/Pffft.cpp).
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wconversion"
#pragma GCC diagnostic ignored "-Wsign-conversion"
#pragma GCC diagnostic ignored "-Wsign-compare"
#include "../../../third_party/signalsmith-dsp/envelopes.h"
#pragma GCC diagnostic pop

#include "audio/dsp/GainRamp.hpp"

namespace geode::audio {

// The chain's last stage: a lookahead peak limiter, so an equalizer, bass or loudness boost that would pass
// full scale turns the level down for a moment instead of clipping. All channels share one gain, so the
// stereo picture does not move.
//
// The gain envelope is Signalsmith Basics' limiter (MIT, include/signalsmith-basics/limiter.h at 369e906e:
// moving minimum, exponential release, box smoothing) on the library's own PeakHold and BoxFilter, fully
// linked. Written against this chain instead of the library's plug-in layer, with three differences:
//
//   - It holds samples back, it does not delay them. A lookahead limiter must see kLookaheadMs ahead; a plain
//     delay would open with that much silence and lose as much at the end. Here process() hands out fewer
//     frames than it took until the lookahead is full, and drain() hands out the rest at the end of the
//     stream. Output frame k is always input frame k, so the sink's frame count, and with it the media
//     position and the playout clock (core/sound/interp/PlayoutClock), need no correction.
//   - While nothing has passed full scale the samples go through untouched, not multiplied by a gain that
//     rounds to about one; a reduction that has recovered to within kUnity ends the same way.
//   - It holds back nothing until the first block that may be too loud (`limit`), and then carries on, with
//     or without `limit`, until the reset: letting go mid-stream would need more room than the block has.
//
// Sample peaks, not true peaks: a converter's overshoot between two samples is not looked for.
// Playback thread only. Allocates in the constructor, never after.
class Limiter {
public:
    static constexpr double kLookaheadMs = 4.0;

    Limiter(int sampleRate, int channels)
        : channels_(static_cast<size_t>(std::max(1, channels))), lookahead_(framesFor(kLookaheadMs, sampleRate)),
          delay_(static_cast<size_t>(lookahead_) * channels_), lead_(lookahead_), peakHold_(lookahead_ + framesFor(kHoldMs, sampleRate)) {
        // Two unequal boxes, the library's split, whose lengths add up to the lookahead: smoother than one,
        // and the gain has fully arrived when the peak it was meant for comes out.
        const int split = static_cast<int>(std::lround(lookahead_ * 0.5822419));
        smooth1_.resize(split + 1);
        smooth2_.resize(lookahead_ - split + 1);
        constexpr double kLn2 = 0.69314718056;
        releaseSlew_ = kLn2 / (kReleaseMs * 0.001 * sampleRate + kLn2);
    }

    int lookaheadFrames() const { return lookahead_; }
    // Frames taken and not handed out yet: what drain() has left to give.
    size_t heldFrames() const { return held_; }
    // Whether samples are being turned down, or recovering from it.
    bool reducing() const { return reducing_; }

    // A seek or a new stream: what is held is dropped. After a drain it is a stream that played out, so the
    // next one starts at the gain the last one ended on; a gapless join is not where the level jumps.
    void reset() {
        if (reducing_ && (drained_ || !engaged_)) {  // not engaged: a second flush before the first sample
            startReducing(released_);
        } else {
            reducing_ = false;
        }
        drained_ = false;
        engaged_ = false;
        held_ = 0;
        lead_ = lookahead_;
        at_ = 0;
    }

    // In place. Returns the frames handed out, from the front of `interleaved`: all of them until `limit` is
    // first set, then lookaheadFrames() fewer in all. Without `limit` no new peak is turned down.
    size_t process(float* interleaved, size_t frames, bool limit) {
        if (!limit && !engaged_) {
            reducing_ = false;
            return frames;
        }
        engaged_ = true;
        size_t out = 0;
        for (size_t i = 0; i < frames; ++i) {
            const float* in = interleaved + i * channels_;
            double target = 1.0;
            if (limit) {
                float peak = 0.0f;
                for (size_t c = 0; c < channels_; ++c) peak = std::max(peak, std::fabs(in[c]));
                if (peak > 1.0f) target = 1.0 / static_cast<double>(peak);
            }
            if (lead_ > 0) ++held_;
            if (step(in, target, interleaved + out * channels_)) ++out;
        }
        return out;
    }

    // The end of the stream: hands out up to `frames` of the frames still held; returns how many.
    size_t drain(float* interleaved, size_t frames) {
        size_t out = 0;
        while (held_ > 0 && out < frames) {
            if (!step(nullptr, 1.0, interleaved + out * channels_)) continue;
            ++out;
            if (--held_ == 0) {
                drained_ = true;
                lead_ = lookahead_;
            }
        }
        return out;
    }

private:
    static constexpr double kHoldMs = 12.0;
    static constexpr double kReleaseMs = 80.0;
    // -100 dB short of full gain counts as full gain: below what 16 bits resolve.
    static constexpr double kUnity = 1.0 - 1e-5;

    // At least two, whatever the rate: a box for each half, and a hold that outlasts the smoothing.
    static int framesFor(double ms, int sampleRate) { return static_cast<int>(std::max<int64_t>(2, msToFrames(ms, sampleRate))); }

    void startReducing(double gain) {
        peakHold_.reset(-gain);
        smooth1_.reset(gain);
        smooth2_.reset(gain);
        released_ = gain;
        unity_ = 0;
        reducing_ = true;
    }

    double envelope(double target) {
        const double held = -peakHold_(-target);
        released_ = std::min(held, released_ + (held - released_) * releaseSlew_);
        if (held == 1.0 && released_ > kUnity) released_ = 1.0;
        // Unity for as long as the boxes remember: the gain is exactly full again, and the envelope can rest.
        unity_ = released_ == 1.0 ? unity_ + 1 : 0;
        const double gain = smooth1_(smooth2_(released_));
        if (unity_ > lookahead_) reducing_ = false;
        return gain;
    }

    // One frame in (null: silence), and the one from lookahead_ frames ago out once there is one. `out` may be `in`.
    bool step(const float* in, double target, float* out) {
        if (target < 1.0 && !reducing_) startReducing(1.0);
        const double gain = reducing_ ? envelope(target) : 1.0;
        float* slot = delay_.data() + static_cast<size_t>(at_) * channels_;
        at_ = at_ + 1 == lookahead_ ? 0 : at_ + 1;
        const bool ready = lead_ == 0;
        if (!ready) --lead_;
        for (size_t c = 0; c < channels_; ++c) {
            const float delayed = slot[c];
            slot[c] = in ? in[c] : 0.0f;
            if (!ready) continue;
            // The clamp only catches the envelope's rounding.
            out[c] = reducing_ ? std::clamp(static_cast<float>(delayed * gain), -1.0f, 1.0f) : delayed;
        }
        return ready;
    }

    size_t channels_;
    int lookahead_;
    std::vector<float> delay_;  // the last lookahead_ frames
    int at_ = 0;                // the oldest of them, where the next one goes
    int lead_;                  // frames still to take before the first one is handed out
    size_t held_ = 0;
    bool engaged_ = false;
    bool drained_ = false;

    signalsmith::envelopes::PeakHold<double> peakHold_;
    signalsmith::envelopes::BoxFilter<double> smooth1_{0};
    signalsmith::envelopes::BoxFilter<double> smooth2_{0};
    double releaseSlew_ = 1.0;
    double released_ = 1.0;
    int unity_ = 0;
    bool reducing_ = false;
};

}  // namespace geode::audio
