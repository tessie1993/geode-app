#pragma once

#include <cmath>

// Rhythm's grid as a frame shows it (core/sound/Rhythm through GeodeSoundFrame): the bar in its phrase and the
// metre the bar reads. Shared by the reaction sources (viz/modulation/Reactions) and the change timing
// (viz/director/ChangeGate), so both count the same bars. Pure.
namespace geode::viz::beat_grid {

inline constexpr int kBarsInPhrase = 8;
// The metre is the one m for which barPhase × m − beatPhase is whole: residue under kMeterFits, the other over
// kMeterMisses.
inline constexpr float kMeterFits = 0.05f;
inline constexpr float kMeterMisses = 0.15f;

inline float meterResidue(float barPhase, float beatPhase, int meter) {
    const float r = barPhase * static_cast<float>(meter) - beatPhase;
    return std::fabs(r - std::round(r));
}

// Four beats a bar or three: `current` holds unless the other fits the phases and it does not.
inline int meterOf(float barPhase, float beatPhase, int current) {
    const int held = current == 3 ? 3 : 4;
    const int other = held == 4 ? 3 : 4;
    return meterResidue(barPhase, beatPhase, other) < kMeterFits && meterResidue(barPhase, beatPhase, held) > kMeterMisses ? other
                                                                                                                         : held;
}

}  // namespace geode::viz::beat_grid
