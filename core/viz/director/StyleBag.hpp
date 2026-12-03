#pragma once

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <mutex>
#include <string>
#include <string_view>
#include <vector>

// Auto's no-repeat bag: a style Auto brings on does not come back until every other style its pool holds has
// played, and the last few of a round are held back from the first picks of the next. Its draw is uniform among the
// styles not yet played this round, seeded, so a seed replays the same order. The pool is Auto's own (the
// catalogue's AutoDraw styles and the saved looks, less what the entitlement refuses and what is quarantined on
// this driver: auto_plan::pool), one style id a line; saved looks of one style are that style. A pick the
// director's intent made (DirectorStyle) joins the round too. Host-tested in core/tests/style_bag_test.cpp.
namespace geode::viz::style_bag {

class Bag {
public:
    explicit Bag(std::uint64_t seed = 0) : state_(seed) {}

    // A new seed for the draws to come (a new play); what has played stays played.
    void reseed(std::uint64_t seed) { state_ = seed; }

    // An index into `pool`, never `onScreen` while another entry is there; -1 for an empty pool.
    int pick(const std::vector<std::string_view>& pool, int onScreen) {
        auto even = [](std::string_view) { return 1.0f; };
        return pick(pool, onScreen, even, false);
    }

    // The same draw with each style not yet played this round weighted by `weight(id)` (the music's energy,
    // style_energy::Lean): a weighting, never a filter, so the round still plays every style before one comes back.
    template <class Weight>
    int pick(const std::vector<std::string_view>& pool, int onScreen, Weight&& weight) {
        auto& w = weight;
        return pick(pool, onScreen, w, true);
    }

    // Whether `id` played this round; with `held`, or is held back from this round's first picks.
    bool played(std::string_view id, bool held = true) const { return has(round_, id) || (held && heldFor_ > 0 && has(held_, id)); }

    // The style on screen: it counts as played this round.
    void note(std::string_view id) {
        if (id.empty() || has(round_, id)) return;
        round_.emplace_back(id);
    }

    // A pick this round (the draw's or the director's step): it joins the round, and one of the round's first picks
    // the held-back styles sit out has gone.
    void took(std::string_view id) {
        note(id);
        if (heldFor_ > 0 && --heldFor_ == 0) held_.clear();
    }

    // Every style in `ids` but `shown` has played this round.
    bool spent(const std::vector<std::string_view>& ids, std::string_view shown) const {
        for (std::string_view id : ids) {
            if (id != shown && !has(round_, id)) return false;
        }
        return true;
    }

    // A new round: the last quarter of this one sits out its first picks.
    void startRound(size_t eligible) {
        const size_t keep = std::min(round_.size(), std::max<size_t>(1, eligible / 4));
        held_.assign(round_.end() - static_cast<std::ptrdiff_t>(keep), round_.end());
        heldFor_ = static_cast<int>(keep);
        round_.clear();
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

    std::vector<std::string_view> unplayed(const std::vector<std::string_view>& ids, std::string_view shown, bool held) const {
        std::vector<std::string_view> out;
        for (std::string_view id : ids) {
            if (id != shown && !played(id, held)) out.push_back(id);
        }
        return out;
    }

    template <class Weight>
    int pick(const std::vector<std::string_view>& pool, int onScreen, Weight& weight, bool weighted) {
        const std::vector<std::string_view> ids = distinct(pool);
        if (ids.empty()) return -1;
        const std::string_view shown = onScreen >= 0 && onScreen < static_cast<int>(pool.size()) ? pool[static_cast<size_t>(onScreen)]
                                                                                              : std::string_view{};
        note(shown);
        if (spent(ids, shown)) startRound(ids.size());
        std::vector<std::string_view> fresh = unplayed(ids, shown, true);
        if (fresh.empty()) fresh = unplayed(ids, shown, false);
        // A pool of one style: another of its entries (a saved look of it), else the one on screen.
        const std::string_view id = fresh.empty() ? ids.front() : fresh[weighted ? weightedIndex(fresh, weight) : static_cast<size_t>(next() % fresh.size())];
        took(id);
        std::vector<int> at;
        for (size_t i = 0; i < pool.size(); ++i) {
            if (pool[i] == id && static_cast<int>(i) != onScreen) at.push_back(static_cast<int>(i));
        }
        if (at.empty()) return onScreen;
        return at[static_cast<size_t>(next() % at.size())];
    }

    // One draw over `ids` by weight; uniform when no weight is positive.
    template <class Weight>
    size_t weightedIndex(const std::vector<std::string_view>& ids, Weight& weight) {
        std::vector<double> w(ids.size());
        double total = 0.0;
        for (size_t i = 0; i < ids.size(); ++i) {
            const double v = static_cast<double>(weight(ids[i]));
            w[i] = v > 0.0 && v < 1e9 ? v : 0.0;
            total += w[i];
        }
        const std::uint64_t r = next();
        if (!(total > 0.0)) return static_cast<size_t>(r % ids.size());
        double at = static_cast<double>(r >> 11) * 0x1.0p-53 * total;
        for (size_t i = 0; i < ids.size(); ++i) {
            if (at < w[i]) return i;
            at -= w[i];
        }
        return ids.size() - 1;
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
    int heldFor_ = 0;
};

namespace detail {

struct Shared {
    std::mutex lock;
    // The play's seed once the director has one (director::global), else the clock's.
    Bag bag{static_cast<std::uint64_t>(std::chrono::steady_clock::now().time_since_epoch().count())};
    std::uint64_t seed = 0;
    // The pool Auto's last director moment drew from (geode_auto_pick_among): what a drop's style is foreseen from
    // during a build (DirectorStyle's foresee).
    std::string momentPool;
};

inline Shared& shared() {
    static Shared s;
    return s;
}

}  // namespace detail

}  // namespace geode::viz::style_bag
