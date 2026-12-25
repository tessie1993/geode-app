#pragma once
#include <cstdint>
#include <set>
#include <string>
#include <vector>

// Randomize everything: the two-circle gesture's action (Settings › Behaviour › Gestures). A new
// style and a look for it. Pure: no GL, no JNI, so the host tests build it (core/tests/randomize_all_test.cpp).
//
// WHY native: which style and which look are decisions; the shell only gathers what it alone knows (the styles the
// entitlement locks, the looks it holds) and applies the pick through its usual gates.
//
// pick() chooses the style, among every catalogue style the shell did not name as locked
// (pro/FreeTier through FeatureGate.allowsStyle, the rule Auto's draw and the stage's swipe use),
// never the one on screen while another is open. On that style it chooses a look: a saved or bundled
// preset made for it when one exists.
namespace geode::viz::randomize_all {

struct Pick {
    std::string style;  // empty when no style is open
    int look = -1;      // index into the looks the shell listed, or -1 for none
};

// lookStyles[i] is the style id the shell's i-th look (preset) was made for, in its own order.
Pick pick(uint64_t seed, const std::string& current, const std::set<std::string>& lockedStyles,
          const std::vector<std::string>& lookStyles);

}  // namespace geode::viz::randomize_all
