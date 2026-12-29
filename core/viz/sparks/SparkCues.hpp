#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>

#include "viz/styles/burst/BandLevels.hpp"

namespace geode::viz::sparks {

// When sparks come: one lane for the low, the middle and the high third of the spectrum. A lane that rises well over
// where it has lately been opens for kOpen seconds and lets a few bursts go in that time, the first at once. `count`
// is how often it has opened, so it names the opening: the same number gives the same places in an export as on
// screen, and the next number new ones. Pure: no GL, no clock of its own.
constexpr int kLanes = 3;

struct Cue {
    int lane = 0;
    uint32_t count = 0;    // which opening of the lane this is
    int step = 0;          // which burst of the opening, from 0
    float strength = 0.0f; // 0..1, how far the lane rose
};

class SparkCues {
public:
    static constexpr float kOpen = 0.36f;
    static constexpr int kBursts = 3;

    void reset() { *this = SparkCues(); }

    // Moves by dt seconds and calls play(Cue) for every burst due. levels: burst::BandLevels' eight bands.
    template <typename Play>
    void step(const burst::Levels& levels, float dt, Play&& play) {
        if (!(dt > 0.0f)) return;
        for (int i = 0; i < kLanes; ++i) {
            Lane& lane = lanes_[static_cast<size_t>(i)];
            const float level = levelOf(levels, i);
            // What the lane has been at lately; a held tone catches up with itself and so opens it once.
            const float rise = level - lane.lately;
            lane.lately += (level - lane.lately) * (1.0f - std::exp(-dt / kLately));
            if (rise < kArm) lane.armed = true;
            if (lane.armed && rise > kRise) {
                lane.armed = false;
                lane.open = 0.0f;
                lane.played = 0;
                lane.strength = 0.0f;
                ++lane.count;
            }
            if (lane.played >= kBursts) continue;
            lane.strength = std::max(lane.strength, std::clamp((rise - kRise) / kFull, 0.0f, 1.0f));
            while (lane.played < kBursts && lane.open >= kOpen * static_cast<float>(lane.played) / static_cast<float>(kBursts)) {
                play(Cue{i, lane.count, lane.played, lane.strength});
                ++lane.played;
            }
            lane.open += dt;
        }
    }

private:
    static constexpr float kLately = 0.30f;
    static constexpr float kRise = 0.20f;
    static constexpr float kArm = 0.06f;
    static constexpr float kFull = 0.45f;

    struct Lane {
        float lately = 0.0f;
        float open = 0.0f;
        float strength = 0.0f;
        uint32_t count = 0;
        int played = kBursts;
        bool armed = true;
    };

    // The highest band of the lane: 0-2, 3-5 and 6-7.
    static float levelOf(const burst::Levels& levels, int lane) {
        const size_t from = static_cast<size_t>(3 * lane), to = std::min(from + 3, levels.size());
        float top = 0.0f;
        for (size_t b = from; b < to; ++b) top = std::max(top, levels[b]);
        return top;
    }

    std::array<Lane, kLanes> lanes_{};
};

}  // namespace geode::viz::sparks
