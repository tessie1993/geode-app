#include <mutex>
#include <optional>
#include <string>
#include <utility>

#include "api/geode_api.h"
#include "viz/panel/ParamHistory.hpp"

namespace history = geode::viz::param_history;

static_assert(history::kCanUndo == GEODE_PARAM_HISTORY_UNDO);

extern "C" {

int geode_param_history_record(const float* before, int count, const char* style_id, long long now_ms, int discrete) {
    history::Look look;
    if (before && count > 0) look.frame.assign(before, before + count);
    look.styleId = style_id ? style_id : "";
    auto& s = history::detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    s.history.record(std::move(look), now_ms, discrete != 0);
    return s.history.state();
}

int geode_param_history_step(int count, const char* style_id, float* out) {
    auto& s = history::detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    const std::optional<history::Look> back = s.history.step(style_id ? style_id : "");
    if (!back) return 0;
    if (out) {
        for (int i = 0; i < count; ++i) out[i] = i < static_cast<int>(back->frame.size()) ? back->frame[static_cast<size_t>(i)] : 0.0f;
    }
    return 1;
}

int geode_param_history_state(void) {
    auto& s = history::detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    return s.history.state();
}

}  // extern "C"
