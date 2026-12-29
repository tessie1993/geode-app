#include "sound/network/Engine.hpp"

namespace geode::sound::net {

void Engine::give(std::span<const Given> given) {
    wires_ = {};
    for (const Given& g : given) {
        const int place = placeOf(kEngine.outputs, g.name);
        if (place >= 0) wires_[static_cast<size_t>(place)] = g.values;
    }
}

bool Engine::configure(const Format&, std::span<const float>, std::span<const int>, std::span<int> out) {
    for (size_t i = 0; i < wires_.size(); ++i) out[i] = static_cast<int>(wires_[i].size());
    return true;
}

// The names follow ops/Ports.hpp, and the tuning's its wire order (GEODE_SOUND_TUNING_*).
#define GEODE_SLICE_NAMES "low|middle|high|kick|snareBody|snareNoise|hat|all;"
constexpr OperatorType kEngine{
    "engine", 0, 0, "", "flow|tuning|slices|punch|punchAge|power|attack|meter|rms|left|right|mag|tilted|longMag", {}, make<Engine>, nullptr, nullptr,
    "silent|allowed|warm|starved|newSong;"
    "gainLow|gainMiddle|gainHigh|thresholdLow|thresholdMiddle|thresholdHigh|offsetLow|offsetMiddle|offsetHigh|"
    "attackLow|attackMiddle|attackHigh|releaseLow|releaseMiddle|releaseHigh|kick|snare|hat|kickDecay|snareDecay|hatDecay|"
    "reactivity|speed|onsetThreshold|hardCutLevel|hardCutHalfLife|pitchThreshold|noteHold|silenceDb|inputTrimDb;"
    GEODE_SLICE_NAMES GEODE_SLICE_NAMES GEODE_SLICE_NAMES
    "low|middle|high|kick|snareBody|snareNoise|hat;"
    "strength|sharpness;momentary|shortTerm|trend;rms"};
#undef GEODE_SLICE_NAMES

}  // namespace geode::sound::net
