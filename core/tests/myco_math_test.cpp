// Host-side checks for the mycelium scene's tick (core/viz/styles/mycelium/MycoMath.hpp).
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <random>
#include <string>

#include "viz/styles/catalogue/StyleCatalog.hpp"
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

struct Run {
    int ticks = 0;
    int most = 0;
    int frames = 0;
};

/**
 * `seconds` of frames of `dt`. With `jitter`, each frame's timestamp is off its vsync by up to +-`jitter`
 * seconds, so the frame times wobble but still add up to the time that passed.
 */
Run run(float dt, float seconds, float jitter = 0.0f) {
    myco::TickClock clock;
    std::mt19937 rng(7);
    std::uniform_real_distribution<float> wobble(-jitter, jitter);
    Run r;
    const int frames = dt > 0.0f ? static_cast<int>(std::lround(seconds / dt)) : 600;
    float lastOff = 0.0f;
    for (int i = 0; i < frames; ++i) {
        const float off = jitter > 0.0f ? wobble(rng) : 0.0f;
        const int n = clock.advance(dt + off - lastOff);
        lastOff = off;
        r.ticks += n;
        r.most = std::max(r.most, n);
        if (n == 1) ++r.frames;
    }
    return r;
}

void ticksAreSixtyASecond() {
    const Run at60 = run(1.0f / 60.0f, 10.0f);
    check(at60.ticks == 600 && at60.frames == 600, "60 fps runs exactly one tick every frame (exports stay as they were)");
    const Run live60 = run(1.0f / 60.0f, 10.0f, 0.0015f);
    check(live60.frames == 600, "a live 60 Hz display whose frame times jitter still runs one tick every frame");
    const Run at120 = run(1.0f / 120.0f, 10.0f);
    check(std::abs(at120.ticks - 600) <= 1 && at120.most == 1, "120 fps runs 60 ticks a second, never two in a frame");
    const Run at30 = run(1.0f / 30.0f, 10.0f);
    check(std::abs(at30.ticks - 600) <= 1 && at30.most == 2, "30 fps runs two ticks a frame, 60 a second");
    const Run at15 = run(1.0f / 15.0f, 10.0f);
    check(at15.most == myco::kMaxTicksPerFrame && at15.ticks == 10 * 15 * myco::kMaxTicksPerFrame,
          "15 fps runs the capped two a frame and drops the rest, never catching up later");
    const Run still = run(0.0f, 10.0f);
    check(still.ticks == 0, "a frame with no time runs no tick: nothing deposits twice on the same spot");
    myco::TickClock clock;
    clock.advance(1.0f / 15.0f);
    check(clock.advance(1.0f / 60.0f) == 1, "after a dropped stall the next frame is one tick, not a burst");
}

void noStyleOverstepsItsSensor() {
    for (const std::string& id : styles::mycoIds()) {
        const styles::MycoStyle* s = styles::myco(id);
        const float step = myco::stepPerTick(s->moveStep, 2.0f, 1.5f, 1.0f);
        if (!(step < s->sensorDist)) std::printf("  %s: step %.2f, sensor %.2f\n", id.c_str(), step, s->sensorDist);
        check(step < s->sensorDist, "at Speed 2 on the loudest bass every style's tick stays inside its sensor, at any frame rate");
    }
}

}  // namespace

int main() {
    ticksAreSixtyASecond();
    noStyleOverstepsItsSensor();
    if (failures == 0) std::printf("myco_math_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
