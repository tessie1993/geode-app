#pragma once
#include <span>

#include "sound/SoundFrame.h"
#include "sound/network/Operator.hpp"

// The channels the sound engine's front end hands the operators, and the order each set carries. The front end is
// what has to run for every sample or before any operator (the ring, the gains, the gate, the filter bank, the
// transforms); all that is worked out from it once a hop is an operator (core/sound/ops) and reads these.
namespace geode::sound::ops {

using net::Format;
using net::Hop;
using net::Operator;
using In = std::span<const std::span<const float>>;
using Out = std::span<const std::span<float>>;

// The state of the hop itself, each 0 or 1. Every operator reads the same gate, so they agree on what silence is.
namespace flow {
enum Channel {
    kSilent,   // the loudness gate is closed
    kAllowed,  // a hit may fire: the gate is open and the momentary loudness is over the hit floor
    kWarm,     // the first seconds of a song: running means settle fast
    kStarved,  // nothing arrives (a pause, a stall): zeros are fed, which are not the music going quiet
    kNewSong,  // the song memory starts over on this hop, before it is stepped
    kWidth
};
}  // namespace flow

// The filter bank's bands, the order of the `slices`, `punch` and `punchAge` sets.
namespace slice {
enum Channel { kLow, kMiddle, kHigh, kKick, kSnareBody, kSnareNoise, kHat, kAll, kWidth };
}  // namespace slice

// The user's tuning as channels, in GeodeSoundTuning's own wire order (GEODE_SOUND_TUNING_*), so it can change
// between hops without a reconfigure.
constexpr int kTuningWidth = GEODE_SOUND_TUNING_FLOATS;

inline bool on(float channel) { return channel > 0.5f; }

}  // namespace geode::sound::ops
