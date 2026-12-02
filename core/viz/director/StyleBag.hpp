#pragma once

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <mutex>
#include <string>
#include <string_view>
#include <vector>

// Auto's no-repeat bag: a style Auto brings on does not come back until every other style its pool holds has
// played, and the last few of a round are held back from the start of the next. Its draw is uniform among the
// styles not yet played this round, seeded, so a seed replays the same order. The pool is Auto's own (the
// catalogue's AutoDraw styles and the saved looks, less what the entitlement refuses and what is quarantined on
// this driver: auto_plan::pool), one style id a line; saved looks of one style are that style. A pick the
// director's intent made (DirectorStyle) joins the round too. Host-tested in core/tests/style_bag_test.cpp.
namespace geode::viz::style_bag {

class Bag {
public:
    explicit Bag(std::uint64_t seed = 0) : state_(seed) {}

    // An index into `pool`, never `onScreen` while another entry is there; -1 for an empty pool.
    int pick(const std::vector<std::string_view>& pool, int onScreen) {
        const std::vector<std::string_view> ids = distinct(pool);
        if (ids.empty()) return -1;
        const std::string_view shown = onScreen >= 0 && onScreen < static_cast<int>(pool.size()) ? pool[static_cast<size_t>(onScreen)]
                                                                                              : std::string_view{};
        if (!shown.empty()) note(shown);
        std::vector<std::string_view> fresh = unplayed(ids, shown);
        if (fresh.empty()) {
            // The style on screen closed the round: held back with its last few, it plays again in the next.
            startRound(ids.size());
            fresh = unplayed(ids, shown);
        }
        // A pool of one style: another of its entries (a saved look of it), else the one on screen.
        const std::string_view id = fresh.empty() ? ids.front() : fresh[static_cast<size_t>(next() % fresh.size())];
        note(id);
        std::vector<int> at;
        for (size_t i = 0; i < pool.size(); ++i) {
            if (pool[i] == id && (static_cast<int>(i) != onScreen)) at.push_back(static_cast<int>(i));
        }
        if (at.empty()) return onScreen;
        return at[static_cast<size_t>(next() % at.size())];
    }

    // Whether `id` played this round, or is held back from its start.
    bool played(std::string_view id) const { return has(round_, id) || has(held_, id); }

    // A style came on by another way (the director's intent): it joins the round.
    void note(std::string_view id) {
        if (id.empty() || has(round_, id)) return;
        round_.emplace_back(id);
    }

    // Every style in `ids` has played: a new round, the last quarter of this one held back from its start.
    void startRound(size_t eligible) {
        const size_t keep = std::min(round_.size(), std::max<size_t>(1, eligible / 4));
        held_.assign(round_.end() - static_cast<std::ptrdiff_t>(keep), round_.end());
        round_.clear();
    }

    // Whether every one of `ids` (but `shown`) has played this round.
    bool spent(const std::vector<std::string_view>& ids, std::string_view shown) const {
        for (std::string_view id : ids) {
            if (id != shown && !has(round_, id)) return false;
        }
        return true;
    }

    static std::vector<std::string_view> distinct(const std::vector<std::string_view>& pool) {
        std::vector<std::string_view> out;
        for (std::string_view id : pool) {
            if (!id.empty() && std::find(out.begin(), out.end(), id) == out.end()) out.push_back(id);
        }
        return out;
    }

private:
    static bool has(const std::vector<std::string>& list, std::string_view id) {
        return std::find(list.begin(), list.end(), id) != list.end();
    }

    // The styles not played this round, but `shown`; not the held-back ones either while any other is left.
    std::vector<std::string_view> unplayed(const std::vector<std::string_view>& ids, std::string_view shown) const {
        std::vector<std::string_view> out;
        for (std::string_view id : ids) {
            if (id != shown && !has(round_, id) && !has(held_, id)) out.push_back(id);
        }
        if (out.empty()) {
            for (std::string_view id : ids) {
                if (id != shown && !has(round_, id)) out.push_back(id);
            }
        }
        return out;
    }

    // splitmix64, as Auto's other draws.
    std::uint64_t next() {
        state_ += 0x9E3779B97F4A7C15ull;
        std::uint64_t z = state_;
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ull;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBull;
        return z ^ (z >> 31);
    }

    std::uint64_t state_;
    std::vector<std::string> round_;
    std::vector<std::string> held_;
};

namespace detail {

struct Shared {
    std::mutex lock;
    Bag bag{static_cast<std::uint64_t>(std::chrono::steady_clock::now().time_since_epoch().count())};
};

inline Shared& shared() {
    static Shared s;
    return s;
}

}  // namespace detail

}  // namespace geode::viz::style_bag
