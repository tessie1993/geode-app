#pragma once
#include <cstdint>

#include "sound/DetailRing.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "viz/BandTrim.hpp"
#include "viz/nodes/GraphPlayer.hpp"

namespace geode::viz::nodes {

// Hands a renderer's hops to its graph as its FrameReader delivers them, through the band trims of `look`: the graph hears
// the bass the user turned up, as the reactions do.
//
// `detail` is what the analysis keeps for the graph beyond the frame (sound::SharedAnalysis::Asking), null for none. A
// graph set while a song plays starts at the first hop that carries what it needs, which the analysis, ahead of the
// speaker, had not been asked for yet: until then the look stands as it was set.
class HopFeed final : public sound::interp::HopListener {
public:
    HopFeed(GraphPlayer& player, const SceneParams& look, const sound::DetailRing* detail = nullptr)
        : player_(player), look_(look), ring_(detail) {}

    void hop(const sound::AnalysisThread::Heard& heard) override {
        HopTime time{heard.seconds, heard.seconds > 0.0f ? 0.5f * static_cast<float>(heard.clock.hop) / heard.seconds : 20000.0f};
        const std::int64_t length = static_cast<std::int64_t>(heard.clock.hop) << heard.halvings;
        const std::uint32_t needs = player_.loaded() ? player_.program()->needs : 0u;
        if (ring_ != nullptr && needs != 0) {
            if (ring_->read(heard.index, detail_)) time.detail = &detail_;
            if (!player_.started() && (time.detail == nullptr || (detail_.has & needs) != needs)) return;
        }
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
    const sound::DetailRing* ring_;
    GeodeSoundFrame trimmed_;
    sound::SoundDetail detail_;
};

}  // namespace geode::viz::nodes
