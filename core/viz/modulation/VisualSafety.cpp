#include "viz/modulation/VisualSafety.hpp"

#include <algorithm>

namespace geode::viz {

namespace safety {

SceneParams apply(const SceneParams& p, bool reducedMotion) {
    SceneParams out = p;
    out.bloom = std::min(p.bloom, kMaxBloom);
    out.brightness = std::clamp(p.brightness, 0.0f, 1.0f + kMaxFlashDepth);
    out.intensity = std::clamp(p.intensity, 0.0f, 1.0f + kMaxFlashDepth);
    out.contrast = std::clamp(p.contrast, 0.0f, 1.0f + kMaxFlashDepth);
    if (reducedMotion) {
        out.speed *= kReducedMotionScale;
        out.sway *= kReducedMotionScale;
        out.driftX *= kReducedMotionScale;
        out.driftY *= kReducedMotionScale;
        out.rotation *= kReducedMotionScale;
        out.turbulence *= kReducedMotionScale;
        // The two forward speeds, the fly-through and the dive, are scaled here and only here:
        // CameraRig and the dive stage take them as they arrive, so the one scale reaches every
        // render path once.
        out.camFly *= kReducedMotionScale;
        out.endlessZoomSpeed *= kReducedMotionScale;
        // The physics layers' stir (viz/physics): the fluid's push and the particles' drift.
        out.simForce *= kReducedMotionScale;
    }
    return out;
}

SceneParams limitSwing(const SceneParams& p, const SceneParams& base) {
    SceneParams out = p;
    const auto held = [](float v, float from, float swing) { return std::clamp(v, from - swing, from + swing); };
    out.edgeGlow = held(p.edgeGlow, base.edgeGlow, kMaxEdgeGlowSwing);
    out.halftone = held(p.halftone, base.halftone, kMaxHalftoneSwing);
    out.exposure = held(p.exposure, base.exposure, kMaxExposureSwing);
    out.filmic = held(p.filmic, base.filmic, kMaxFilmicSwing);
    out.sharpen = held(p.sharpen, base.sharpen, kMaxSharpenSwing);
    return out;
}

float limitLfoRate(float rateHz, LfoTarget target) {
    return isLuminanceTarget(target) ? std::min(rateHz, kWcagFlashesPerSecond) : rateHz;
}

}  // namespace safety

}  // namespace geode::viz
