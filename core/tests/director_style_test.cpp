// Host test of Auto's style at a director moment (viz/director/DirectorStyle): the owner's "make it morph and
// progress, but nothing hardcoded". A returning section brings back a style of its own family stepped on by
// its returns; a new section steps to the next style along the catalogue; a drop that opens a new section
// leaps to the next family; with Styles progress off a return brings back its own style and anything else
// keeps the style on screen. Never a random draw while an intent waits; a timer tick (no intent) still draws.
// Built by CI (.github/workflows/native-host-tests.yml) with DirectorStyle.cpp and the catalogue.
#include <cstdint>
#include <cstdio>
#include <set>
#include <string>
#include <vector>

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/director/DirectorStyle.hpp"
#include "viz/director/StyleEnergy.hpp"

namespace catalogue = geode::viz::catalogue;
namespace energy = geode::viz::style_energy;
namespace director = geode::viz::director;
using Intent = director::StyleIntent;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL %s\n", what.c_str());
        ++failures;
    }
}

std::string lines(const std::vector<std::string>& ids) {
    std::string out;
    for (size_t i = 0; i < ids.size(); ++i) {
        if (i > 0) out += '\n';
        out += ids[i];
    }
    return out;
}

// The first picker family with at least three styles, so a family can be stepped through.
const catalogue::PickerFamily& bigFamily() {
    for (const auto& f : catalogue::pickerFamilies()) {
        if (f.ids.size() >= 3) return f;
    }
    return catalogue::pickerFamilies().front();
}

Intent intent(Intent::Kind kind, const std::string& from, const std::string& remembered = {}, int step = 0, bool progress = true) {
    Intent i;
    i.kind = kind;
    i.from = from;
    i.remembered = remembered;
    i.step = step;
    i.progress = progress;
    return i;
}

void testProgressIsTheNextAlongTheCatalogue() {
    const auto& all = catalogue::allIds();
    check(all.size() > 4, "the catalogue lists styles");
    const std::string pool = lines(all);
    for (size_t i = 0; i + 1 < all.size(); i += 7) {
        const int pick = director::pickFor(intent(Intent::Kind::Progress, all[i]), pool, static_cast<int>(i));
        check(pick == static_cast<int>(i + 1), "a new section steps to the next style along the catalogue (" + all[i] + ")");
    }
    const int last = static_cast<int>(all.size()) - 1;
    check(director::pickFor(intent(Intent::Kind::Progress, all.back()), pool, last) == 0, "and wraps at the end");
    // The pool is the shell's: a style it leaves out (locked, or not in Auto's draw) is passed over.
    std::vector<std::string> some = {all[0], all[3], all[5]};
    check(director::pickFor(intent(Intent::Kind::Progress, all[0]), lines(some), 0) == 1, "past styles the pool does not hold");
    check(director::pickFor(intent(Intent::Kind::Progress, all[4]), lines(some), -1) == 2, "from a style the pool does not hold, the next it does");
}

void testReturnStepsThroughItsOwnFamily() {
    const auto& fam = bigFamily();
    check(fam.ids.size() >= 3, "a family of three or more");
    std::vector<std::string> pool = catalogue::allIds();
    const std::string text = lines(pool);
    const auto indexOf = [&](const std::string& id) {
        for (size_t i = 0; i < pool.size(); ++i) {
            if (pool[i] == id) return static_cast<int>(i);
        }
        return -1;
    };
    const std::string& first = fam.ids[0];
    // A style of another family on screen when the section comes back.
    std::string elsewhere;
    for (const auto& f : catalogue::pickerFamilies()) {
        if (f.name != fam.name && !f.ids.empty()) elsewhere = f.ids.front();
    }
    check(!elsewhere.empty(), "another family to come back from");
    for (int step = 1; step <= 3; ++step) {
        const std::string& want = fam.ids[static_cast<size_t>(step) % fam.ids.size()];
        const int pick = director::pickFor(intent(Intent::Kind::Return, elsewhere, first, step), text, indexOf(elsewhere));
        check(pick == indexOf(want), "return " + std::to_string(step) + " steps " + std::to_string(step) + " on in the remembered style's family");
    }
    // Only the remembered style left in its family: it comes back itself.
    const std::vector<std::string> alone = {elsewhere, first};
    check(director::pickFor(intent(Intent::Kind::Return, elsewhere, first, 1), lines(alone), 0) == 1, "a family of one in the pool brings its own style back");
}

void testLeapIsTheNextFamily() {
    const auto& families = catalogue::pickerFamilies();
    check(families.size() >= 2, "two families or more");
    const std::string pool = lines(catalogue::allIds());
    const std::string from = families[0].ids.front();
    const int pick = director::pickFor(intent(Intent::Kind::Leap, from), pool, 0);
    check(pick >= 0 && catalogue::allIds()[static_cast<size_t>(pick)] == families[1].ids.front(), "a drop into a new section leaps to the next family's first style");
}

void testStay() {
    const auto& all = catalogue::allIds();
    const std::string pool = lines(all);
    check(director::pickFor(intent(Intent::Kind::Progress, all[2], {}, 0, false), pool, 2) == director::kKeep, "Styles progress off: a new section keeps the style");
    check(director::pickFor(intent(Intent::Kind::Leap, all[2], {}, 0, false), pool, 2) == director::kKeep, "and a drop too");
    check(director::pickFor(intent(Intent::Kind::Return, all[2], all[5], 2, false), pool, 2) == 5, "a return brings back its own style");
}

Intent drawn(Intent i, uint64_t draw) {
    i.draw = draw;
    return i;
}

// A style can be in Auto's pool once per saved look of it, every entry under its one id. A moment that lands on it
// draws one of them from the intent (the play's seed and the moment), never the one playing; with only that
// style's looks in the pool a new section or a drop still puts up another of them.
void testSeveralEntriesOfOneStyleAreDrawn() {
    const auto& all = catalogue::allIds();
    check(all.size() > 2, "the catalogue lists several styles");
    if (all.size() <= 2) return;
    const int at = static_cast<int>(all.size() / 2);
    const std::string multi = all[static_cast<size_t>(at)];

    const std::string only = lines(std::vector<std::string>(5, multi));
    std::set<int> seen;
    for (uint64_t draw = 0; draw < 16; ++draw) {
        const int pick = director::pickFor(drawn(intent(Intent::Kind::Progress, multi), draw), only, 2);
        check(pick >= 0 && pick < 5 && pick != 2, "a new section on one style's entries alone puts up another entry");
        seen.insert(pick);
        const int leapt = director::pickFor(drawn(intent(Intent::Kind::Leap, multi), draw), only, 2);
        check(leapt >= 0 && leapt < 5 && leapt != 2, "and a drop too");
        const int back = director::pickFor(drawn(intent(Intent::Kind::Return, multi, multi, 1), draw), only, 2);
        check(back >= 0 && back < 5 && back != 2, "and a return");
    }
    check(seen.size() > 1, "not the same entry at every moment");
    check(director::pickFor(drawn(intent(Intent::Kind::Progress, multi), 9), only, 2) ==
              director::pickFor(drawn(intent(Intent::Kind::Progress, multi), 9), only, 2),
          "the same draw lands on the same entry, so an export draws as the screen");

    // Auto's pool with styles and several entries of one: a step onto it from the style before it.
    std::vector<std::string> mixed;
    for (const auto& id : all) {
        if (id != multi) mixed.push_back(id);
    }
    const size_t styles = mixed.size();
    for (int i = 0; i < 4; ++i) mixed.push_back(multi);
    const int count = static_cast<int>(all.size());
    const std::string& before = all[static_cast<size_t>((at - 1 + count) % count)];
    int shown = -1;
    for (size_t i = 0; i < styles; ++i) {
        if (mixed[i] == before) shown = static_cast<int>(i);
    }
    std::set<int> landed;
    for (uint64_t draw = 0; draw < 16; ++draw) {
        const int pick = director::pickFor(drawn(intent(Intent::Kind::Progress, before), draw), lines(mixed), shown);
        check(pick >= static_cast<int>(styles) && pick < static_cast<int>(mixed.size()), "the step after " + before + " lands on one of its entries");
        landed.insert(pick);
    }
    check(landed.size() > 1, "on one drawn from the moment, not always the first entry");
}

Intent leaning(Intent i, float energy, float match = 0.8f) {
    i.energy = energy;
    i.match = match;
    return i;
}

// Match energy: a moment's step leans toward the music's energy. Over every style on screen and many draws, a step at
// a drop's energy lands hotter than the plain next style and a breakdown's calmer, each in its own family or one of
// the next few (a step, never a jump); a drop's leap lands on a hotter family's style; with no energy, or none asked
// (match 0), every step is the plain one, as before.
void testAStepLeansTowardTheMusicsEnergy() {
    const auto& all = catalogue::allIds();
    const std::string pool = lines(all);
    const int n = static_cast<int>(all.size());
    const int families = static_cast<int>(catalogue::pickerFamilies().size());
    const auto familyIndex = [](const std::string& id) {
        const auto& fs = catalogue::pickerFamilies();
        for (size_t f = 0; f < fs.size(); ++f) {
            for (const auto& member : fs[f].ids) {
                if (member == id) return static_cast<int>(f);
            }
        }
        return -1;
    };
    float plain = 0.0f;
    float hot = 0.0f;
    float calm = 0.0f;
    float leapPlain = 0.0f;
    float leapHot = 0.0f;
    int steps = 0;
    bool near = true;
    bool same = true;
    for (int i = 0; i < n; ++i) {
        for (uint64_t draw = 1; draw <= 6; ++draw) {
            const Intent step = drawn(intent(Intent::Kind::Progress, all[static_cast<size_t>(i)]), draw * 977u + static_cast<uint64_t>(i));
            const int p = director::pickFor(step, pool, i);
            const int h = director::pickFor(leaning(step, director::kDropEnergy), pool, i);
            const int c = director::pickFor(leaning(step, 0.15f), pool, i);
            same = same && director::pickFor(leaning(step, -1.0f), pool, i) == p && director::pickFor(leaning(step, 0.9f, 0.0f), pool, i) == p;
            for (const int k : {h, c}) {
                const int along = (familyIndex(all[static_cast<size_t>(k)]) - familyIndex(all[static_cast<size_t>(i)]) + families) % families;
                near = near && k != i && along <= director::kFamilies;
            }
            plain += energy::of(all[static_cast<size_t>(p)]);
            hot += energy::of(all[static_cast<size_t>(h)]);
            calm += energy::of(all[static_cast<size_t>(c)]);
            Intent jump = step;
            jump.kind = Intent::Kind::Leap;
            leapPlain += energy::of(all[static_cast<size_t>(director::pickFor(jump, pool, i))]);
            leapHot += energy::of(all[static_cast<size_t>(director::pickFor(leaning(jump, director::kDropEnergy), pool, i))]);
            ++steps;
        }
    }
    plain /= static_cast<float>(steps);
    hot /= static_cast<float>(steps);
    calm /= static_cast<float>(steps);
    leapPlain /= static_cast<float>(steps);
    leapHot /= static_cast<float>(steps);
    check(hot > plain + 0.05f, "a drop's step lands hotter (" + std::to_string(hot) + " vs " + std::to_string(plain) + ")");
    check(calm < plain - 0.05f, "a breakdown's step lands calmer (" + std::to_string(calm) + " vs " + std::to_string(plain) + ")");
    check(leapHot > leapPlain + 0.1f, "a drop's leap lands on a hotter style (" + std::to_string(leapHot) + " vs " + std::to_string(leapPlain) + ")");
    check(near, "a leaning step lands in its own family or one of the next few: a step, never a jump");
    std::printf("director step energy: plain %.3f, drop %.3f, breakdown %.3f; leap plain %.3f, drop %.3f\n", static_cast<double>(plain), static_cast<double>(hot), static_cast<double>(calm), static_cast<double>(leapPlain), static_cast<double>(leapHot));
    check(same, "no energy, or no match asked: the plain step");
    // The same intent lands on the same style: an export draws as the screen.
    const Intent once = leaning(drawn(intent(Intent::Kind::Progress, all[5]), 42), 0.2f);
    check(director::pickFor(once, pool, 5) == director::pickFor(once, pool, 5), "seeded by the moment's draw");
    // The lean Auto's timer draws by, published whole (target and strength in one word).
    check(!director::publishedLean().on(), "nothing published: no lean");
    director::publishLean({0.3f, 0.8f});
    check(director::publishedLean().target == 0.3f && director::publishedLean().strength == 0.8f, "a lean published is read back whole");
    director::publishLean({});
    check(!director::publishedLean().on(), "and none again");
}

void testTheSlot() {
    const auto& all = catalogue::allIds();
    const std::string pool = lines(all);
    check(director::pickStyle(pool, 0) == director::kNoIntent, "no intent waiting: Auto draws as it always has");
    director::publishStyleIntent(intent(Intent::Kind::Progress, all[0]));
    check(director::pickStyle(pool, 0) == 1, "a published intent is read");
    check(director::pickStyle(pool, 1) == director::kNoIntent, "once");
    director::publishStyleIntent(intent(Intent::Kind::None, all[0]));
    check(director::pickStyle(pool, 0) == director::kNoIntent, "an intent of no kind leaves Auto's draw");
    check(director::pickFor(intent(Intent::Kind::Progress, all[0]), "", -1) == director::kKeep, "an empty pool keeps the style");
}

}  // namespace

int main() {
    testProgressIsTheNextAlongTheCatalogue();
    testReturnStepsThroughItsOwnFamily();
    testLeapIsTheNextFamily();
    testStay();
    testSeveralEntriesOfOneStyleAreDrawn();
    testTheSlot();
    testAStepLeansTowardTheMusicsEnergy();
    if (failures) {
        std::printf("director_style_test: %d failed\n", failures);
        return 1;
    }
    std::printf("director_style_test: all passed\n");
    return 0;
}
