// Host-side checks for core/viz/looks/LookSnapshot: the look the shell hands a renderer whole (geode_viz_set_look,
// geode_stage_set_look) and the latch that passes on only the parts that differ.
//
// What is pinned: the first look is every part, and so is the first on a new latch (a renderer made again);
// the same look again is nothing, even as new copies of equal params and tuning; each part is told apart;
// the latch keeps the look last taken; the defaults a renderer starts
// on are the ones the shell reads; the preset morph is held to what the user may set;
// a look's params wait for its style and come in with it, params set meanwhile included (WaitingParams).
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <string>

#include "viz/looks/LookSnapshot.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

LookSnapshot lookAt(float value) {
    LookSnapshot l;
    l.sceneId = "tunnel";
    l.params = {value, 0.5f};
    l.tuning = {0.5f};
    return l;
}

void parts() {
    LookLatch latch;
    check(latch.take(lookAt(77.0f)) == kLookAll, "the first look is every part");
    check(latch.take(lookAt(77.0f)) == 0, "the same look again, as new copies, is nothing");
    check(latch.take(lookAt(93.0f)) == kLookParams, "only the part that differs");
    LookSnapshot next = lookAt(93.0f);
    next.sceneId = "bloom";
    check(latch.take(next) == kLookScene, "a new scene");
    next.reducedMotion = true;
    next.tuning = {0.75f};
    check(latch.take(next) == (kLookReducedMotion | kLookTuning), "reduced motion and tuning");
    next.tuning.clear();
    check(latch.take(next) == kLookTuning, "back to the engine's tuning");
    next.knobs = "styleknobs|2\nbloom|speed=1";
    check(latch.take(next) == kLookKnobs && latch.take(next) == 0, "a turned knob, and the same text again");
    next.knobs.clear();
    check(latch.take(next) == kLookKnobs, "back to rest");
    check(latch.look().sceneId == "bloom" && latch.look().reducedMotion && latch.look().tuning.empty(), "and it keeps the look last taken");

    LookLatch remade;
    check(remade.take(latch.look()) == kLookAll, "a renderer made again gets the whole look");
}

void defaults() {
    const LookSnapshot first;
    check(first.sceneId == kFirstSceneId && first.params.empty() && first.tuning.empty() && !first.reducedMotion,
          "an unset look is the renderer's first one");
    check(lookDefaultsText() == "neon_chrome_sea\n0.6\n0.12\n20\n30\n8\n",
          "the shell reads scene, rise, fall, both timers and the morph's top, a line each");
}

void clamps() {
    check(clampPresetMorphSec(2.5f) == 2.5f, "a glide in range is kept");
    check(clampPresetMorphSec(40.0f) == kPresetMorphSecMax, "too long a glide is the longest");
    check(clampPresetMorphSec(0.0f) == 0.0f && clampPresetMorphSec(-1.0f) == 0.0f, "none or less is none");
    check(clampPresetMorphSec(std::nanf("")) == 0.0f, "NaN is none");
}

// Red against: params that reach the renderer before their style, or that params set in between overtake.
void paramsComeWithTheirStyle() {
    WaitingParams<int> waiting;
    int asked = 1;
    waiting.set(2, asked);
    check(asked == 2, "with no style to come, params count at once");
    waiting.wait("bloom", 3);
    check(asked == 2, "a new style's params wait for it");
    waiting.arrived("tunnel", asked);
    check(asked == 2, "another style's frame leaves them waiting");
    waiting.set(4, asked);
    check(asked == 2, "params set meanwhile wait too");
    waiting.arrived("bloom", asked);
    check(asked == 4, "and the style brings the latest");
    waiting.arrived("bloom", asked);
    waiting.set(5, asked);
    check(asked == 5, "once");
    waiting.wait("bloom", 6);
    waiting.wait("tunnel", 7);
    waiting.arrived("bloom", asked);
    check(asked == 5, "only the look asked for last waits");
    waiting.clear();
    waiting.arrived("tunnel", asked);
    check(asked == 5, "nothing waits once cleared");
}

}  // namespace

int main() {
    parts();
    defaults();
    clamps();
    paramsComeWithTheirStyle();
    if (failures) {
        std::fprintf(stderr, "%d look snapshot check(s) failed\n", failures);
        return 1;
    }
    std::printf("look snapshot: all checks passed\n");
    return 0;
}
