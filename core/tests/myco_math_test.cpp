// Host-side checks for the mycelium scene's per-frame maths (core/viz/styles/mycelium/MycoMath.hpp).
#include <cmath>
#include <cstdio>

#include "viz/styles/mycelium/MycoMath.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

/** How far one agent walks in `seconds` at `fps`, its per-60 Hz step following a bass that swells and falls. */
float travel(float seconds, int fps) {
    const float dt = 1.0f / static_cast<float>(fps);
    const int frames = static_cast<int>(std::lround(seconds * static_cast<float>(fps)));
    float walked = 0.0f;
    for (int i = 0; i < frames; ++i) {
        const float t = static_cast<float>(i) * dt;
        const float bass = 0.5f + 0.5f * std::sin(t * 1.3f);
        walked += myco::moveStep(1.0f * (1.0f + 0.5f * bass), dt);
    }
    return walked;
}

void stepIsARate() {
    check(myco::moveStep(1.35f, 1.0f / 60.0f) == 1.35f, "at 60 Hz the step is the tuned one, exactly");
    check(myco::moveStep(0.75f, 1.0f / 60.0f) == 0.75f, "at 60 Hz the step is the tuned one, exactly (2)");
    const float at60 = travel(4.0f, 60);
    const float at120 = travel(4.0f, 120);
    const float at30 = travel(4.0f, 30);
    check(std::fabs(at120 - at60) < 0.01f * at60, "the same four seconds walk as far at 120 Hz as at 60 Hz");
    check(std::fabs(at30 - at60) < 0.02f * at60, "and at 30 Hz");
    check(myco::moveStep(1.0f, 0.0f) == 0.0f, "no time, no step");
}

}  // namespace

int main() {
    stepIsARate();
    if (failures == 0) std::printf("myco_math_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
