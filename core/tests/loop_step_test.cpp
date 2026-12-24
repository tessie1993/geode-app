// Host-side checks for a feedback simulation's turn (core/viz/styles/shared/LoopStep.hpp): Silk's and Acid's loops.
#include <cmath>
#include <cstdio>
#include <initializer_list>
#include <limits>

#include "viz/styles/shared/LoopStep.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

/** What a steady `add` per 60 fps frame settles at in a loop that keeps `survival` per 60 fps frame. */
float settled(float dt, float add, float survival) {
    float value = 0.0f;
    bool fresh = true;
    for (int i = 0; i < 20000; ++i) {
        const LoopStep turn = loopStep(dt, fresh);
        if (!turn.run) continue;
        fresh = false;
        value = value * std::pow(survival, turn.frames) + add * turn.frames;
    }
    return value;
}

void theLoopFillsTheSameAtAnyRate() {
    check(std::fabs(loopStep(1.0f / 60.0f, false).frames - 1.0f) < 1e-5f, "a 60 fps frame is one frame: its picture is as it was");
    // Silk's and Acid's survivals per frame run 0.93 to 0.99.
    for (const float survival : {0.93f, 0.955f, 0.985f}) {
        const float at60 = settled(1.0f / 60.0f, 0.01f, survival);
        for (const float fps : {30.0f, 90.0f, 120.0f}) {
            check(std::fabs(settled(1.0f / fps, 0.01f, survival) / at60 - 1.0f) < 0.05f, "the loop is as bright at 30, 90 and 120 fps as at 60");
        }
        // A pause's idle pace (sound::kMotionIdle, 0.3): the frames keep coming, each worth less time.
        check(std::fabs(settled(0.3f / 60.0f, 0.01f, survival) / at60 - 1.0f) < 0.05f, "a pause does not fill the loop up");
    }
}

void aStoppedClockHolds() {
    check(!loopStep(0.0f, false).run, "a frame with no time leaves the loop alone");
    check(!loopStep(-0.01f, false).run, "nor does one that runs back step it");
    check(!loopStep(std::numeric_limits<float>::quiet_NaN(), false).run, "nor one that is not a number");
    const LoopStep first = loopStep(0.0f, true);
    check(first.run && first.frames == 1.0f, "a state made on a stopped clock gets one turn, so there is a picture to hold");
    check(settled(0.0f, 0.01f, 0.95f) == 0.01f, "and no more than one");
}

}  // namespace

int main() {
    theLoopFillsTheSameAtAnyRate();
    aStoppedClockHolds();
    if (failures == 0) std::printf("loop_step_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
