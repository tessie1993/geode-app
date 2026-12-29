#pragma once
#include <cstdint>

#include "sound/interp/FrameBlend.hpp"
#include "viz/BandTrim.hpp"
#include "viz/nodes/GraphPlayer.hpp"

namespace geode::viz::nodes {

// Hands a renderer's hops to its graph as its FrameReader delivers them, through the band trims of `look`: the graph hears
// the bass the user turned up, as the reactions do.
class HopFeed final : public sound::interp::HopListener {
public:
    HopFeed(GraphPlayer& player, const SceneParams& look) : player_(player), look_(look) {}

    void hop(const sound::AnalysisThread::Heard& heard) override {
        const HopTime time{heard.seconds, heard.seconds > 0.0f ? 0.5f * static_cast<float>(heard.clock.hop) / heard.seconds : 20000.0f};
        const std::int64_t length = static_cast<std::int64_t>(heard.clock.hop) << heard.halvings;
        if (bandTrimsAreIdentity(look_)) {
            player_.hop(heard.frame, time, heard.position, length);
        } else {
            bandTrimInto(heard.frame, look_, trimmed_);
            player_.hop(trimmed_, time, heard.position, length);
        }
    }

private:
    GraphPlayer& player_;
    const SceneParams& look_;
    GeodeSoundFrame trimmed_;
};

}  // namespace geode::viz::nodes
