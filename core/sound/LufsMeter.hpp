#pragma once
#include <algorithm>
#include <cmath>
#include <vector>

// The sound engine's absolute loudness: ITU-R BS.1770 K-weighting on each channel at the engine's own
// rate, left² + right² summed, momentary (400 ms) and short-term (3 s) windows as running sums. Nothing here is relative to the song: -60 LUFS reads 0 and
// 0 LUFS reads 1 on every track, so an ambient pad and a mastered dance track read as the different loudnesses they
// are. The K-weighting constants are the export meter's (core/audio/dsp/Loudness.cpp).
//
// The windows are summed per analysis hop (a sample count, sound/AnalysisSettings), not per sample: each is the
// nearest whole number of hops of the hop's true duration (38 hops are 405 ms and 281 are 3.00 s at 512 samples
// and 48 kHz; 34 are 395 ms at 44.1 kHz), and the numbers depend on the samples alone, never on the frame rate.
//
// The one silence gate lives here too, so every detector reads one flag: it opens when the
// momentary loudness reaches -55 LUFS, closes after 250 ms under -60 LUFS, and starts closed.
namespace geode::sound {

class LufsMeter {
public:
    static constexpr double kFloorLufs = -60.0;     // maps to 0
    static constexpr double kGateOpenLufs = -55.0;
    static constexpr double kGateCloseLufs = -60.0;
    static constexpr double kGateCloseSeconds = 0.25;
    static constexpr double kMomentarySeconds = 0.4;
    static constexpr double kShortTermSeconds = 3.0;
    static constexpr double kMaxLu = 8.0;           // the trend's full scale: M above S by this much reads 1

    void configure(int sampleRateHz, int hopSamples) {
        rate_ = std::max(8000, sampleRateHz);
        hopSamples_ = std::max(1, hopSamples);
        hopSeconds_ = static_cast<double>(hopSamples_) / rate_;
        const int m = std::max(1, static_cast<int>(std::lround(kMomentarySeconds / hopSeconds_)));
        const int s = std::max(m, static_cast<int>(std::lround(kShortTermSeconds / hopSeconds_)));
        ring_.assign(static_cast<size_t>(s), 0.0);
        momentaryHops_ = m;
        closeHops_ = std::max(1, static_cast<int>(std::lround(kGateCloseSeconds / hopSeconds_)));
        shelf_ = shelf(rate_);
        highPass_ = highPass(rate_);
        reset();
    }

    void reset() {
        std::fill(ring_.begin(), ring_.end(), 0.0);
        head_ = 0;
        filled_ = 0;
        sumM_ = 0.0;
        sumS_ = 0.0;
        hopSum_ = 0.0;
        for (auto& c : state_) c = ChannelState{};
        momentary_ = kSilence;
        shortTerm_ = kSilence;
        hop_ = kSilence;
        open_ = false;
        belowHops_ = 0;
    }

    // One stereo sample, in -1..1 (or whatever the trim made of it).
    void process(float l, float r) {
        const double wl = weigh(state_[0], l);
        const double wr = weigh(state_[1], r);
        hopSum_ += wl * wl + wr * wr;
    }

    // Closes the hop: its mean square joins both windows, the gate steps.
    void hop() {
        const double ms = hopSum_ / hopSamples_;
        hopSum_ = 0.0;
        hop_ = lufs(ms);
        const size_t n = ring_.size();
        const size_t tail = (head_ + n - static_cast<size_t>(momentaryHops_)) % n;  // leaves the momentary window
        if (filled_ >= momentaryHops_) sumM_ -= ring_[tail];
        if (filled_ >= static_cast<int>(n)) sumS_ -= ring_[head_];  // the oldest leaves the short-term window
        ring_[head_] = ms;
        sumM_ += ms;
        sumS_ += ms;
        head_ = (head_ + 1) % n;
        filled_ = std::min(filled_ + 1, static_cast<int>(n));
        // Windows still filling read over the hops they have, so a track's first notes already measure.
        momentary_ = lufs(std::max(0.0, sumM_) / std::min(filled_, momentaryHops_));
        shortTerm_ = lufs(std::max(0.0, sumS_) / filled_);
        if (!open_) {
            if (momentary_ >= kGateOpenLufs) {
                open_ = true;
                belowHops_ = 0;
            }
        } else {
            belowHops_ = momentary_ < kGateCloseLufs ? belowHops_ + 1 : 0;
            if (belowHops_ >= closeHops_) open_ = false;
        }
    }

    double momentaryLufs() const { return momentary_; }
    // The hop being summed so far, as a mean square over the whole hop: what it reads if nothing more comes.
    double partialHopMeanSquare() const { return hopSum_ / hopSamples_; }
    // Holds the hop being summed to at most `meanSquare` over the whole hop (0: no limit), before hop() closes it.
    void limitHop(double meanSquare) {
        if (meanSquare > 0.0) hopSum_ = std::min(hopSum_, meanSquare * hopSamples_);
    }
    // The mean square a loudness reads as.
    static double meanSquare(double lufs) { return std::pow(10.0, (lufs - kOffset) / 10.0); }
    // The last hop's own loudness, its mean square alone (about 10 ms): what a floor tracker follows.
    double hopLufs() const { return hop_; }
    // The mean of the newest `hops` hops (at most the window's), LUFS: a window shorter than the momentary one.
    double recentLufs(int hops) const {
        const size_t n = ring_.size();
        const int count = std::min({filled_, hops, static_cast<int>(n)});
        if (count <= 0) return kSilence;
        double sum = 0.0;
        for (int i = 0; i < count; i++) sum += ring_[(head_ + n - 1 - static_cast<size_t>(i)) % n];
        return lufs(sum / count);
    }
    // How far the loudest stretch of `blockHops` hops in the momentary window is over the quietest, dB: a steady noise
    // or a held chord spreads a few dB at most, music with any attack in it far more. A stretch of some 40 ms averages
    // out a chord's beating (its notes 50 Hz or more apart), which hop by hop reads as attacks. Whole stretches only,
    // newest first; 0 before the first.
    double momentarySpreadDb(int blockHops = 1) const {
        const size_t n = ring_.size();
        const int block = std::max(1, blockHops);
        const int blocks = std::min(filled_, momentaryHops_) / block;
        if (blocks == 0) return 0.0;
        double lo = 0.0;
        double hi = 0.0;
        for (int b = 0; b < blocks; b++) {
            double ms = 0.0;
            for (int i = b * block; i < (b + 1) * block; i++) ms += ring_[(head_ + n - 1 - static_cast<size_t>(i)) % n];
            lo = b == 0 ? ms : std::min(lo, ms);
            hi = b == 0 ? ms : std::max(hi, ms);
        }
        return 10.0 * std::log10(std::max(hi, 1e-12) / std::max(lo, 1e-12));
    }
    double shortTermLufs() const { return shortTerm_; }
    // -60..0 LUFS onto 0..1, absolute.
    static float unit(double lufs) { return static_cast<float>(std::clamp((lufs - kFloorLufs) / -kFloorLufs, 0.0, 1.0)); }
    float momentary() const { return unit(momentary_); }
    float shortTerm() const { return unit(shortTerm_); }
    // The trend: how far the momentary loudness is above the short-term one, 0..8 LU onto 0..1.
    float trend() const { return static_cast<float>(std::clamp(momentary_ - shortTerm_, 0.0, kMaxLu) / kMaxLu); }
    bool open() const { return open_; }

private:
    static constexpr double kSilence = -120.0;
    static constexpr double kPi = 3.141592653589793;
    static constexpr double kOffset = -0.691;

    struct Biquad {
        double b0 = 1, b1 = 0, b2 = 0, a1 = 0, a2 = 0;
    };
    struct ChannelState {
        double s[4]{};  // shelf: x1 x2 y1 y2
        double h[4]{};  // high-pass
    };

    static double lufs(double ms) { return ms > 1e-12 ? kOffset + 10.0 * std::log10(ms) : kSilence; }

    static double run(const Biquad& q, double* s, double x) {
        const double y = q.b0 * x + q.b1 * s[0] + q.b2 * s[1] - q.a1 * s[2] - q.a2 * s[3];
        s[1] = s[0];
        s[0] = x;
        s[3] = s[2];
        s[2] = y;
        return y;
    }
    double weigh(ChannelState& c, float x) const { return run(highPass_, c.h, run(shelf_, c.s, static_cast<double>(x))); }

    // BS.1770's two stages by bilinear transform, right at any rate (the constants of Loudness.cpp).
    static Biquad shelf(int rate) {
        const double k = std::tan(kPi * 1681.974450955533 / rate);
        const double vh = std::pow(10.0, 3.999843853973347 / 20.0);
        const double vb = std::pow(vh, 0.4996667741545416);
        const double q = 0.7071752369554196;
        const double kk = k * k;
        const double a0 = 1.0 + k / q + kk;
        return {(vh + vb * k / q + kk) / a0, 2.0 * (kk - vh) / a0, (vh - vb * k / q + kk) / a0, 2.0 * (kk - 1.0) / a0,
                (1.0 - k / q + kk) / a0};
    }
    static Biquad highPass(int rate) {
        const double k = std::tan(kPi * 38.13547087602444 / rate);
        const double q = 0.5003270373238773;
        const double kk = k * k;
        const double a0 = 1.0 + k / q + kk;
        return {1.0, -2.0, 1.0, 2.0 * (kk - 1.0) / a0, (1.0 - k / q + kk) / a0};
    }

    // All set by configure().
    int rate_ = 0;
    int hopSamples_ = 1;
    double hopSeconds_ = 0.0;
    int momentaryHops_ = 1;
    int closeHops_ = 1;
    Biquad shelf_{};
    Biquad highPass_{};
    ChannelState state_[2]{};
    std::vector<double> ring_;
    size_t head_ = 0;
    int filled_ = 0;
    double sumM_ = 0.0;
    double sumS_ = 0.0;
    double hopSum_ = 0.0;
    double momentary_ = kSilence;
    double shortTerm_ = kSilence;
    double hop_ = kSilence;
    bool open_ = false;
    int belowHops_ = 0;
};

}  // namespace geode::sound
