#pragma once

namespace geode::viz {

/** One frame's turn of a feedback simulation: whether it steps, and for how many 60 fps frames of time. */
struct LoopStep {
    bool run;
    float frames;
};

/**
 * The turn for a frame of `dt` seconds. What survives a turn is a power of the time it spans, so what a turn adds (dye,
 * light, a warp's displacement) is scaled by the same time: `frames`, 1 at 60 fps. Added whole every frame it piled up
 * wherever a frame is short: twice as bright at 120 fps, over three times at the idle pace of a pause
 * (sound::kMotionIdle), and up to the clamp on a stopped clock, where nothing fades. A frame with no time (or not a
 * number) holds the picture, except that a `fresh` state gets one whole turn, so there is one to hold.
 */
inline LoopStep loopStep(float dt, bool fresh) {
    if (dt > 0.0f) return {true, dt * 60.0f};
    return {fresh, 1.0f};
}

}  // namespace geode::viz
