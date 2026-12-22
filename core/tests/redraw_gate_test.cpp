// Host-side checks for core/stage/RedrawGate.hpp: which redraw requests hold the app's main thread for a frame. Built
// and run by CI ("Native host tests" in .github/workflows/native-host-tests.yml) with the system compiler; no GL.
#include <cstdio>

#include "stage/RedrawGate.hpp"

using geode::stage::RedrawGate;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::fprintf(stderr, "FAIL: %s\n", what);
        failures++;
    }
}

RedrawGate drawnAt(int width, int height) {
    RedrawGate gate;
    gate.reset();
    gate.sized(width, height);
    gate.acknowledged(true);
    return gate;
}

void aNewWindowIsWaitedForUntilItIsDrawn() {
    RedrawGate gate;
    check(gate.mustWait(), "a window nothing was drawn into waits");
    gate.sized(1080, 2400);
    check(gate.mustWait(), "its size alone draws nothing");
    gate.acknowledged(true);
    check(!gate.mustWait(), "a drawn window does not wait again: an alpha change keeps its picture");
}

void aFailedRedrawIsWaitedForAgain() {
    RedrawGate gate = drawnAt(1080, 2400);
    gate.sized(720, 1600);
    gate.acknowledged(false);
    check(gate.mustWait(), "a redraw that timed out leaves the next one waiting");
}

void onlyANewSizeWaitsAgain() {
    RedrawGate gate = drawnAt(1080, 2400);
    gate.sized(1080, 2400);
    check(!gate.mustWait(), "the same size again is the same picture");
    gate.sized(1080, 1200);
    check(gate.mustWait(), "a new height waits");
    gate.acknowledged(true);
    gate.sized(720, 1200);
    check(gate.mustWait(), "a new width waits");
}

void anotherWindowWaitsAtTheSameSize() {
    RedrawGate gate = drawnAt(1080, 2400);
    gate.reset();
    gate.sized(1080, 2400);
    check(gate.mustWait(), "a new window of the old size has none of our picture");
}

}  // namespace

int main() {
    aNewWindowIsWaitedForUntilItIsDrawn();
    aFailedRedrawIsWaitedForAgain();
    onlyANewSizeWaitsAgain();
    anotherWindowWaitsAtTheSameSize();
    if (failures == 0) std::printf("redraw_gate_test: ok\n");
    return failures == 0 ? 0 : 1;
}
