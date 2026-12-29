// Host-side checks for Randomize everything (core/viz/panel/RandomizeAll), the two-circle gesture's "Randomize
// everything": the style and look it picks. Built and
// run by CI (.github/workflows/native-host-tests.yml, "Randomize everything host tests") with the system compiler; no GL.
#include <cstdio>
#include <set>
#include <string>
#include <vector>

#include "api/geode_api.h"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/panel/RandomizeAll.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

// Every style but one family's opener and the loose shaders locked, roughly a free user's catalogue.
std::set<std::string> lockAllBut(const std::set<std::string>& open) {
    std::set<std::string> locked;
    for (const auto& id : catalogue::allIds()) {
        if (!open.count(id)) locked.insert(id);
    }
    return locked;
}

void samePickForTheSameSeed() {
    const std::vector<std::string> looks = {catalogue::allIds()[0], catalogue::allIds()[1], catalogue::allIds()[0]};
    for (uint64_t seed = 0; seed < 64; ++seed) {
        const auto a = randomize_all::pick(seed, "", {}, looks);
        const auto b = randomize_all::pick(seed, "", {}, looks);
        check(a.style == b.style && a.look == b.look, "pick is a function of its seed");
    }
    std::set<std::string> seen;
    for (uint64_t seed = 0; seed < 400; ++seed) seen.insert(randomize_all::pick(seed, "", {}, {}).style);
    check(seen.size() > 50, "different seeds reach many styles");
}

void neverALockedStyle() {
    std::set<std::string> open;
    for (const auto& family : catalogue::families()) open.insert(family.opener());
    open.insert("neon_chrome_sea");
    const auto locked = lockAllBut(open);
    for (uint64_t seed = 0; seed < 2000; ++seed) {
        const auto picked = randomize_all::pick(seed, "", locked, {});
        check(open.count(picked.style) == 1, "picked an open style, not " + picked.style);
    }
    // Everything locked: nothing to pick, and the ABI says so.
    std::set<std::string> all(catalogue::allIds().begin(), catalogue::allIds().end());
    check(randomize_all::pick(7, "", all, {}).style.empty(), "no style when every style is locked");
    std::string lockedText;
    for (const auto& id : all) lockedText += id + "\n";
    char style[64] = "x";
    int look = 5;
    check(geode_randomize_all_pick(7, "", lockedText.c_str(), "", style, sizeof style, &look) == 0,
          "ABI: 0 when every style is locked");
    check(style[0] == '\0' && look == -1, "ABI: empty style, no look");
}

void notTheStyleOnScreen() {
    const std::string current = catalogue::families()[0].opener();
    const std::string other = catalogue::families()[1].opener();
    const auto locked = lockAllBut({current, other});
    for (uint64_t seed = 0; seed < 200; ++seed) {
        check(randomize_all::pick(seed, current, locked, {}).style == other, "randomize everything leaves the style on screen");
    }
    // The only open style is the one on screen: it stays, the look still moves.
    check(randomize_all::pick(3, current, lockAllBut({current}), {}).style == current, "the only open style is kept");
}

void aLookMadeForTheStyle() {
    const auto& ids = catalogue::allIds();
    const std::vector<std::string> looks = {ids[0], ids[1], ids[0], ids[2]};
    const auto locked = lockAllBut({ids[0], ids[1], ids[2], ids[3]});
    std::set<int> used;
    for (uint64_t seed = 0; seed < 400; ++seed) {
        const auto picked = randomize_all::pick(seed, "", locked, looks);
        if (picked.style == ids[3]) {
            check(picked.look == -1, "no look for a style none was made for");
        } else {
            check(picked.look >= 0 && looks[static_cast<size_t>(picked.look)] == picked.style, "the look fits the style");
            used.insert(picked.look);
        }
    }
    check(used.count(0) && used.count(2), "every look made for a style can be drawn");
}

}  // namespace

int main() {
    samePickForTheSameSeed();
    neverALockedStyle();
    notTheStyleOnScreen();
    aLookMadeForTheStyle();
    if (failures == 0) std::printf("randomize_all_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
