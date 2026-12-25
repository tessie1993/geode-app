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

const char* geode_param_history_step(int count, float* out) {
    auto& s = history::detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    std::optional<history::Look> back = s.history.step();
    if (!back) return nullptr;
    if (out) {
        for (int i = 0; i < count; ++i) out[i] = i < static_cast<int>(back->frame.size()) ? back->frame[static_cast<size_t>(i)] : 0.0f;
    }
    thread_local std::string style;
    style = std::move(back->styleId);
    return style.c_str();
}

int geode_param_history_state(void) {
    auto& s = history::detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    return s.history.state();
}

}  // extern "C"
