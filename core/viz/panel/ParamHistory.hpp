#pragma once

#include <cstddef>
#include <cstdint>
#include <deque>
#include <mutex>
#include <optional>
#include <string>
#include <utility>
#include <vector>

// The look's undo (geode_param_history_*): every change of the look records the one it replaces. Changes closer than
// kCheckpointGapMs fold into one entry; a discrete write (a preset, a roll) is always its own. Host-tested in
// core/tests/param_history_test.cpp.
namespace geode::viz::param_history {

inline constexpr std::size_t kDepth = 64;
inline constexpr std::int64_t kCheckpointGapMs = 700;

// One look as the shell holds it: the params frame.
struct Look {
    std::vector<float> frame;
    // The style the look was made on: an entry is put up only on that style, since a frame's params mean what the
    // style shows of them.
    std::string styleId;
};

inline constexpr int kCanUndo = 1;

class History {
public:
    // [before] is about to be replaced at nowMs. discrete: a preset, a roll.
    void record(Look before, std::int64_t nowMs, bool discrete) {
        if (discrete) {
            push(std::move(before));
            last_.reset();
            return;
        }
        if (!last_ || nowMs - *last_ > kCheckpointGapMs) push(std::move(before));
        last_ = nowMs;
    }

    // The look to put up again on [styleId]: the last recorded; empty when there is none.
    std::optional<Look> step(const std::string& styleId) {
        // Entries recorded on another style are not this look's past: they are dropped, not applied across.
        while (!undo_.empty() && undo_.back().styleId != styleId) undo_.pop_back();
        if (undo_.empty()) return std::nullopt;
        Look back = std::move(undo_.back());
        undo_.pop_back();
        last_.reset();
        return back;
    }

    int state() const { return undo_.empty() ? 0 : kCanUndo; }

private:
    void push(Look look) {
        undo_.push_back(std::move(look));
        while (undo_.size() > kDepth) undo_.pop_front();
    }

    std::deque<Look> undo_;
    std::optional<std::int64_t> last_;
};

namespace detail {

struct Shared {
    std::mutex lock;
    History history;
};

inline Shared& shared() {
    static Shared s;
    return s;
}

}  // namespace detail

}  // namespace geode::viz::param_history
