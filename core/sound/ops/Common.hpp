#pragma once
#include <algorithm>
#include <bit>
#include <cmath>
#include <cstddef>
#include <initializer_list>
#include <span>

#include "sound/DriveGain.hpp"
#include "sound/Stages.hpp"
#include "sound/ops/Ports.hpp"
#include "sound/ops/Spectrum.hpp"

// The small helpers the operators share.
namespace geode::sound::ops {

// Hits scale with the drive between these (a hit at no drive still reads, at 40 %).
constexpr float kHitDriveFloor = 0.4f;

// What a hit is worth: its strength scales with the drive of the music playing.
inline float hitWorth(float drive) { return kHitDriveFloor + (1.0f - kHitDriveFloor) * clamp01(drive / kDriveFull); }

// 20 Hz … 20 kHz onto 0 … 1, the axis every frequency-valued output uses.
inline float logAxis(float hz) { return clamp01(std::log2(std::max(hz, 20.0f) / 20.0f) / std::log2(1000.0f)); }

// Asymmetric one-pole: `rise` seconds going up, `fall` going down.
inline float lag(float y, float x, float rise, float fall, float dt) { return follow(y, x, x > y ? rise : fall, dt); }

struct BinRange {
    int from = 0;
    int to = 0;  // exclusive
};

// The bins of a band. Never empty, never the DC bin.
inline BinRange bins(const SpectrumSpec& spec, float loHz, float hiHz) {
    const int top = spec.size / 2;
    const float binHz = spec.binHz();
    hiHz = std::min(hiHz, 0.5f * spec.rate);
    const int from = std::clamp(static_cast<int>(std::ceil(loHz / binHz)), 1, top);
    const int to = std::clamp(static_cast<int>(std::ceil(hiHz / binHz)), from + 1, top + 1);
    return {from, to};
}

// The bins of point i of the frame's spectrum row: log-spaced from 20 Hz to 20 kHz, or to the top of the spectrum.
inline BinRange spectrumPointBins(const SpectrumSpec& spec, int i) {
    const float top = std::min(20000.0f, 0.5f * spec.rate);
    const float lo = 20.0f * std::pow(top / 20.0f, static_cast<float>(i) / GEODE_SOUND_SPECTRUM_POINTS);
    const float hi = 20.0f * std::pow(top / 20.0f, static_cast<float>(i + 1) / GEODE_SOUND_SPECTRUM_POINTS);
    return bins(spec, lo, hi);
}

inline float sum(std::span<const float> mag, BinRange r) {
    float s = 0.0f;
    for (int k = r.from; k < r.to; k++) s += mag[static_cast<size_t>(k)];
    return s;
}

// For configure(): the inputs are as many as named here, each of its width.
inline bool widthsAre(std::span<const int> in, std::initializer_list<int> want) {
    return std::equal(in.begin(), in.end(), want.begin(), want.end());
}

// What a spectrum input of `width` channels (n / 2 + 1 magnitudes) was made from.
inline SpectrumSpec spectrumOf(const Format& format, int width) {
    return {format.rate, 2 * (width - 1), static_cast<float>(format.hop) / static_cast<float>(format.rate)};
}
// Whether one can be: a rate, a hop, and the width of an FFT's half, a power of two and one more.
inline bool spectrumFits(const Format& format, int width) {
    return std::isfinite(format.rate) && format.rate > 0.0f && format.hop > 0 && width >= 3 &&
           std::has_single_bit(static_cast<unsigned>(width - 1));
}

}  // namespace geode::sound::ops
