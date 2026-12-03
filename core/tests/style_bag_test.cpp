// Host test of Auto's no-repeat bag (viz/director/StyleBag) and the pool it draws from (viz/director/AutoPlan): no
// style comes back until every other in the pool has played, and the last of a round is held back from the next's
// start; a style the entitlement refuses or this driver quarantined is never in the pool; the same seed draws the
// same order; saved looks of one style are that style; the director's step along the catalogue passes the styles
// played this round (viz/director/DirectorStyle) and joins it.
#include <cstdint>
#include <cstdio>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "viz/director/AutoPlan.hpp"
#include "viz/director/DirectorStyle.hpp"
#include "viz/director/StyleBag.hpp"
#include "viz/director/StyleEnergy.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"

namespace energy = geode::viz::style_energy;
namespace plan = geode::viz::auto_plan;
namespace bag = geode::viz::style_bag;
namespace catalogue = geode::viz::catalogue;
namespace director = geode::viz::director;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

std::vector<std::string_view> views(const std::vector<std::string>& ids) { return {ids.begin(), ids.end()}; }

std::vector<std::string> styles(int n) {
    std::vector<std::string> out;
    for (int i = 0; i < n; ++i) out.push_back("style" + std::to_string(i));
    return out;
}

// Draws `count` picks as the shell would: each pick goes on screen.
std::vector<std::string> draws(bag::Bag& b, const std::vector<std::string>& pool, int count, int onScreen = 0) {
    std::vector<std::string> out;
    const auto lines = views(pool);
    for (int i = 0; i < count; ++i) {
        onScreen = b.pick(lines, onScreen);
        out.push_back(pool[static_cast<size_t>(onScreen)]);
    }
    return out;
}

void testNoRepeatUntilThePoolHasPlayed() {
    const auto pool = styles(12);
    bag::Bag b(7);
    const auto picks = draws(b, pool, 11 + 11 * 5);
    // The style on screen when Auto starts counts as played: eleven picks are the other eleven.
    std::set<std::string> first(picks.begin(), picks.begin() + 11);
    check(first.size() == 11 && first.count(pool[0]) == 0, "a round draws every other style once");
    for (size_t at = 11; at + 12 <= picks.size(); at += 12) {
        const std::set<std::string> round(picks.begin() + static_cast<long>(at), picks.begin() + static_cast<long>(at) + 12);
        check(round.size() == 12, "each later round draws every style once");
    }
    // The last quarter of a round is held back from the start of the next.
    for (size_t at = 11; at + 3 <= picks.size(); at += 12) {
        const std::set<std::string> tail(picks.begin() + static_cast<long>(at) - 3, picks.begin() + static_cast<long>(at));
        for (size_t k = at; k < at + 3 && k < picks.size(); ++k) check(tail.count(picks[k]) == 0, "a round's last styles never open the next");
    }
    for (size_t k = 1; k < picks.size(); ++k) check(picks[k] != picks[k - 1], "never the style on screen");
}

void testSeeded() {
    const auto pool = styles(9);
    bag::Bag a(42);
    bag::Bag again(42);
    bag::Bag other(43);
    const auto one = draws(a, pool, 40);
    check(one == draws(again, pool, 40), "the same seed draws the same order");
    check(one != draws(other, pool, 40), "another seed another");
}

void testRefusedAndQuarantinedNeverDrawn() {
    const auto all = styles(8);
    const std::vector<std::string> locked{"style2", "style5"};
    plan::markOff("style6");
    const auto refused = plan::refused(locked);
    check(refused.count("style2") == 1 && refused.count("style5") == 1 && refused.count("style6") == 1, "the pool refuses the locked and the quarantined");
    const plan::Pool pool = plan::pool(all, refused, "style0", {"style6", "style3"}, -1, plan::kDrawStyles | plan::kDrawPresets);
    bag::Bag b(3);
    const auto lines = director::poolOf(pool.ids);
    int onScreen = pool.onScreen;
    for (int i = 0; i < 200; ++i) {
        onScreen = b.pick(lines, onScreen);
        const std::string_view id = lines[static_cast<size_t>(onScreen)];
        check(id != "style2" && id != "style5" && id != "style6", "a locked or quarantined style is never drawn");
    }
}

void testSavedLooksAreTheirStyle() {
    // Two saved looks of style1 and the styles: style1 is one style of three.
    const std::vector<std::string> pool{"style0", "style1", "style2", "style1"};
    bag::Bag b(11);
    std::vector<std::string> picks = draws(b, pool, 2, 0);
    check(std::set<std::string>(picks.begin(), picks.end()).size() == 2 && picks[0] != "style0" && picks[1] != "style0",
          "two saved looks of one style do not make it come back twice a round");
    // A pool of one style's looks alone steps between them.
    const std::vector<std::string> looks{"style4", "style4", "style4"};
    const auto lines = views(looks);
    int onScreen = 0;
    for (int i = 0; i < 6; ++i) {
        const int next = b.pick(lines, onScreen);
        check(next >= 0 && next != onScreen, "one style's looks: another of them");
        onScreen = next;
    }
    check(b.pick({}, -1) == -1, "an empty pool draws nothing");
}

void testDirectorStepsPassThePlayed() {
    const auto& all = catalogue::allIds();
    check(all.size() > 6, "the catalogue lists styles");
    std::vector<std::string> some(all.begin(), all.begin() + 6);
    std::string text;
    for (const auto& id : some) text += (text.empty() ? "" : "\n") + id;
    director::StyleIntent step;
    step.kind = director::StyleIntent::Kind::Progress;
    step.from = some[0];
    bag::Bag b(5);
    b.note(some[1]);
    check(director::pickFor(step, text, 0, &b) == 2, "a step along the catalogue passes a style played this round");
    check(b.played(some[2]), "and the style it lands on joins the round");
    check(director::pickFor(step, text, 0) == 1, "without the bag, the next along as before");
    for (const auto& id : some) b.note(id);
    const int again = director::pickFor(step, text, 0, &b);
    check(again > 0, "a round all played starts the next");
    director::StyleIntent back;
    back.kind = director::StyleIntent::Kind::Return;
    back.from = some[3];
    back.remembered = some[0];
    bag::Bag fresh(5);
    fresh.note(some[0]);
    const int ret = director::pickFor(back, text, 3, &fresh);
    check(ret == director::pickFor(back, text, 3), "a return brings its own family back whatever has played");
}

// The review's probe (seeds 1, 7, 99): the held-back quarter only holds the start of a round, so the same
// styles do not close every round.
void testHeldBackOnlyOpensTheRound() {
    const auto pool = styles(12);
    for (const std::uint64_t seed : {1ull, 7ull, 99ull}) {
        bag::Bag b(seed);
        const auto picks = draws(b, pool, 11 + 12 * 8);
        std::set<std::string> closers;
        for (size_t at = 11; at + 12 <= picks.size(); at += 12) {
            closers.insert(picks.begin() + static_cast<long>(at) + 9, picks.begin() + static_cast<long>(at) + 12);
        }
        check(closers.size() > 3, "seed " + std::to_string(seed) + ": rounds close on different styles");
    }
}

// The review's probe: after a timer round, the director's steps along the catalogue play every style once before
// one comes back, held-back ones included, rather than walking the catalogue again unfiltered.
void testDirectorStepsPlayARoundThrough() {
    const auto& all = catalogue::allIds();
    std::vector<std::string> some(all.begin(), all.begin() + 12);
    std::string text;
    for (const auto& id : some) text += (text.empty() ? "" : "\n") + id;
    const auto lines = director::poolOf(text);
    bag::Bag b(5);
    int on = 0;
    for (int i = 0; i < 11; ++i) on = b.pick(lines, on);  // the round the style on screen opened, played through
    // Director steps, then steps and timer draws taking turns: a style comes back only once every style has played
    // since the round it last played in began.
    std::set<int> round;
    bool repeatsEarly = false;
    for (int k = 0; k < 60; ++k) {
        int p = -1;
        if (k < 24 || k % 2 == 0) {
            director::StyleIntent s;
            s.kind = director::StyleIntent::Kind::Progress;
            s.from = std::string(lines[static_cast<size_t>(on)]);
            p = director::pickFor(s, text, on, &b);
        } else {
            p = b.pick(lines, on);
        }
        check(p >= 0 && p != on, "a step always moves on");
        if (p < 0) break;
        on = p;
        if (round.count(on) != 0) {
            repeatsEarly = repeatsEarly || round.size() < 12;
            round.clear();
        }
        round.insert(on);
    }
    check(!repeatsEarly, "no style twice before the round has played through");
}

// Auto's draw pool as the shell builds it: every style the random draw takes (Catalogue's AutoDraw), one a line.
std::string autoDrawPool() {
    std::string text;
    for (const auto& id : catalogue::allIds()) {
        if (catalogue::has(catalogue::Trait::AutoDraw, id)) text += (text.empty() ? "" : "\n") + id;
    }
    return text;
}

// Of the first `count` draws of each of `plays` seeded plays, leaning toward `lean`: the share in `tier`, and the mean
// energy.
struct Drawn {
    float share = 0.0f;
    float mean = 0.0f;
};
Drawn drawnOver(const std::string& text, int plays, int count, const energy::Lean& lean, energy::Tier tier) {
    const auto lines = director::poolOf(text);
    int in = 0;
    float sum = 0.0f;
    for (int s = 1; s <= plays; ++s) {
        bag::Bag b(static_cast<std::uint64_t>(s));
        int on = 0;
        for (int i = 0; i < count; ++i) {
            on = director::drawLeaning(b, text, on, lean);
            const float e = energy::of(lines[static_cast<size_t>(on)]);
            sum += e;
            in += energy::tierOf(e) == tier ? 1 : 0;
        }
    }
    const float n = static_cast<float>(plays * count);
    return {static_cast<float>(in) / n, sum / n};
}

// Match energy: over many seeded plays, Auto's draws at a drop bring up intense styles about twice as often as its
// plain draws, and in a breakdown calm ones; the round still plays every style once before one comes back, and with
// no energy (no tempo, no Form, the director off) the draws are the plain bag's, pick for pick.
void testEnergyLeansTheDraw() {
    const std::string text = autoDrawPool();
    const auto lines = director::poolOf(text);
    check(lines.size() > 100, "the catalogue's draw pool");
    const float match = geode::viz::director::defaultTuning()[geode::viz::director::Tune::EnergyMatch];
    const energy::Lean drop{0.9f, match};
    const energy::Lean breakdown{0.15f, match};
    constexpr int kPlays = 200;
    const Drawn plainHot = drawnOver(text, kPlays, 8, {}, energy::Tier::Intense);
    const Drawn plainCalm = drawnOver(text, kPlays, 8, {}, energy::Tier::Calm);
    const Drawn hot = drawnOver(text, kPlays, 8, drop, energy::Tier::Intense);
    const Drawn calm = drawnOver(text, kPlays, 8, breakdown, energy::Tier::Calm);
    std::printf("energy lean: intense %.3f (plain %.3f), calm %.3f (plain %.3f)\n", static_cast<double>(hot.share), static_cast<double>(plainHot.share), static_cast<double>(calm.share), static_cast<double>(plainCalm.share));
    check(hot.share > 1.35f * plainHot.share, "a drop's draws bring up intense styles (" + std::to_string(hot.share) + " of them, plain " +
                                                 std::to_string(plainHot.share) + ")");
    check(calm.share > 1.35f * plainCalm.share, "a breakdown's draws bring up calm ones (" + std::to_string(calm.share) + ", plain " +
                                                   std::to_string(plainCalm.share) + ")");
    check(hot.mean > plainHot.mean + 0.04f && calm.mean < plainHot.mean - 0.04f, "hotter at a drop, calmer in a breakdown (" +
                                                                                     std::to_string(hot.mean) + ", " + std::to_string(calm.mean) +
                                                                                     ", plain " + std::to_string(plainHot.mean) + ")");
    // A weighting, not a filter: a far style still comes up in the first draws now and then.
    int farDrawn = 0;
    for (int s = 1; s <= kPlays; ++s) {
        bag::Bag b(static_cast<std::uint64_t>(s));
        const int on = director::drawLeaning(b, text, 0, drop);
        if (energy::tierOf(energy::of(lines[static_cast<size_t>(on)])) == energy::Tier::Calm) ++farDrawn;
    }
    check(farDrawn > 0, "a calm style is still drawn at a drop now and then (" + std::to_string(farDrawn) + " of " + std::to_string(kPlays) + ")");
    // The round holds: every style once before one comes back, the drop's lean on throughout.
    bag::Bag b(17);
    std::set<int> round;
    int on = 0;
    round.insert(on);
    for (size_t i = 0; i + 1 < lines.size(); ++i) {
        on = director::drawLeaning(b, text, on, drop);
        check(round.insert(on).second, "no style twice in a round while the draw leans");
    }
    check(round.size() == lines.size(), "the round played every style");
    // No energy: the plain bag's draws.
    bag::Bag a(23);
    bag::Bag same(23);
    int x = 0;
    int y = 0;
    bool equal = true;
    for (int i = 0; i < 300; ++i) {
        x = a.pick(lines, x);
        y = director::drawLeaning(same, text, y, {});
        equal = equal && x == y;
    }
    check(equal, "with no energy the draws are the plain bag's");
}

void testOverriddenIsNotRefused() {
    plan::markOff("style7");
    const auto refused = plan::refused({}, {"style7"});
    check(refused.count("style7") == 0, "a quarantined style the user's own shader draws is not refused");
    check(plan::refused({}, {}).count("style7") == 1, "without an override it is");
}

}  // namespace

int main() {
    testHeldBackOnlyOpensTheRound();
    testDirectorStepsPlayARoundThrough();
    testOverriddenIsNotRefused();
    testNoRepeatUntilThePoolHasPlayed();
    testSeeded();
    testRefusedAndQuarantinedNeverDrawn();
    testSavedLooksAreTheirStyle();
    testDirectorStepsPassThePlayed();
    testEnergyLeansTheDraw();
    if (failures != 0) {
        std::printf("style_bag_test: %d failed\n", failures);
        return 1;
    }
    std::printf("style_bag_test: all passed\n");
    return 0;
}
