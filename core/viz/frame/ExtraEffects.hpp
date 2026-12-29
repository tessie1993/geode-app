#pragma once
#include <atomic>

namespace geode::viz::frame {

// Settings › Performance's Extra effects as the user last set it (geode_perf_settings_set), for the panels: a wave or a
// route on an effect the tier leaves out (Edge glow) reads as missing its target. The renderer keeps its own copy
// (Renderer::setUserQuality); an export always renders every effect.
inline std::atomic<bool>& extraEffectsSetting() {
    static std::atomic<bool> on{true};
    return on;
}
inline void setExtraEffects(bool on) { extraEffectsSetting().store(on, std::memory_order_relaxed); }
inline bool extraEffects() { return extraEffectsSetting().load(std::memory_order_relaxed); }

}  // namespace geode::viz::frame
