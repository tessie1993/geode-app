#pragma once

// Whether a redraw the system asks for has to be waited for on the app's main thread, as a pure rule, so the host can
// test it (core/tests/redraw_gate_test.cpp). A new window, or one at a new size, shows nothing right until a frame is
// drawn into it, so the callback holds the system back until one is (SurfaceHolder.Callback2.surfaceRedrawNeeded: "you
// can ensure that the user will not see your surface in a bad state"). A window already drawn at its size keeps its last picture:
// Android 14 and 15 ask again on every SurfaceView alpha change, and waiting there held the UI for a render frame each
// time Visuals was entered or left.
namespace geode::stage {

class RedrawGate {
public:
    // Another window, another stage on it, or none: nothing of ours is on it.
    void reset() { drawn_ = false; }

    void sized(int width, int height) {
        if (width == width_ && height == height_) return;
        width_ = width;
        height_ = height;
        drawn_ = false;
    }

    bool mustWait() const { return !drawn_; }

    // A waited redraw came back; one that timed out leaves the next waiting too.
    void acknowledged(bool ok) { drawn_ = ok; }

private:
    int width_ = 0;
    int height_ = 0;
    bool drawn_ = false;
};

}  // namespace geode::stage
