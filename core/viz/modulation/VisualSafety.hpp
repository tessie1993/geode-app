#pragma once
#include "viz/modulation/Lfo.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz {

// The unconditional flash and luminance clamp on the params.
namespace safety {

constexpr float kWcagFlashesPerSecond = 3.0f;
constexpr float kMaxFlashDepth = 0.25f;
// Bloom's own cap. Glow adds the blurred bright parts where there is room left (composite_frag.glsl, BloomPass),
// so a dark frame has nothing to spill and stays dark; at 0.6 it moved the mean linear luminance of the frames it
// was tried on by at most 0.043 of white, below the old col * col lift's 0.07.
// Owner, 2026-11-12: 0.6, still a limit on the param only (no limiter on the output).
constexpr float kMaxBloom = 0.6f;
constexpr float kReducedMotionScale = 0.4f;
// The screen effects' modulation depth (Edge glow, Halftone): how far everything that moves them together may take each
// from what the look set. Measured, not guessed: at these depths the composite's frame changes by
// at most kMaxFlashDepth of its linear relative luminance on the styles glslcheck --flash renders (#1510 lists them),
// kifs, the busiest, the worst: +18% at Edge glow 0.2 at 1080 x 2400.
constexpr float kMaxEdgeGlowSwing = 0.2f;
constexpr float kMaxHalftoneSwing = 1.0f;
// The finishing controls, by the same depth: a quarter stop of Exposure is 19% of linear light; Filmic at half moves a
// mid tone (0.18 linear) by 24% of itself and white by 10%. Sharpen keeps the mean light, and is held to half.
constexpr float kMaxExposureSwing = 0.25f;
constexpr float kMaxFilmicSwing = 0.5f;
constexpr float kMaxSharpenSwing = 0.5f;

SceneParams apply(const SceneParams& p, bool reducedMotion = false);
// The screen effects held within their swing of `base`, what the look set before any modulation.
SceneParams limitSwing(const SceneParams& p, const SceneParams& base);
float limitLfoRate(float rateHz, LfoTarget target);

}  // namespace safety

}  // namespace geode::viz
