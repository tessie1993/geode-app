#pragma once
#include <algorithm>
#include <cstdint>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "util/TableNumber.hpp"

// The look snapshot (GLOSSARY): everything the user set that decides what a renderer draws, as the shell hands it
// whole (geode_viz_set_look). The latch keeps the one set last, so only the parts that differ reach the renderer.
// Pure: host-tested in core/tests/look_snapshot_test.cpp.
namespace geode::viz {

// The look a renderer starts on before one is set: the app's first style (FreeTier.FIRST_STYLE_ID) and a fade.
inline constexpr char kFirstSceneId[] = "neon_chrome_sea";
inline constexpr char kFirstTransitionId[] = "fade";
inline constexpr int64_t kFirstTransitionMs = 1200;

// The shell's visual defaults before the user sets any: the rise and fall, the style timer and the playlist's
// interval in seconds, and the preset morph's longest glide in seconds (its slider's top).
inline constexpr float kFirstAttack = 0.6f;
inline constexpr float kFirstDecay = 0.12f;
inline constexpr int kFirstStyleTimerSec = 20;
inline constexpr int kFirstPlaylistTimerSec = 30;
inline constexpr float kPresetMorphSecMax = 8.0f;

// The transition length the user may set (Customize's slider, CustomizeRows), held where a look is applied.
inline constexpr int64_t kTransitionMsMin = 300;
inline constexpr int64_t kTransitionMsMax = 5000;
inline int64_t clampTransitionMs(int64_t ms) { return std::clamp(ms, kTransitionMsMin, kTransitionMsMax); }

// A preset morph's glide held to 0..kPresetMorphSecMax; NaN or less is none.
inline float clampPresetMorphSec(float seconds) { return seconds > 0.0f ? std::min(seconds, kPresetMorphSecMax) : 0.0f; }

// Those defaults for the shell (geode_viz_look_defaults), each line ended: scene id, transition id, transition ms,
// attack, decay, style timer s, playlist interval s, preset morph max s.
inline std::string lookDefaultsText() {
    return std::string(kFirstSceneId) + '\n' + kFirstTransitionId + '\n' + std::to_string(kFirstTransitionMs) + '\n' +
           tableNumber(kFirstAttack) + '\n' + tableNumber(kFirstDecay) + '\n' + std::to_string(kFirstStyleTimerSec) + '\n' +
           std::to_string(kFirstPlaylistTimerSec) + '\n' + tableNumber(kPresetMorphSecMax) + '\n';
}

// The waves, the envelopes and the routes are their saved texts; no tuning is the engine's defaults.
struct LookSnapshot {
    std::string sceneId = kFirstSceneId;
    std::vector<float> params;
    std::string lfos;
    std::string adsrs;
    std::vector<float> tuning;
    bool hasReactions = false;
    std::string reactions;
    bool reducedMotion = false;
    std::string transitionId = kFirstTransitionId;
    int64_t transitionMs = kFirstTransitionMs;
};

enum LookPart : uint32_t {
    kLookScene = 1u << 0,
    kLookParams = 1u << 1,
    kLookLfos = 1u << 2,
    kLookAdsrs = 1u << 3,
    kLookTuning = 1u << 4,
    kLookReactions = 1u << 5,
    kLookReducedMotion = 1u << 6,
    kLookTransition = 1u << 7,
    kLookAll = (1u << 8) - 1,
};

// Which parts of a look differ from the one before, by value, so only those reach the renderer: a scene asked for
// again would restart nothing, but a transition or a morph set again would. The first look is all of them, so a
// new renderer (a new latch) gets the whole look.
class LookLatch {
public:
    uint32_t take(LookSnapshot next) {
        uint32_t changed = kLookAll;
        if (any_) {
            changed = 0;
            if (next.sceneId != look_.sceneId) changed |= kLookScene;
            if (next.params != look_.params) changed |= kLookParams;
            if (next.lfos != look_.lfos) changed |= kLookLfos;
            if (next.adsrs != look_.adsrs) changed |= kLookAdsrs;
            if (next.tuning != look_.tuning) changed |= kLookTuning;
            if (next.hasReactions != look_.hasReactions || next.reactions != look_.reactions) changed |= kLookReactions;
            if (next.reducedMotion != look_.reducedMotion) changed |= kLookReducedMotion;
            if (next.transitionId != look_.transitionId || next.transitionMs != look_.transitionMs) changed |= kLookTransition;
        }
        any_ = true;
        look_ = std::move(next);
        return changed;
    }
    const LookSnapshot& look() const { return look_; }

private:
    LookSnapshot look_;
    bool any_ = false;
};

// The params of a look whose style has not reached the renderer yet: the style is asked for at the start of a frame
// (frame::LiveFrame) and the params are read later in it, so set apart one frame could draw a style with another's.
// They wait here for their style and come in with it. `asked` is the renderer's own params, under its lock.
template <typename Params>
class WaitingParams {
public:
    // The params of the look on `sceneId`, asked for but not set yet.
    void wait(const std::string& sceneId, const Params& params) { waiting_.emplace(sceneId, params); }

    // Params set alone (a slider): they are the look asked for last's, so they wait with it.
    void set(const Params& params, Params& asked) {
        if (waiting_) {
            waiting_->second = params;
        } else {
            asked = params;
        }
    }

    // `sceneId` was set: the params waiting for it are the ones asked for now.
    void arrived(const std::string& sceneId, Params& asked) {
        if (!waiting_ || waiting_->first != sceneId) return;
        asked = std::move(waiting_->second);
        waiting_.reset();
    }

    void clear() { waiting_.reset(); }

private:
    std::optional<std::pair<std::string, Params>> waiting_;
};

}  // namespace geode::viz
