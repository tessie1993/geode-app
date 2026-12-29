#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <span>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

// Density: how full the frequency range is, from one thin tone to a wall of sound, whatever its loudness. Bass, middle and
// highs apart too, and band by band, so a visual can fill the same part of space that the sound fills.
//
//   |X| ─► power in 24 bands, a third of an octave each ─► dB under the loudest band ─► filled? 0..1 ─► their mean
//
//   port         width     meaning
//   in  longMag  n/2 + 1   the long spectrum: the short one's bins are wider than the lowest bands
//   in  flow     flow::    kSilent and kNewSong are read
//   out density  Channel   see below
//   out bands    kBands    0..1 how filled each band is, low to high
//
// A band is filled by any sound in it, a tone or noise, once it is not far under the loudest band of the last seconds.
// Bands are equal in pitch, as the ear hears them: counted in Hz, the top octave would be half of the answer.
// Music falls off towards the highs, so each octave up may lie a little lower and still count as full.
//
// On eight pieces, the same notes alone and with drums, pad and bass around them read 0.50 and 0.75 on average; whole
// songs move between 0.45 and 0.75.
//
// It differs from `tone.densityFast`, which counts spectrum peaks within 20 dB of the loudest one: there a loud bass
// hides everything above it.
namespace geode::sound::ops {

class Density final : public Operator {
public:
    enum Input { kLongMag, kFlow, kInputs };
    enum Output { kDensity, kFilled, kOutputs };
    enum Channel {
        kNow,     // 0..1 the whole range, eased over a tenth of a second
        kSlow,    // 0..1 the same over two seconds: the passage
        kLow,     // 0..1 the bass, 50 to 250 Hz
        kMiddle,  // 0..1 250 to 2500 Hz
        kHigh,    // 0..1 2500 to 12700 Hz
        kChange,  // -1..1 the music fills up (up) or thins out (down): now against slow
        kWidth
    };
    static constexpr int kBands = 24;
    static constexpr float kLowHz = 50.0f;
    static constexpr float kPerOctave = 3.0f;

    enum Setting {
        kEmpty,    // decibels against the loudest band: a band starts to count here
        kFull,     // ... and is full here
        kTilt,     // decibels an octave that the highs are lifted by
        kForget,   // decibels a second by which the loudest band is forgotten, so a quiet passage is measured against itself
        kPassage,  // seconds that `slow` looks back over
        kSettings
    };
    // Narrower than this many bins a band would read its neighbour's tones as its own or miss a tone between two bins.
    static constexpr float kNarrowest = 3.0f;

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || settings.size() != kSettings) return false;
        std::copy(settings.begin(), settings.end(), set_.begin());
        const int width = in[kLongMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        out[kDensity] = kWidth;
        out[kFilled] = kBands;
        const SpectrumSpec spec = spectrumOf(format, width);
        for (int b = 0; b < kBands; b++) {
            const float lo = kLowHz * std::exp2(static_cast<float>(b) / kPerOctave);
            const float hi = lo * std::exp2(1.0f / kPerOctave);
            const float widen = std::max(0.0f, 0.5f * (kNarrowest * spec.binHz() - (hi - lo)));
            // The converter's filter and not the music shapes the last bins before Nyquist.
            Band& band = bands_[static_cast<size_t>(b)];
            band.heard = hi < 0.46f * spec.rate;
            band.bins = bins(spec, lo - widen, hi + widen);
            band.tilt = set_[kTilt] * static_cast<float>(b) / kPerOctave;
        }
        reset();
        return true;
    }

    void reset() override {
        filled_ = {};
        out_ = {};
        loudest_ = kQuietest;
    }

    void step(const Hop& hop, In in, Out out) override {
        const float dt = hop.seconds;
        if (on(in[kFlow][flow::kNewSong])) loudest_ = kQuietest;
        const bool silent = on(in[kFlow][flow::kSilent]);
        loudest_ = std::max(kQuietest, loudest_ - set_[kForget] * dt);
        std::array<float, kBands> level{};
        for (size_t b = 0; b < level.size(); b++) {
            level[b] = kQuietest;
            if (silent || !bands_[b].heard) continue;
            float power = 0.0f;
            for (int k = bands_[b].bins.from; k < bands_[b].bins.to; k++) {
                const float m = in[kLongMag][static_cast<size_t>(k)];
                power += m * m;
            }
            // A broken bin says nothing.
            if (std::isfinite(power) && power > 1e-12f) level[b] = std::max(kQuietest, 10.0f * std::log10(power) + bands_[b].tilt);
            loudest_ = std::max(loudest_, level[b]);
        }
        for (size_t b = 0; b < level.size(); b++) {
            const float to = level[b] > kQuietest ? clamp01((level[b] - loudest_ - set_[kEmpty]) / (set_[kFull] - set_[kEmpty])) : 0.0f;
            filled_[b] = lag(filled_[b], to, 0.03f, 0.12f, dt);
            out[kFilled][b] = filled_[b];
        }
        out_[kLow] = mean(0, 7);
        out_[kMiddle] = mean(7, 17);
        out_[kHigh] = mean(17, kBands);
        out_[kNow] = mean(0, kBands);
        // Silence empties the picture but is not a passage of its own.
        if (!silent) out_[kSlow] = follow(out_[kSlow], out_[kNow], set_[kPassage], dt);
        out_[kChange] = silent ? follow(out_[kChange], 0.0f, 0.2f, dt) : std::clamp(3.0f * (out_[kNow] - out_[kSlow]), -1.0f, 1.0f);
        std::copy(out_.begin(), out_.end(), out[kDensity].begin());
    }

private:
    static constexpr float kQuietest = -120.0f;
    struct Band {
        BinRange bins;
        float tilt = 0.0f;
        bool heard = false;
    };

    float mean(int from, int to) const {
        float sum = 0.0f;
        int n = 0;
        for (int b = from; b < to; b++) {
            if (!bands_[static_cast<size_t>(b)].heard) continue;
            sum += filled_[static_cast<size_t>(b)];
            n++;
        }
        return n > 0 ? sum / static_cast<float>(n) : 0.0f;
    }

    std::array<Band, kBands> bands_{};
    std::array<float, kBands> filled_{};
    std::array<float, kWidth> out_{};
    float loudest_ = kQuietest;
    std::array<float, kSettings> set_{};
};

inline constexpr net::SettingInfo kDensitySettings[] = {
    net::number("empty", -36.0f, -90.0f, -3.0f, "dB"), net::number("full", -6.0f, -60.0f, 0.0f, "dB"), net::number("tilt", 1.5f, 0.0f, 6.0f, "dB an octave"),
    net::number("forget", 8.0f, 0.5f, 60.0f, "dB a second"), net::number("passage", 2.0f, 0.2f, 30.0f, "s")};
inline const char* densityWrong(std::span<const float> s) { return s[Density::kFull] > s[Density::kEmpty] ? nullptr : "full must be above empty"; }

inline constexpr net::OperatorType kDensityType{"density", Density::kInputs, Density::kInputs, "longMag|flow", "density|bands", kDensitySettings, net::make<Density>, nullptr, densityWrong,
                                                "now|slow|low|middle|high|change"};

}  // namespace geode::sound::ops
