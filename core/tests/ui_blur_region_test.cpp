// Host checks for when the sheet's blur lets a still frame stand (UiBlurRegion::drawsAs, read by
// Renderer::stillRepeats): the window is left as it is only under the region it was last drawn under.
//
// Red against: a still frame redrawn every vsync for as long as a sheet is up, and a frame left standing after the
// sheet moved, changed its blur or closed (the old blur would stay on the window).
#include <cstdio>

#include "viz/passes/UiBlurPass.hpp"

using geode::viz::UiBlurRegion;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

UiBlurRegion sheet() {
    UiBlurRegion r;
    r.left = 0.0f;
    r.top = 0.5f;
    r.right = 1.0f;
    r.bottom = 1.0f;
    r.strength = 0.8f;
    r.cornerPx = 28.0f;
    return r;
}

}  // namespace

int main() {
    const UiBlurRegion none;
    const UiBlurRegion up = sheet();
    check(none.drawsAs(none), "no sheet, then none: the frame stands");
    check(up.drawsAs(up) && up.drawsAs(sheet()), "a sheet that sits still: the frame stands");
    check(!none.drawsAs(up) && !up.drawsAs(none), "a sheet that opens or closes draws again");
    float UiBlurRegion::* const fields[] = {&UiBlurRegion::left, &UiBlurRegion::top,      &UiBlurRegion::right,
                                            &UiBlurRegion::bottom, &UiBlurRegion::strength, &UiBlurRegion::cornerPx};
    for (const auto field : fields) {
        UiBlurRegion moved = up;
        moved.*field += 0.01f;
        check(!up.drawsAs(moved) && !moved.drawsAs(up), "a sheet that moves, resizes, fades or rounds draws again");
    }
    UiBlurRegion faded = up;
    faded.strength = 0.0f;
    UiBlurRegion empty = up;
    empty.bottom = empty.top;
    check(!faded.active() && !empty.active() && faded.drawsAs(empty) && faded.drawsAs(none) && none.drawsAs(empty),
          "regions that draw no blur are one, whatever rect they hold");
    check(!up.drawsAs(faded) && !empty.drawsAs(up), "and none of them is a sheet's");
    if (failures) {
        std::fprintf(stderr, "%d ui blur region check(s) failed\n", failures);
        return 1;
    }
    std::printf("ui blur region: all checks passed\n");
    return 0;
}
