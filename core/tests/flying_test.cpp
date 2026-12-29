// Host test of the flying particles (core/viz/flying): what is off draws nothing, the running sums follow the music's
// clock alone, Burst eases, and the sound graph that moves them loads and moves nothing else.
//
//   flying_test [app/src/main/assets/]
#include <cmath>
#include <cstdio>
#include <fstream>
#include <limits>
#include <sstream>
#include <string>

#include "viz/flying/FlyPlan.hpp"
#include "viz/modulation/VisualSafety.hpp"
#include "viz/nodes/ParamTargets.hpp"

using geode::viz::SceneParams;
namespace flying = geode::viz::flying;
namespace nodes = geode::viz::nodes;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL: %s\n", what.c_str());
    ++failures;
}

SceneParams flyingLook(float amount) {
    SceneParams p;
    p.flyAmount = amount;
    return p;
}

void offIsOff() {
    check(!flying::planFor(SceneParams{}, true).any(), "every look starts without them");
    check(!flying::planFor(flyingLook(1.0f), false).any(), "Extra effects off is off");
    check(!flying::planFor(flyingLook(flying::kOn * 0.5f), true).any(), "an amount under the floor draws nothing");
    check(!flying::planFor(flyingLook(std::nanf("")), true).any(), "nor does no number");
    check(flying::planFor(flyingLook(1.0f), true).count == flying::kMost, "all of them at 1");
    check(flying::planFor(flyingLook(50.0f), true).count == flying::kMost, "and never more");
    check(flying::planFor(flyingLook(0.01f), true).mix < 0.1f, "a few come in dim");
}

void badNumbersAreHeld() {
    SceneParams p = flyingLook(1.0f);
    p.flySpeed = std::nanf("");
    p.flyRise = std::numeric_limits<float>::infinity();
    p.flySwirl = -3.0f;
    p.flyPush = 9.0f;
    const flying::Plan plan = flying::planFor(p, true);
    check(plan.travel == 0.0f && plan.rise == 0.0f && plan.swirl == 0.0f && plan.push == 1.0f, "numbers out of range are held");
}

void theClockIsTheMusics() {
    SceneParams p = flyingLook(1.0f);
    p.flySpeed = 1.0f;
    p.flyRise = -1.0f;
    p.flyPush = 1.0f;
    const flying::Plan plan = flying::planFor(p, true);
    flying::Clock c;
    for (int i = 0; i < 100000; ++i) c.step(plan, 1.0f / 60.0f);
    check(c.travel >= 0.0f && c.travel < 1.0f && c.rise >= 0.0f && c.rise < 1.0f, "the sums wrap, forward and back");
    const flying::Clock before = c;
    c.step(plan, 0.0f);
    check(c.travel == before.travel && c.rise == before.rise && c.wind == before.wind && c.push == before.push, "a pause holds them");
    check(c.pushRate == 0.0f, "and leaves no streak");
}

// The fastest Burst moves in one frame, and that it arrives, at two frame rates.
void aBurstEases() {
    SceneParams p = flyingLook(1.0f);
    p.flyPush = 1.0f;
    const flying::Plan plan = flying::planFor(p, true);
    for (const int fps : {30, 120}) {
        flying::Clock c;
        const float dt = 1.0f / static_cast<float>(fps);
        c.step(plan, dt);
        check(c.push < 0.12f, "the first frame of a burst hardly moves at " + std::to_string(fps));
        for (int i = 1; i < fps; ++i) c.step(plan, dt);
        check(std::fabs(c.push - 1.0f) < 0.02f, "it is there within a second at " + std::to_string(fps));
    }
}

// The two that add light move at most their flash-safe depth from the user's look, and reduced motion slows every move.
void theSafetyRulesHoldThem() {
    const SceneParams base = flyingLook(0.5f);
    SceneParams p = flyingLook(1.0f);
    p.flySize = 1.0f;
    const SceneParams held = geode::viz::safety::limitSwing(p, base);
    check(held.flyAmount <= 0.5f + geode::viz::safety::kMaxFlyAmountSwing + 1e-6f &&
              held.flySize <= base.flySize + geode::viz::safety::kMaxFlySizeSwing + 1e-6f,
          "their number and size are held near the look's");
    const SceneParams calm = geode::viz::safety::apply(base, true);
    check(calm.flySpeed < base.flySpeed && calm.flyRise < base.flyRise && calm.flySwirl < base.flySwirl, "reduced motion slows them");
}

void theGraphMovesThemAlone(const std::string& assets) {
    std::ifstream file(assets + flying::kGraphAsset);
    std::stringstream text;
    text << file.rdbuf();
    const nodes::Loaded loaded = nodes::loadForParams(text.str());
    check(loaded.program != nullptr, "the graph loads: " + loaded.error.text());
    if (!loaded.program) return;
    check(loaded.program->outs.size() == 7, "it moves every control but the one that says how far");
    for (const auto& out : loaded.program->outs) {
        check(out.name.rfind("fly", 0) == 0 && out.name != "flyMusic", out.name + " is one of theirs");
    }
}

}  // namespace

int main(int argc, char** argv) {
    offIsOff();
    badNumbersAreHeld();
    theClockIsTheMusics();
    aBurstEases();
    theSafetyRulesHoldThem();
    theGraphMovesThemAlone(argc > 1 ? argv[1] : "app/src/main/assets/");
    if (failures != 0) {
        std::printf("%d flying particle checks failed\n", failures);
        return 1;
    }
    std::printf("flying particles ok\n");
    return 0;
}
