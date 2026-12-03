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
// Bloom's own cap. Bloom adds col * col (lib_scene_grade), so it lifts what is already bright and never
// flashes a dark frame; at the flash depth a beat's bloom added about 6% to a mid grey and read as nothing.
// Owner, 2026-11-12: 0.6, still a limit on the param only (no limiter on the output).
constexpr float kMaxBloom = 0.6f;
constexpr float kReducedMotionScale = 0.4f;
// The screen effects' modulation depth (Edge glow, Halftone): how far every wave, envelope, route, response and knob
// together may move each from what the user set. Measured, not guessed: at these depths the composite's frame changes by
// at most kMaxFlashDepth of its linear relative luminance on the styles glslcheck --flash renders (#1510 lists them),
// kifs, the busiest, the worst: +18% at Edge glow 0.2 at 1080 x 2400.
constexpr float kMaxEdgeGlowSwing = 0.2f;
constexpr float kMaxHalftoneSwing = 1.0f;

SceneParams apply(const SceneParams& p, bool reducedMotion = false);
// The screen effects held within their swing of `base`, what the user set before any modulation.
SceneParams limitSwing(const SceneParams& p, const SceneParams& base);
float limitLfoRate(float rateHz, LfoTarget target);
TransitionStyle transitionStyle(TransitionStyle requested);
std::string transitionId(const std::string& requested);
float layerMix(float requested, BlendMode mode);

}  // namespace safety

}  // namespace geode::viz
