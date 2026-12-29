#pragma once
#include <cstdint>

#include "sound/interp/FrameBlend.hpp"
#include "viz/BandTrim.hpp"
#include "viz/nodes/GraphPlayer.hpp"

namespace geode::viz::nodes {

// Hands a renderer's hops to its graphs as its FrameReader delivers them, through the band trims of `look`: the graph hears
// the bass the user turned up, as the reactions do.
class HopFeed final : public sound::interp::HopListener {
public:
    // A player with no graph loaded is passed over.
    HopFeed(GraphPlayer& player, const SceneParams& look, GraphPlayer* second = nullptr) : player_(player), second_(second), look_(look) {}

    void hop(const sound::AnalysisThread::Heard& heard) override {
        const HopTime time{heard.seconds, heard.seconds > 0.0f ? 0.5f * static_cast<float>(heard.clock.hop) / heard.seconds : 20000.0f};
        const std::int64_t length = static_cast<std::int64_t>(heard.clock.hop) << heard.halvings;
        if (bandTrimsAreIdentity(look_)) {
            give(heard.frame, time, heard.position, length);
        } else {
            bandTrimInto(heard.frame, look_, trimmed_);
            give(trimmed_, time, heard.position, length);
        }
    }

private:
    void give(const GeodeSoundFrame& frame, const HopTime& time, std::int64_t position, std::int64_t length) {
        player_.hop(frame, time, position, length);
        if (second_ != nullptr) second_->hop(frame, time, position, length);
    }

    GraphPlayer& player_;
    GraphPlayer* second_;
    const SceneParams& look_;
    GeodeSoundFrame trimmed_;
};

}  // namespace geode::viz::nodes
