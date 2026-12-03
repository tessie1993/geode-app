#pragma once
#include <array>

#include "viz/gl/Program.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz {

// lib_scene_uniforms' uKnob[6], in the order the styles name them: k0 Pulse, k1 Texture, k2 Flow, k3 Tone, k4 Build,
// k5 Space (ParamTable.inc knobPulse .. knobSpace).
inline constexpr int kStyleKnobCount = 6;

inline std::array<float, kStyleKnobCount> styleKnobs(const SceneParams& p) {
    return {p.knobPulse, p.knobTexture, p.knobFlow, p.knobTone, p.knobBuild, p.knobSpace};
}

// Uploads the knobs to a program that keeps uKnob past linking, only as many as stayed live (past the live length is an
// INVALID_OPERATION), and only when they changed (UniformMemo). A program that reads none resolves -1 once; from then
// on it costs one cached slot read.
inline void uploadStyleKnobs(UniformCache& uniforms, const SceneParams& p) {
    if (uniforms.loc(Uniform::uKnob) < 0) return;
    const std::array<float, kStyleKnobCount> knobs = styleKnobs(p);
    uniforms.setFloats(Uniform::uKnob, 1, uniforms.arrayCount(Uniform::uKnob, kStyleKnobCount), knobs.data());
}

}  // namespace geode::viz
