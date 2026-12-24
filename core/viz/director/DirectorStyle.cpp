#include "viz/director/DirectorStyle.hpp"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

#include "viz/director/AutoPlan.hpp"
#include "viz/director/TransitionChoice.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace geode::viz::director {

namespace {

std::mutex gLock;
std::optional<StyleIntent> gIntent;  // guarded by gLock
// The published lean, target and strength in one word (high: the target's bits, low: the strength's), so a reader never
// pairs one write's target with another's strength. Starts as {-1, 0}: none.
std::atomic<std::uint64_t> gLean{0xBF80000000000000ull};

// splitmix64's finaliser, which spreads the intent's draw over a style's entries.
uint64_t spread(uint64_t x) {
    x += 0x9E3779B97F4A7C15ull;
    x = (x ^ (x >> 30)) * 0xBF58476D1CE4E5B9ull;
    x = (x ^ (x >> 27)) * 0x94D049BB133111EBull;
    return x ^ (x >> 31);
}

// The styles a step passes: those played this round in Auto's bag, and with `held` those held back from its first
// picks too. No bag passes none.
struct Skip {
    const style_bag::Bag* bag = nullptr;
    bool held = true;
    bool operator()(std::string_view id) const { return bag != nullptr && bag->played(id, held); }
};

// How many entries the pool holds for `id`.
int entriesOf(const std::vector<std::string_view>& pool, std::string_view id) {
    int n = 0;
    for (std::string_view line : pool) n += (!id.empty() && line == id) ? 1 : 0;
    return n;
}

// The pool entry a step to `id` lands on, or -1. A style the shell lists once is that entry. One listed
// more than once (a saved look of it, once per look), all under its one id: the step lands on one of them from the
// intent's `draw`, never the one on screen while another is there.
int entryOf(const std::vector<std::string_view>& pool, std::string_view id, int onScreen, uint64_t draw, Skip skip = {}) {
    if (id.empty() || skip(id)) return -1;
    std::vector<int> at;
    for (size_t i = 0; i < pool.size(); ++i) {
        if (pool[i] == id) at.push_back(static_cast<int>(i));
    }
    if (at.empty()) return -1;
    if (at.size() > 1) at.erase(std::remove(at.begin(), at.end(), onScreen), at.end());
    return at[static_cast<size_t>(spread(draw) % at.size())];
}

int familyOf(const std::string& id) {
    if (id.empty()) return -1;
    const std::string& known = catalogue::resolveId(id);
    const auto& families = catalogue::pickerFamilies();
    for (size_t f = 0; f < families.size(); ++f) {
        for (const std::string& member : families[f].ids) {
            if (member == known) return static_cast<int>(f);
        }
    }
    return -1;
}

// Whether `intent` leans its step toward the music's energy.
bool leans(const StyleIntent* intent) { return intent != nullptr && intent->energy >= 0.0f && intent->match > 0.0f; }

// One of `found` (pool entries, nearest along the way first), weighted by how near each style's energy is to the
// intent's and by its place along the way, from the intent's draw.
int chooseByEnergy(const std::vector<std::string_view>& pool, const std::vector<int>& found, const StyleIntent& intent) {
    std::vector<double> w(found.size());
    double total = 0.0;
    double along = 1.0;
    const style_energy::Lean lean{intent.energy, intent.match};
    for (size_t k = 0; k < found.size(); ++k) {
        w[k] = along * static_cast<double>(lean.weightOf(pool[static_cast<size_t>(found[k])]));
        total += w[k];
        along *= kAlong;
    }
    if (!(total > 0.0)) return found.front();
    double at = static_cast<double>(spread(intent.draw ^ 0xE7037ED1A0B428DBull) >> 11) * 0x1.0p-53 * total;
    for (size_t k = 0; k < found.size(); ++k) {
        if (at < w[k]) return found[k];
        at -= w[k];
    }
    return found.back();
}

// Leaning: of each of the next kFamilies families after `from`'s that the pool holds a style of, the style nearest the
// music's energy, family by family, appended to `found` (no entry twice).
void familyBest(const std::vector<std::string_view>& pool, const std::string& from, int onScreen, uint64_t draw, Skip skip,
                const StyleIntent& lean, std::vector<int>& found) {
    const auto& families = catalogue::pickerFamilies();
    const int count = static_cast<int>(families.size());
    const int at = familyOf(from);
    int taken = 0;
    for (int k = 1; k <= count && taken < kFamilies; ++k) {
        const int f = ((at + k) % count + count) % count;
        if (f == at) continue;
        int best = -1;
        float bestFar = 2.0f;
        for (const std::string& id : families[static_cast<size_t>(f)].ids) {
            const int i = entryOf(pool, id, onScreen, draw, skip);
            const float far = std::fabs(style_energy::of(id) - lean.energy);
            if (i >= 0 && far < bestFar) {
                bestFar = far;
                best = i;
            }
        }
        if (best < 0) continue;
        ++taken;
        if (std::find(found.begin(), found.end(), best) == found.end()) found.push_back(best);
    }
}

// The next style along the catalogue's order from `from` that the pool holds and is not `from`. With none, and
// `from` listed more than once (a pool of saved looks of one style alone), another of its own entries. Leaning
// (`lean`), one of the next kCandidates along or of the next kFamilies families' nearest styles, by energy.
int progress(const std::vector<std::string_view>& pool, const std::string& from, int onScreen, uint64_t draw,
             Skip skip = {}, const StyleIntent* lean = nullptr) {
    const auto& all = catalogue::allIds();
    const int n = static_cast<int>(all.size());
    if (n == 0) return kKeep;
    const std::string& known = from.empty() ? from : catalogue::resolveId(from);
    int at = -1;
    for (int i = 0; i < n; ++i) {
        if (all[static_cast<size_t>(i)] == known) {
            at = i;
            break;
        }
    }
    std::vector<int> found;
    for (int j = 1; j <= n; ++j) {
        const std::string& next = all[static_cast<size_t>(((at + j) % n + n) % n)];
        if (next == known) continue;
        const int i = entryOf(pool, next, onScreen, draw, skip);
        if (i < 0) continue;
        if (!leans(lean)) return i;
        found.push_back(i);
        if (static_cast<int>(found.size()) == kCandidates) break;
    }
    if (leans(lean)) familyBest(pool, from, onScreen, draw, skip, *lean, found);
    if (!found.empty()) return chooseByEnergy(pool, found, *lean);
    if (skip.bag != nullptr) return kKeep;
    return entriesOf(pool, known) > 1 ? entryOf(pool, known, onScreen, draw) : kKeep;
}

// The first style the pool holds in the family after `from`'s, family by family. Leaning (`lean`), one of the next
// kFamilies families' styles nearest the music's energy, by energy.
int leap(const std::vector<std::string_view>& pool, const std::string& from, int onScreen, uint64_t draw,
         Skip skip = {}, const StyleIntent* lean = nullptr) {
    if (leans(lean)) {
        std::vector<int> found;
        familyBest(pool, from, onScreen, draw, skip, *lean, found);
        if (!found.empty()) return chooseByEnergy(pool, found, *lean);
        return progress(pool, from, onScreen, draw, skip, lean);
    }
    const auto& families = catalogue::pickerFamilies();
    const int count = static_cast<int>(families.size());
    const int at = familyOf(from);
    for (int k = 1; k <= count; ++k) {
        const auto& family = families[static_cast<size_t>(((at + k) % count + count) % count)];
        if (static_cast<int>(&family - families.data()) == at) continue;
        for (const std::string& id : family.ids) {
            const int i = entryOf(pool, id, onScreen, draw, skip);
            if (i >= 0) return i;
        }
    }
    return progress(pool, from, onScreen, draw, skip);
}

// The remembered style's family, `step` styles on from it (wrapping inside the family), the first one the
// pool holds; the remembered style itself when its family has nothing else.
int returnTo(const std::vector<std::string_view>& pool, const StyleIntent& intent, const std::string& from, int onScreen) {
    const int f = familyOf(intent.remembered);
    if (f >= 0) {
        const auto& ids = catalogue::pickerFamilies()[static_cast<size_t>(f)].ids;
        const int n = static_cast<int>(ids.size());
        const std::string& known = catalogue::resolveId(intent.remembered);
        int at = 0;
        for (int i = 0; i < n; ++i) {
            if (ids[static_cast<size_t>(i)] == known) at = i;
        }
        for (int j = 0; j < n; ++j) {
            const int i = entryOf(pool, ids[static_cast<size_t>((at + intent.step + j) % n)], onScreen, intent.draw);
            if (i >= 0) return i;
        }
    }
    const int own = entryOf(pool, intent.remembered, onScreen, intent.draw);
    return own >= 0 ? own : progress(pool, from, onScreen, intent.draw);
}

// The intent's rule over the pool, passing the styles `skip` has played this round.
int rule(const StyleIntent& intent, const std::vector<std::string_view>& pool, int onScreen, Skip skip) {
    // The style on screen: the director's own word for it, else the shell's.
    const bool shown = onScreen >= 0 && onScreen < static_cast<int>(pool.size());
    const std::string from = !intent.from.empty() ? intent.from : (shown ? std::string(pool[static_cast<size_t>(onScreen)]) : std::string());
    if (!intent.progress) {
        // The style stays; a return brings back its own.
        if (intent.kind != StyleIntent::Kind::Return) return kKeep;
        const int own = entryOf(pool, intent.remembered, onScreen, intent.draw);
        return own >= 0 ? own : kKeep;
    }
    switch (intent.kind) {
        case StyleIntent::Kind::Return:
            return intent.remembered.empty() ? progress(pool, from, onScreen, intent.draw) : returnTo(pool, intent, from, onScreen);
        case StyleIntent::Kind::Leap: return leap(pool, from, onScreen, intent.draw, skip, &intent);
        case StyleIntent::Kind::Progress: return progress(pool, from, onScreen, intent.draw, skip, &intent);
        case StyleIntent::Kind::None: break;
    }
    return kNoIntent;
}

}  // namespace

std::vector<std::string_view> poolOf(std::string_view ids) {
    std::vector<std::string_view> out;
    if (ids.empty()) return out;
    while (true) {
        const size_t nl = ids.find('\n');
        std::string_view line = ids.substr(0, nl);
        if (!line.empty() && line.back() == '\r') line.remove_suffix(1);
        out.push_back(line);
        if (nl == std::string_view::npos) break;
        ids.remove_prefix(nl + 1);
    }
    return out;
}

void publishStyleIntent(const StyleIntent& intent) {
    std::lock_guard<std::mutex> guard(gLock);
    gIntent = intent;
}

int pickStyle(std::string_view ids, int onScreen, style_bag::Bag* bag, bool* drop) {
    std::optional<StyleIntent> intent;
    {
        std::lock_guard<std::mutex> guard(gLock);
        intent.swap(gIntent);
    }
    if (!intent) return kNoIntent;
    if (drop != nullptr) *drop = intent->drop;
    return pickFor(*intent, ids, onScreen, bag);
}

int pickFor(const StyleIntent& intent, std::string_view ids, int onScreen, style_bag::Bag* bag) {
    if (intent.kind == StyleIntent::Kind::None) return kNoIntent;
    const std::vector<std::string_view> pool = poolOf(ids);
    if (pool.empty()) return kKeep;
    const bool steps = bag != nullptr && intent.progress &&
                       (intent.kind == StyleIntent::Kind::Progress || intent.kind == StyleIntent::Kind::Leap);
    int pick = kKeep;
    if (steps) {
        // A step along the catalogue passes what played this round (the held-back styles last); a round all played
        // starts the next.
        const std::string_view shown =
            onScreen >= 0 && onScreen < static_cast<int>(pool.size()) ? pool[static_cast<size_t>(onScreen)] : std::string_view{};
        const std::vector<std::string_view> styles = style_bag::Bag::distinct(pool);
        bag->note(shown);
        if (bag->spent(styles, shown)) bag->startRound(styles.size());
        pick = rule(intent, pool, onScreen, Skip{bag, true});
        if (pick < 0) pick = rule(intent, pool, onScreen, Skip{bag, false});
    }
    if (!steps || pick < 0) pick = rule(intent, pool, onScreen, Skip{});
    if (bag != nullptr && pick >= 0 && pick < static_cast<int>(pool.size())) bag->took(pool[static_cast<size_t>(pick)]);
    return pick;
}

void publishLean(const style_energy::Lean& lean) {
    const float target = std::isfinite(lean.target) ? lean.target : -1.0f;
    const float strength = std::isfinite(lean.strength) ? lean.strength : 0.0f;
    std::uint32_t t = 0;
    std::uint32_t s = 0;
    std::memcpy(&t, &target, sizeof t);
    std::memcpy(&s, &strength, sizeof s);
    gLean.store((static_cast<std::uint64_t>(t) << 32) | s, std::memory_order_relaxed);
}

style_energy::Lean publishedLean() {
    const std::uint64_t packed = gLean.load(std::memory_order_relaxed);
    const auto t = static_cast<std::uint32_t>(packed >> 32);
    const auto s = static_cast<std::uint32_t>(packed);
    style_energy::Lean lean;
    std::memcpy(&lean.target, &t, sizeof t);
    std::memcpy(&lean.strength, &s, sizeof s);
    return lean;
}

int drawLeaning(style_bag::Bag& bag, std::string_view ids, int onScreen, const style_energy::Lean& lean) {
    const std::vector<std::string_view> pool = poolOf(ids);
    if (!lean.on()) return bag.pick(pool, onScreen);
    return bag.pick(pool, onScreen, [&lean](std::string_view id) { return lean.weightOf(id); });
}

int autoPick(std::string_view ids, int onScreen, bool directorMoment, uint64_t seed) {
    // Auto's no-repeat bag (viz/director/StyleBag): a draw takes a style not played this round, and a moment's step
    // along the catalogue passes the played ones. Seeded by the play's seed once the director has one, so a play draws
    // its own order.
    auto& shared = style_bag::detail::shared();
    std::lock_guard<std::mutex> lock(shared.lock);
    if (seed != 0 && seed != shared.seed) {
        shared.seed = seed;
        shared.bag.reseed(seed);
    }
    if (directorMoment) {
        shared.momentPool.assign(ids.data(), ids.size());
        bool drop = false;
        const int pick = pickStyle(ids, onScreen, &shared.bag, &drop);
        if (pick != kNoIntent) {
            // The moment this pick answers names the change the shell marks next: another renderer's take since then
            // (a Cast fallback's) does not.
            transition_choice::noteMoment(drop);
            return pick;
        }
    }
    return drawLeaning(shared.bag, ids, onScreen, publishedLean());
}

std::string foresee(const StyleIntent& intent, const std::string& busy) {
    if (intent.kind == StyleIntent::Kind::None) return {};
    std::string ids;
    style_bag::Bag bag;
    {
        auto& shared = style_bag::detail::shared();
        std::unique_lock<std::mutex> lock(shared.lock, std::try_to_lock);
        if (!lock.owns_lock()) return busy;
        if (shared.momentPool.empty()) return {};
        ids = shared.momentPool;
        bag = shared.bag;
    }
    const std::vector<std::string_view> pool = poolOf(ids);
    // The style on screen is the director's word for it, as the moment's pick will read it.
    int onScreen = -1;
    for (size_t i = 0; i < pool.size(); ++i) {
        if (!intent.from.empty() && pool[i] == intent.from) {
            onScreen = static_cast<int>(i);
            break;
        }
    }
    const int pick = pickFor(intent, ids, onScreen, &bag);
    if (pick < 0 || pick >= static_cast<int>(pool.size()) || pick == onScreen) return {};
    std::string id(pool[static_cast<size_t>(pick)]);
    // Off since that pool was drawn (quarantined on this driver): the moment's own pool will not hold it either.
    if (auto_plan::refused({}).count(id) != 0) return {};
    return id;
}

}  // namespace geode::viz::director
