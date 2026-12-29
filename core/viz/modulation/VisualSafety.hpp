#pragma once
#include <string>

#include "viz/modulation/Lfo.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz {

enum class TransitionStyle { Cut, Fade, Melt, Slide, Zoom };
// Customize › Layers' blends; the ordinal is the wire value and composite_frag.glsl's layerBlend case.
enum class BlendMode { Normal, Screen, Add, Multiply, Difference, Overlay, Lighten, Darken };
constexpr int kBlendModes = static_cast<int>(BlendMode::Darken) + 1;

const char* transitionStyleId(TransitionStyle style);
BlendMode blendModeFromOrdinal(int i);
// What Customize › Layers calls each blend (geode_layer_list's BLENDS, in ordinal order).
const char* blendModeLabel(BlendMode mode);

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
// Edge glow's modulation depth: how far every wave, envelope, route, response and knob
// together may move it from what the user set. Measured, not guessed: at these depths the composite's frame changes by
// at most kMaxFlashDepth of its linear relative luminance on the styles glslcheck --flash renders (#1510 lists them),
// kifs, the busiest, the worst: +18% at Edge glow 0.2 at 1080 x 2400.
constexpr float kMaxEdgeGlowSwing = 0.2f;
// The finishing controls, by the same depth: a quarter stop of Exposure is 19% of linear light; Filmic at half moves a
// mid tone (0.18 linear) by 24% of itself and white by 10%. Sharpen keeps the mean light, and is held to half.
constexpr float kMaxExposureSwing = 0.25f;
constexpr float kMaxFilmicSwing = 0.5f;
constexpr float kMaxSharpenSwing = 0.5f;
// The flying particles' two that add light. Measured on Curl Flow, a nearly black style and so the worst: 0.4 of the amount
// is 23 to 28% of its linear light, 0.3 of the size 38 to 43%.
constexpr float kMaxFlyAmountSwing = 0.35f;
constexpr float kMaxFlySizeSwing = 0.18f;

SceneParams apply(const SceneParams& p, bool reducedMotion = false);
// The screen effects held within their swing of `base`, what the user set before any modulation.
SceneParams limitSwing(const SceneParams& p, const SceneParams& base);
float limitLfoRate(float rateHz, LfoTarget target);
TransitionStyle transitionStyle(TransitionStyle requested);
std::string transitionId(const std::string& requested);
float layerMix(float requested, BlendMode mode);

}  // namespace safety

}  // namespace geode::viz
