#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <vector>

#include "sound/ops/Spectrum.hpp"

// Kick, snare and hat onsets from the short spectrum: three lanes, each with a continuous curve, a hit and the
// time since it.
//
// A lane's flux is how much its bins rose, on a log scale, over about 21 ms, averaged over the bins and never
// counting a fall (Böck, Krebs & Schedl 2012). A mean over bins asks for a rise across the whole band, which a drum
// makes and a note, lighting a few bins, does not. A held sound makes no flux at all, however loud, so
// a hat under loud strings still shows. Then what the band usually does (the flux's median over the last 0.8 s)
// is taken off, and a hit is a crossing of a fixed threshold that has first fallen below half of it.
//
// Volume. log(1 + gain * magnitude) has a knee: far above it a rise counts by its ratio, far below it hardly
// counts. With a fixed gain, turning the music down slides every bin under the knee (24 dB down, the snare lane
// went deaf). So magnitudes are first divided by the sound's own slow level (seconds), and the knee sits at
// a fixed distance from the music. The distance differs by lane, and that matters as much as the bands:
//   kick   the knee is high, so its flux is nearly linear: only a rise that is big for this music counts, and
//          a bass line's small ripples do not.
//   snare, hat   the knee is low: the noise they add is spread over hundreds of bins, each of them weak.
//
// A snare is body and noise at once, so its flux is the smaller of the two. A kick's click fills both as well: a
// snare candidate that comes with a kick rise too large beside it is the kick's.
//
// A hit is reported one short wait (about 11 ms) after its crossing, as the crossing hop has seen only the
// edge of the attack: how loud the hit was is not in it yet, and neither is all of the kick a snare is judged by.
//
// Tried and left out, as they did not help on real drums: a maximum filter over neighbouring bins (see
// OnsetFlux.hpp; it hides a kick, whose lane is only four bins wide) and a lag of one hop.
//
//   S. Böck, F. Krebs, M. Schedl, "Evaluating the online capabilities of onset detection methods", ISMIR 2012.
namespace geode::sound::ops {

class DrumOnsets {
public:
    enum Lane { kKick = 0, kSnare = 1, kHat = 2, kLanes = 3 };

    static constexpr float kLagSeconds = 0.021f;        // the rise is measured over this
    static constexpr float kMedianSeconds = 0.8f;       // "usual" is the median of this much flux
    static constexpr float kRefractorySeconds = 0.045f;  // between two crossings of one lane
    static constexpr float kMeasureSeconds = 0.011f;    // from the crossing to the report
    static constexpr float kLevelSeconds = 1.5f;        // the slow level: past a gap between hits, soon over a volume change
    static constexpr float kLevelFloor = 1e-3f;         // -60 dBFS RMS: the level never reads lower
    // How far a full reading of secondsSince goes, and what it says before the first hit.
    static constexpr float kLongAgo = 60.0f;
    // Per lane: the gain on magnitude over level (the knee is at its inverse) and the flux that is a hit.
    static constexpr std::array<float, kLanes> kGain = {2.0f, 200.0f, 400.0f};
    static constexpr std::array<float, kLanes> kThreshold = {0.35f, 0.25f, 0.24f};
    // A snare candidate falls when the kick's flux is over this much of its own.
    static constexpr float kKickBleed = 0.5f;

    struct Out {
        // Flux above its recent median, 0 or more. A hit crosses kThreshold; strong ones reach about 1 (kick) to
        // 2 (hat). 0 in silence.
        std::array<float, kLanes> flux{};
        // 0 on hops without a hit; on a hit's hop 0.1..1, higher for a harder one.
        std::array<float, kLanes> hit{};
        // Seconds since the lane's last reported hit, 0 on its hop, up to kLongAgo.
        std::array<float, kLanes> secondsSince{kLongAgo, kLongAgo, kLongAgo};
    };

    void configure(const SpectrumSpec& spec) {
        spec_ = spec;
        const auto hops = [&](float seconds) { return static_cast<int>(std::lround(seconds / spec.dt)); };
        lag_ = std::max(1, hops(kLagSeconds));
        measure_ = std::max(0, hops(kMeasureSeconds));
        window_ = std::max(3, hops(kMedianSeconds));
        int total = 0;
        for (int b = 0; b < kBands; b++) {
            Band& band = bands_[static_cast<size_t>(b)];
            const auto edge = [&](float hz) { return std::clamp(static_cast<int>(std::ceil(hz / spec.binHz())), 1, spec.bins()); };
            band.from = edge(kEdgesHz[static_cast<size_t>(b)][0]);
            band.count = edge(kEdgesHz[static_cast<size_t>(b)][1]) - band.from;
            band.at = total;
            total += band.count;
        }
        stride_ = total;
        past_.assign(static_cast<size_t>(lag_ * stride_), 0.0f);
        ring_.assign(static_cast<size_t>(kLanes * window_), 0.0f);
        sorted_.assign(static_cast<size_t>(kLanes * window_), 0.0f);
        reset();
    }

    void reset() {
        std::fill(past_.begin(), past_.end(), 0.0f);
        std::fill(ring_.begin(), ring_.end(), 0.0f);
        std::fill(sorted_.begin(), sorted_.end(), 0.0f);
        pastHead_ = 0;
        ringHead_ = 0;
        filled_ = 0;
        power_ = 0.0f;
        heard_ = 0.0f;
        lanes_ = {};
    }

    // `mag`: spec.bins() magnitudes, a full-scale sine reading 1. In silence the flux and hits rest at 0, the level
    // holds, and the past goes on being kept, so sound that comes back is compared with what really came before it.
    void step(const float* mag, bool silent, Out& out) {
        const float perLevel = 1.0f / level(mag, silent);
        std::array<float, kBands> rise{};
        for (int b = 0; b < kBands; b++) rise[static_cast<size_t>(b)] = bandRise(b, mag, perLevel);
        pastHead_ = (pastHead_ + 1) % lag_;

        const std::array<float, kLanes> raw = {rise[0], std::min(rise[1], rise[2]), rise[3]};
        for (int l = 0; l < kLanes; l++) {
            const auto i = static_cast<size_t>(l);
            out.flux[i] = std::max(0.0f, raw[i] - median(l, raw[i]));
            if (silent) out.flux[i] = 0.0f;
        }
        ringHead_ = (ringHead_ + 1) % window_;
        filled_ = std::min(filled_ + 1, window_);

        for (int l = 0; l < kLanes; l++) {
            const auto i = static_cast<size_t>(l);
            out.hit[i] = trigger(l, out.flux[i], out.flux[kKick], silent);
            out.secondsSince[i] = lanes_[i].sinceHit;
        }
    }

private:
    static constexpr int kBands = 4;  // kick, snare body, snare noise, hat
    static constexpr std::array<std::array<float, 2>, kBands> kEdgesHz = {
        {{40.0f, 120.0f}, {150.0f, 300.0f}, {2500.0f, 6000.0f}, {7000.0f, 16000.0f}}};
    static constexpr std::array<Lane, kBands> kLaneOf = {kKick, kSnare, kSnare, kHat};

    struct Band {
        int from = 0;   // first bin
        int count = 0;  // bins; 0 when the band is above the spectrum
        int at = 0;     // where the band starts in a kept row
    };
    struct LaneState {
        bool armed = true;
        float sinceCrossing = kLongAgo;
        float sinceHit = kLongAgo;
        int left = 0;       // hops until the crossing being measured is reported; 0: none is
        float peak = 0.0f;  // the largest flux since that crossing
        float kick = 0.0f;  // and the kick lane's
    };

    // The slow RMS level of the whole sound. At first it is the plain mean of what was heard, so the first bars are
    // judged against themselves and not against a guess.
    float level(const float* mag, bool silent) {
        if (!silent) {
            float sum = 0.0f;
            for (int k = 0; k < spec_.bins(); k++) sum += mag[k] * mag[k];
            // A Hann window's spectrum in this scale sums to three times the signal's mean square, at any size.
            const float now = sum / 3.0f;
            heard_ = std::min(kLevelSeconds, heard_ + spec_.dt);
            power_ += spec_.dt / heard_ * (now - power_);
        }
        return std::max(kLevelFloor, std::sqrt(power_));
    }

    // The band's mean rise over the lag, log(1 + g now) - log(1 + g then) where positive; and `now` is kept.
    float bandRise(int b, const float* mag, float perLevel) {
        const Band& band = bands_[static_cast<size_t>(b)];
        if (band.count <= 0) return 0.0f;
        const float g = kGain[kLaneOf[static_cast<size_t>(b)]] * perLevel;
        const float* now = mag + band.from;
        float* then = past_.data() + static_cast<size_t>(pastHead_ * stride_ + band.at);
        float sum = 0.0f;
        for (int k = 0; k < band.count; k++) {
            // One log for the pair, and none for a bin that fell.
            if (now[k] > then[k]) sum += std::log((1.0f + g * now[k]) / (1.0f + g * then[k]));
            then[k] = now[k];
        }
        return sum / static_cast<float>(band.count);
    }

    // The median of the lane's last kMedianSeconds with `value` as the newest, from a copy kept in order.
    float median(int lane, float value) {
        float* ring = ring_.data() + static_cast<size_t>(lane * window_);
        float* sorted = sorted_.data() + static_cast<size_t>(lane * window_);
        int count = filled_;
        if (count == window_) {
            float* gone = std::lower_bound(sorted, sorted + count, ring[ringHead_]);
            std::copy(gone + 1, sorted + count, gone);
            count--;
        }
        float* at = std::upper_bound(sorted, sorted + count, value);
        std::copy_backward(at, sorted + count, sorted + count + 1);
        *at = value;
        ring[ringHead_] = value;
        return sorted[count / 2];
    }

    float trigger(int lane, float flux, float kick, bool silent) {
        const auto i = static_cast<size_t>(lane);
        LaneState& s = lanes_[i];
        s.sinceCrossing = std::min(kLongAgo, s.sinceCrossing + spec_.dt);
        s.sinceHit = std::min(kLongAgo, s.sinceHit + spec_.dt);
        if (silent) {
            s.left = 0;
            s.armed = true;
            return 0.0f;
        }
        if (s.left == 0) {
            if (flux < 0.5f * kThreshold[i]) s.armed = true;
            // Half a hop of grace: a crossing falls on a hop, and the wait is rounded to the nearest one.
            if (!s.armed || flux <= kThreshold[i] || s.sinceCrossing + 0.5f * spec_.dt < kRefractorySeconds) return 0.0f;
            s.armed = false;
            s.sinceCrossing = 0.0f;
            s.left = measure_ + 1;
            s.peak = 0.0f;
            s.kick = 0.0f;
        }
        s.peak = std::max(s.peak, flux);
        s.kick = std::max(s.kick, kick);
        if (--s.left > 0) return 0.0f;
        if (lane == kSnare && s.kick > kKickBleed * s.peak) return 0.0f;
        s.sinceHit = 0.0f;
        // 0.1 at the threshold, 0.55 at twice it, and it never quite saturates, so harder always reads higher.
        return 1.0f - 0.9f * kThreshold[i] / s.peak;
    }

    SpectrumSpec spec_{};
    int lag_ = 1;
    int measure_ = 1;
    int window_ = 3;
    int stride_ = 0;
    std::array<Band, kBands> bands_{};
    std::vector<float> past_;    // the last lag_ hops' magnitudes in the four bands, a row a hop
    std::vector<float> ring_;    // per lane, the last window_ fluxes
    std::vector<float> sorted_;  // the same, each lane's in order
    int pastHead_ = 0;
    int ringHead_ = 0;
    int filled_ = 0;
    float power_ = 0.0f;
    float heard_ = 0.0f;  // seconds of sound behind power_, up to kLevelSeconds
    std::array<LaneState, kLanes> lanes_{};
};

}  // namespace geode::sound::ops
