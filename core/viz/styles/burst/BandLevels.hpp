#pragma once
#include <algorithm>
#include <array>
#include <cmath>

#include "sound/SoundFrame.h"
#include "viz/styles/burst/SurfaceMesh.hpp"

namespace geode::viz::burst {

// How far each band's regions are awake, 0..1, from the 64-point spectrum. Half of each group's mean and half of its
// peak, so one steady tone wakes its band. The spectrum is measured against one peak for all of it, so a bright mix
// leaves its kick at a few hundredths: each band is measured again against its own recent height, never under
// kTopFloor so that noise stays small. The curve then lets peaks stand out of a dense mix.
//
// The frame rate must not show. A frame reads the spectrum at one moment, so a short peak counts for a whole long
// frame or a short one: its height is averaged over kSettle first, before anything bends it, which keeps its area.
// And everything runs in the same small steps at every rate.
class BandLevels {
public:
    void reset() { *this = BandLevels(); }

    const Levels& update(const GeodeSoundFrame& f, float drive, float dt) {
        if (!(dt > 0.0f)) return levels_;
        const int steps = std::max(static_cast<int>(std::ceil(dt / kStep - 0.01f)), 1);
        const float h = dt / static_cast<float>(steps);
        const auto toward = [h](float seconds) { return 1.0f - std::exp(-h / seconds); };
        const float settle = toward(kSettle), rise = toward(kRise), fall = toward(kFall), hold = std::exp(-h / kTop);
        for (size_t b = 0; b < levels_.size(); ++b) {
            const float height = heightOf(f, b);
            for (int i = 0; i < steps; ++i) {
                heights_[b] += (height - heights_[b]) * settle;
                tops_[b] = std::max({heights_[b], tops_[b] * hold, kTopFloor});
                const float x = std::clamp(heights_[b] / tops_[b] * drive, 0.0f, 1.0f);
                const float target = x * x * (0.35f + 0.65f * x);
                levels_[b] += (target - levels_[b]) * (target > levels_[b] ? rise : fall);
            }
            // At rest means at rest: no tail that goes on for ever.
            if (height <= 0.0f && levels_[b] < 1e-4f) levels_[b] = heights_[b] = 0.0f;
        }
        return levels_;
    }
    const Levels& now() const { return levels_; }

private:
    static constexpr float kStep = 1.0f / 240.0f;
    static constexpr float kSettle = 0.03f;
    static constexpr float kRise = 0.02f;
    static constexpr float kFall = 0.13f;
    static constexpr float kTop = 7.0f;
    static constexpr float kTopFloor = 0.16f;

    static float heightOf(const GeodeSoundFrame& f, size_t band) {
        constexpr size_t kPer = GEODE_SOUND_SPECTRUM_POINTS / kBands;
        float sum = 0.0f, peak = 0.0f;
        for (size_t i = 0; i < kPer; ++i) {
            const float v = f.spectrum[kPer * band + i];
            const float s = std::isfinite(v) ? std::clamp(v, 0.0f, 1.0f) : 0.0f;
            sum += s;
            peak = std::max(peak, s);
        }
        return 0.5f * sum / static_cast<float>(kPer) + 0.5f * peak;
    }

    Levels heights_{};
    Levels tops_{};
    Levels levels_{};
};

}  // namespace geode::viz::burst
