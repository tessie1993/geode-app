#pragma once
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstdint>
#include <vector>

#include "sound/Stages.hpp"
#include "sound/ops/Spectrum.hpp"

// Spectral contrast: in each octave, how far the loudest bins stand above the quietest. A few clean notes leave
// deep gaps between their partials; noise, a crash or a wall of distortion fills them. So it tells glassy from
// rough, for bass, middle and highs apart, where a flatness number has one answer for the whole spectrum.
//
//   octave ─► mean dB of its loudest bins (5 %, 2 to 4 of them) - mean dB of the quietest 25 % ─► smooth 75 ms ─► 0..1
//
// Noise has a contrast of its own. Its bins are random, so the loudest stand 6 to 18 dB above the quietest,
// and how far depends on how many bins an octave holds: read raw, the same hiss would be "cleaner" in the highs than
// in the bass, and differ between sample rates. So configure() measures what noise reads in a band of exactly that
// many bins, and that is the band's zero. No audio is needed for it: a Hann window's spectrum of white noise is
// independent complex Gaussians, each bin mixed with its two neighbours at -1/2, so a few thousand made-up bins do.
//
// Feed it the long spectrum (4096). The Hann window smears a pure tone over four bins, and the lowest octave holds
// only four or five bins of the short one: no quiet bins are left to compare with, and a tone reads like noise.
//
// Loudness divides out: every level is compared with others of the same hop. The only absolute floor is
// kSilentPeak. A band whose loudest bins lie 60 dB under the hop's loudest is empty (rounding noise, a codec's
// cut): it has no texture, so it holds its last value rather than showing the noise's.
//
//   D.-N. Jiang, L. Lu, H.-J. Zhang, J.-H. Tao, L.-H. Cai, "Music type classification by spectral contrast
//   feature", ICME 2002.
namespace geode::sound::ops {

class Contrast {
public:
    static constexpr int kBands = 7;           // octaves up from kLowHz: 100, 200, 400 … 6400-12800 Hz
    static constexpr float kLowHz = 100.0f;
    static constexpr float kRest = 0.5f;       // neither clean nor rough: what is read before a band first sounds

    struct Out {
        std::array<float, kBands> band{};     // 0..1: 0 noise, rough or dense; 1 clean tones. Holds in silence and
                                              // while the band is empty; kRest before it has ever sounded
        std::array<float, kBands> present{};  // 1 while the band sounds, 0 while its value is only held
        float overall = kRest;                // 0..1: the sounding bands' mean, louder bands counting more. Holds too
    };

    void configure(const SpectrumSpec& spec) {
        dt_ = spec.dt;
        // The top band ends short of Nyquist, where the converter's filter and not the music shapes the bins.
        const float top = 0.46f * spec.rate;
        int widest = 1;
        for (int b = 0; b < kBands; b++) {
            const float lo = kLowHz * static_cast<float>(1 << b);
            Band& band = bands_[b];
            band.from = std::max(1, static_cast<int>(std::ceil(lo / spec.binHz())));
            band.to = std::min(spec.bins(), static_cast<int>(std::ceil(std::min(2.0f * lo, top) / spec.binHz())));
            // An octave cut to a sliver by a low sample rate, or too narrow to have both loud and quiet bins, is off.
            band.count = std::min(2.0f * lo, top) > 1.3f * lo ? band.to - band.from : 0;
            if (band.count < 4) band.count = 0;
            band.loud = std::clamp(static_cast<int>(std::lround(kLoudShare * static_cast<float>(band.count))), 2, kMostLoud);
            band.quiet = std::max(2, static_cast<int>(std::lround(kQuietShare * static_cast<float>(band.count))));
            if (band.count < band.loud + band.quiet) band.count = 0;
            widest = std::max(widest, band.count);
        }
        std::vector<float> noise(static_cast<size_t>(widest));
        for (Band& band : bands_) band.noiseDb = band.count > 0 ? noiseContrast(band, noise.data()) : 0.0f;
        reset();
    }

    void reset() {
        state_ = {};
        overall_ = kRest;
        overallHeard_ = false;
    }

    void step(const float* mag, bool silent, Out& out) {
        float peak = 0.0f;
        if (!silent) {
            for (const Band& band : bands_) {
                for (int k = band.from; k < band.from + band.count; k++) peak = std::max(peak, mag[k]);
            }
        }
        const bool heard = peak > kSilentPeak;
        float sum = 0.0f;
        float weight = 0.0f;
        for (int b = 0; b < kBands; b++) {
            const Band& band = bands_[b];
            State& s = state_[b];
            float level = -1000.0f;
            float contrast = 0.0f;
            if (heard && band.count > 0) {
                contrast = measure(band, mag + band.from, level);
                level -= db(peak);
            }
            // Two thresholds, so a band at the edge of the floor does not flicker on and off.
            s.present = level > (s.present ? kLeaveDb : kEnterDb);
            if (s.present) {
                s.db = s.heard ? follow(s.db, contrast, kSmooth, dt_) : contrast;
                s.heard = true;
                s.value = clamp01((s.db - band.noiseDb - kNoiseMarginDb) / kCleanDb);
                const float w = level - kLeaveDb;
                sum += w * s.value;
                weight += w;
            }
            out.band[b] = s.value;
            out.present[b] = s.present ? 1.0f : 0.0f;
        }
        if (weight > 0.0f) {
            // Smoothed again: a band joining or leaving the mean must not step it.
            overall_ = overallHeard_ ? follow(overall_, sum / weight, kSmooth, dt_) : sum / weight;
            overallHeard_ = true;
        }
        out.overall = overall_;
    }

private:
    static constexpr float kLoudShare = 0.05f;
    static constexpr int kMostLoud = 4;          // one tone's bins: 5 % of a high octave is 27, and a lone whistle there,
                                                 // averaged with 23 bins of its own gap, would read as noise
    static constexpr float kQuietShare = 0.25f;
    static constexpr float kSmooth = 0.075f;     // seconds
    static constexpr float kNoiseMarginDb = 1.5f;  // what noise still wanders by after the smoothing
    static constexpr float kCleanDb = 24.0f;     // this far above noise's own contrast is as clean as it gets
    static constexpr float kEnterDb = -57.0f;    // of the hop's loudest bin
    static constexpr float kLeaveDb = -63.0f;
    static constexpr float kDepth = 1e-3f;       // a gap deeper than 60 dB under its band's loudest is not deeper
    static constexpr float kSilentPeak = 1e-5f;  // -100 dBFS
    static constexpr float kNothing = 1e-9f;     // below any audio: a band of nothing but the FFT's own rounding
    static constexpr float kStepDb = 6.0206f / 16.0f;
    static constexpr int kSteps = 164;           // stepOf's range over kDepth, 9.97 octaves, and a few to spare

    struct Band {
        int from = 1;
        int to = 1;
        int count = 0;  // 0: this band does not exist at this rate and size
        int loud = 0;
        int quiet = 0;
        float noiseDb = 0.0f;
    };
    struct State {
        float db = 0.0f;
        float value = kRest;
        bool present = false;
        bool heard = false;
    };

    static float db(float m) { return 20.0f * std::log10(std::max(m, 1e-12f)); }

    // A magnitude's place on a scale of 16 steps an octave (0.4 dB), rising: a float's exponent and the top of its
    // fraction, read as one integer, are already its logarithm bent by half a dB at most. Noise's zero is measured
    // on the same scale, so the bend divides out.
    static int stepOf(float m) { return static_cast<int>(std::bit_cast<uint32_t>(m) >> 19); }

    // The contrast in dB of the band's magnitudes `m`, and the level of its loudest bins.
    float measure(const Band& band, const float* m, float& loudDb) {
        // The loudest few, falling.
        std::array<float, kMostLoud> top{};
        for (int k = 0; k < band.count; k++) {
            if (m[k] <= top[static_cast<size_t>(band.loud - 1)]) continue;
            int i = band.loud - 1;
            for (; i > 0 && top[static_cast<size_t>(i - 1)] < m[k]; i--) top[static_cast<size_t>(i)] = top[static_cast<size_t>(i - 1)];
            top[static_cast<size_t>(i)] = m[k];
        }
        loudDb = db(0.0f);
        if (top[0] < kNothing) return 0.0f;
        const float floor = kDepth * top[0];
        float loud = 0.0f;
        for (int i = 0; i < band.loud; i++) loud += db(std::max(top[static_cast<size_t>(i)], floor));
        // The quietest quarter, from a count of the bins at each step: one pass, where sorting out the quarter took
        // most of this operator's time.
        const int lowest = stepOf(floor);
        steps_.fill(0);
        for (int k = 0; k < band.count; k++) steps_[static_cast<size_t>(std::min(stepOf(std::max(m[k], floor)) - lowest, kSteps - 1))]++;
        int left = band.quiet;
        int stepSum = 0;
        for (int i = 0; left > 0 && i < kSteps; i++) {
            const int n = std::min(left, steps_[static_cast<size_t>(i)]);
            stepSum += n * i;
            left -= n;
        }
        const float quiet = db(floor) + kStepDb * static_cast<float>(stepSum) / static_cast<float>(band.quiet);
        loudDb = loud / static_cast<float>(band.loud);
        return loudDb - quiet;
    }

    // What white noise reads in this band: the mean over made-up spectra. The seed is fixed, so every run agrees.
    float noiseContrast(const Band& band, float* made) {
        uint32_t seed = 0x9E3779B9u;
        const auto uniform = [&seed] {
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            return (static_cast<float>(seed >> 8) + 0.5f) / 16777216.0f;
        };
        struct Bin {
            float re;
            float im;
        };
        const auto gaussian = [&uniform] {
            const float r = std::sqrt(-2.0f * std::log(uniform()));
            const float a = 6.2831853f * uniform();
            return Bin{r * std::cos(a), r * std::sin(a)};
        };
        const int trials = std::max(60, 8000 / band.count);  // a wide band averages within itself
        double total = 0.0;
        for (int t = 0; t < trials; t++) {
            Bin before = gaussian();
            Bin here = gaussian();
            for (int i = 0; i < band.count; i++) {
                const Bin after = gaussian();
                made[i] = std::hypot(here.re - 0.5f * (before.re + after.re), here.im - 0.5f * (before.im + after.im));
                before = here;
                here = after;
            }
            float level = 0.0f;
            total += measure(band, made, level);
        }
        return static_cast<float>(total / trials);
    }

    float dt_ = 512.0f / 48000.0f;
    std::array<Band, kBands> bands_{};
    std::array<State, kBands> state_{};
    std::array<int, kSteps> steps_{};
    float overall_ = kRest;
    bool overallHeard_ = false;
};

}  // namespace geode::sound::ops
