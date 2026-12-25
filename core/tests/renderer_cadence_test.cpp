// Host-side checks for core/viz/frame/Cadence (#604): what a live surface's frame owes the shell. Built and
// run by CI ("Native host tests" in .github/workflows/android.yml) with the system compiler; no GL.
//
// What is pinned: a repeated Settings › Performance push is applied once, a change again, a NaN once, and a new surface
// applies it again; the error text is told once per change and once per handle; and the bit the shell sees
// matches the ABI.
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <limits>
#include <string>

#include "api/geode_api.h"
#include "viz/frame/Cadence.hpp"

using namespace geode::viz::frame;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

static_assert(kFrameErrorChanged == GEODE_FRAME_ERROR_CHANGED);

void qualityDedupes() {
    FrameCadence c;
    const UserQuality high{1.0f, true};
    check(c.offerQuality(high), "the first push is applied");
    check(!c.offerQuality(high), "the same push again is skipped");
    check(!c.offerQuality(UserQuality{1.0f, true}), "an equal copy is skipped too");
    UserQuality lower = high;
    lower.marchScale = 0.75f;
    check(c.offerQuality(lower), "a new march scale is applied");
    UserQuality fx = lower;
    fx.postFx = false;
    check(c.offerQuality(fx), "post FX off is applied");
    check(!c.offerQuality(fx), "and then skipped");
    UserQuality corrupt = fx;
    corrupt.marchScale = std::numeric_limits<float>::quiet_NaN();
    check(c.offerQuality(corrupt), "a NaN from a corrupt pref is applied once");
    check(!c.offerQuality(corrupt), "and not on every frame after");
    c.surfaceCreated();
    check(c.offerQuality(corrupt), "a new surface applies the quality again");
}

// Kills: an offer that is always true (the shell reads the text every frame again), one that is never true
// for an empty text (a new handle leaves the shell showing the last handle's error), and one that does not
// keep what it reported.
void errorIsToldOncePerChange() {
    FrameCadence c;
    check(c.offerError(""), "a handle's first frame reports, even a clean one");
    check(!c.offerError(""), "a clean renderer then says nothing, frame after frame");
    check(c.offerError("shader failed"), "a new error is told");
    check(!c.offerError("shader failed"), "once");
    check(c.offerError("link failed"), "another error is a change");
    check(c.offerError(""), "and so is its clearing");
    c.surfaceCreated();
    check(!c.offerError(""), "a new surface on the same handle has nothing new to say");
}

}  // namespace

int main() {
    qualityDedupes();
    errorIsToldOncePerChange();
    if (failures) {
        std::fprintf(stderr, "renderer_cadence_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("renderer_cadence_test: ok\n");
    return 0;
}
