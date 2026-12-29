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

// The filter bank's bands, the order of the `slices` and `punch` sets. Punch is measured for kKick and kAll alone, and 0
// for the others: nothing reads it, and it costs work for every sample.
namespace slice {
enum Channel { kLow, kMiddle, kHigh, kKick, kSnareBody, kSnareNoise, kHat, kAll, kWidth };
}  // namespace slice

// The order of a `hits` set: what DrumHits gives, and the operators after it read.
namespace drums {
enum Channel { kKick, kSnare, kHat, kWidth };
}  // namespace drums

// The user's tuning as channels, in GeodeSoundTuning's own wire order (GEODE_SOUND_TUNING_*), so it can change
// between hops without a reconfigure.
constexpr int kTuningWidth = GEODE_SOUND_TUNING_FLOATS;

inline bool on(float channel) { return channel > 0.5f; }

// What the front end hands over each hop. The spans are wired once: the engine writes the same buffers every hop. Two
// spectra: the short one times events, the long one tells notes apart. Each is an output of the network's `engine` node.
struct Sources {
    std::span<const float> flow;     // flow::kWidth
    std::span<const float> tuning;   // kTuningWidth
    std::span<const float> slices;   // slice::kWidth, and the next
    std::span<const float> punch;
    std::span<const float> power;    // Rhythm::kBands
    std::span<const float> attack;   // Attacks::kReportWidth
    std::span<const float> meter;    // Drive::kMeterWidth
    std::span<const float> rms;      // 1
    std::span<const float> left;     // n
    std::span<const float> right;    // n
    std::span<const float> mag;      // n / 2 + 1
    std::span<const float> tilted;   // n / 2 + 1
    std::span<const float> longMag;  // n + 1, not scaled
};

}  // namespace geode::sound::ops
