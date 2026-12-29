// Host-side checks for the modulation-target table (core/viz/modulation/ModTargets, #642): which styles each target of
// a wave or a reaction route reaches, the field it writes, and the table's text.
// Built and run by CI (.github/workflows/android.yml, "Modulation target host tests"); no GL.
//
//   mod_targets_test core/tests/mod_targets.txt           checks, including text() against the fixture
//   mod_targets_test --update [core/tests/mod_targets.txt]   rewrites the fixture from text() after a deliberate
//                                                            change (run from the repo root, built as in CI)
//
// The fixture pins the table's text. The expected scopes below are each target's reach as first shipped,
// so no target's reach moves unseen; since the scopes are read from the params schema's meta rows
// (#1005 PR 4a), the three Liquid and dive targets carry their control's scope.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/modulation/Lfo.hpp"
#include "viz/modulation/ModTargets.hpp"
#include "viz/modulation/VisualSafety.hpp"

using namespace geode::viz;
using catalogue::Scope;

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

// Every target (name, scope), in ordinal order. A retired one writes no field and is Universal.
const std::vector<std::pair<const char*, const char*>> kOldTargets = {
    {"NONE", "UNIVERSAL"}, {"SPEED", "SCENE_CLOCK"}, {"ZOOM", "UNIVERSAL"}, {"ROTATION", "UNIVERSAL"},
    {"SWAY", "UNIVERSAL"}, {"RETIRED_5", "UNIVERSAL"}, {"DRIFT_X", "UNIVERSAL"}, {"DRIFT_Y", "UNIVERSAL"},
    {"WARP", "UNIVERSAL"}, {"RIPPLE", "UNIVERSAL"}, {"MORPH", "SHADER_LOOK"}, {"TWIST", "UNIVERSAL"},
    {"TILE", "UNIVERSAL"}, {"RETIRED_13", "UNIVERSAL"}, {"POSTERIZE", "UNIVERSAL"}, {"COLOR_SHIFT", "UNIVERSAL"},
    {"PALETTE_MIX", "UNIVERSAL"}, {"SATURATION", "UNIVERSAL"}, {"BRIGHTNESS", "UNIVERSAL"}, {"INTENSITY", "UNIVERSAL"},
    {"BLOOM", "UNIVERSAL"}, {"TEMPERATURE", "UNIVERSAL"}, {"TURBULENCE", "TURBULENCE"}, {"CHROMA_AB", "UNIVERSAL"},
    {"VIGNETTE", "UNIVERSAL"}, {"RETIRED_25", "UNIVERSAL"}, {"FISHEYE", "UNIVERSAL"}, {"PARTICLE_SIZE", "PARTICLE_SPRITE"},
    {"TRAIL_LENGTH", "TRAIL_LENGTH"}, {"FLUID_CURL", "FLUID_SIM"}, {"FLUID_RADIUS", "EMITTERS"}, {"FLUID_FORCE", "EMITTERS"},
    {"FLUID_GLOW", "FLUID_SIM"}, {"FLUID_FADE", "FLUID_SIM"}, {"FLUID_CATCH_PULL", "JOURNEY"}, {"FLUID_CATCH_RADIUS", "JOURNEY"},
    {"FLOW_STRENGTH", "UNIVERSAL"}, {"RETIRED_37", "UNIVERSAL"}, {"RETIRED_38", "UNIVERSAL"},
    {"LFO1_RATE", "UNIVERSAL"}, {"LFO1_DEPTH", "UNIVERSAL"}, {"LFO2_RATE", "UNIVERSAL"}, {"LFO2_DEPTH", "UNIVERSAL"},
    {"LFO3_RATE", "UNIVERSAL"}, {"LFO3_DEPTH", "UNIVERSAL"},
    {"CAM_FLY", "UNIVERSAL"}, {"CAM_ORBIT", "UNIVERSAL"}, {"CAM_PUSH", "UNIVERSAL"}, {"CAM_YAW", "UNIVERSAL"},
    {"CAM_PITCH", "UNIVERSAL"}, {"CAM_ROLL", "UNIVERSAL"}, {"CAM_FOV", "UNIVERSAL"}, {"CAM_SHAKE", "UNIVERSAL"},
    // Were UNIVERSAL while this table kept its own scopes; now each is its control's (Flow curl,
    // Flow force, Dive speed).
    {"FLOW_CURL", "FLOW_FIELD_SIM"}, {"FLOW_FORCE", "FLOW_FIELD_SIM"}, {"DIVE_SPEED", "ENDLESS_ZOOM"},
    // Appended after the port: the dive's spiral and aim, on Dive speed's scope.
    {"DIVE_TWIST", "ENDLESS_ZOOM"}, {"DIVE_AIM_X", "ENDLESS_ZOOM"}, {"DIVE_AIM_Y", "ENDLESS_ZOOM"},
    // Retired, but for the palette's position.
    {"MACRO", "UNIVERSAL"},
    {"PALETTE_AMOUNT_1", "UNIVERSAL"}, {"PALETTE_AMOUNT_3", "UNIVERSAL"}, {"PALETTE_AMOUNT_4", "UNIVERSAL"},
    {"PALETTE_AMOUNT_5", "UNIVERSAL"}, {"PALETTE_AMOUNT_6", "UNIVERSAL"}, {"PALETTE_AMOUNT_7", "UNIVERSAL"},
    {"PALETTE_AMOUNT_8", "UNIVERSAL"}, {"PALETTE_SHIFT", "UNIVERSAL"},
    // The kaleidoscope's folds, the amount that replaced its switch: on Kaleidoscope's scope.
    {"KALEIDO_FOLDS", "UNIVERSAL"},
    // Retired.
    {"LAYER_MIX", "UNIVERSAL"},
    // The physics layers (viz/physics): a stage over the finished picture, on every style.
    {"SIM_FLUID", "UNIVERSAL"}, {"SIM_PARTICLES", "UNIVERSAL"}, {"SIM_FORCE", "UNIVERSAL"}, {"SIM_LAYER_ORDER", "UNIVERSAL"},
    // Grow and layers: on the family libraries' scope, the styles whose library draws them.
    {"SPAWN", "FAMILY_FORM"}, {"FRACTAL", "FAMILY_FORM"}, {"FRONT_LAYER", "FAMILY_FORM"}, {"BACK_LAYER", "FAMILY_FORM"},
    // Which of a style's own distance formulas draws it: on the styles that keep formulas.
    {"FORMULA", "FORMULA"},
    // How far the shape graph melts into a raymarched style's form: on the styles that melt it in.
    {"SHAPES", "SHAPES"},
    // The shading pass (lib_shade): the soft shadows on the styles with a lit surface, the escape colour on the
    // families whose folds feed it.
    {"SHADOW", "SHADOW"}, {"ESCAPE_COLOR", "ESCAPE"},
    // Births (viz/passes/Births): every style has Life.
    {"LIFE", "UNIVERSAL"},
    // The style knobs (lib_scene_uniforms' uKnob), named by their fields: on the styles whose shaders read them.
    {"knobPulse", "KNOB_PULSE"}, {"knobTexture", "KNOB_TEXTURE"}, {"knobFlow", "KNOB_FLOW"}, {"knobTone", "KNOB_TONE"},
    {"knobBuild", "KNOB_BUILD"}, {"knobSpace", "KNOB_SPACE"},
    // The screen effects (the composite's Edge glow and Halftone), named by their fields: every style has them.
    {"edgeGlow", "UNIVERSAL"}, {"edgeHue", "UNIVERSAL"}, {"halftone", "UNIVERSAL"}, {"halftoneSize", "UNIVERSAL"},
    // Every other continuous control of the look, ordinals 93 on, in the order ModTable.hpp appends them.
   
    // Every other continuous control of the look, ordinals 93 on, in the order ModTable.hpp appends them.
    {"audioDrive", "AUDIO_DRIVE"}, {"density", "DYE_DENSITY"}, {"trailZoom", "TRAIL_ECHO"},
    {"trailWarp", "TRAIL_ECHO"}, {"hueRange", "UNIVERSAL"}, {"contrast", "UNIVERSAL"}, {"gamma", "UNIVERSAL"},
    {"scanlines", "UNIVERSAL"}, {"grain", "UNIVERSAL"}, {"fluidPressure", "FLUID_SIM"},
    {"fluidVelocityDissipation", "FLUID_SIM"}, {"fluidChromaticAging", "FLUID_SIM"},
    {"fluidStirrerSpeed", "EMITTERS"}, {"fluidPaletteCycleSpeed", "FLUID_SIM"}, {"fluidSpawnProgress", "JOURNEY"},
    {"fluidParticleLife", "PARTICLE_SPRITE"}, {"fluidParticleDrag", "PARTICLE_SPRITE"},
    {"fluidParticleBrightness", "FLUID_SIM"}, {"fluidBloomThreshold", "FLUID_SIM"},
    {"fluidSunraysWeight", "FLUID_SIM"}, {"fluidCurlAudio", "FLUID_SIM"}, {"fluidBloomAudio", "FLUID_SIM"},
    {"fluidFadeAudio", "FLUID_SIM"}, {"fluidRadiusPulse", "EMITTERS"}, {"cymaticsFundamental", "CYMATICS"},
    {"cymaticsRing", "CYMATICS"}, {"cymaticsFocus", "CYMATICS"}, {"cymaticsScale", "CYMATICS"},
    {"cymaticsFill", "CYMATICS"}, {"cymaticsLine", "CYMATICS"}, {"cymaticsGlow", "CYMATICS"},
    {"cymaticsIridescence", "CYMATICS"}, {"cymaticsCaustic", "CYMATICS"}, {"cymaticsFlow", "CYMATICS"},
    {"cymaticsSwirl", "CYMATICS"}, {"motionAmount", "UNIVERSAL"}, {"motionDrift", "SPIN"}, {"camSmooth", "UNIVERSAL"},
    {"reactAmount", "UNIVERSAL"}, {"camFlat", "UNIVERSAL"}, {"diveSpacing", "ENDLESS_ZOOM"},
    {"diveShape", "ENDLESS_ZOOM"}, {"diveBlend", "ENDLESS_ZOOM"}, {"diveFog", "ENDLESS_ZOOM"},
    {"diveLens", "ENDLESS_ZOOM"}, {"diveFollow", "ENDLESS_ZOOM"}, {"exposure", "UNIVERSAL"}, {"filmic", "UNIVERSAL"},
    {"sharpen", "UNIVERSAL"},
};

void everyTargetKeepsItsNameAndScope() {
    check(modtargets::kTargetCount == static_cast<int>(kOldTargets.size()), "one row per LfoTarget");
    for (int i = 0; i < modtargets::kTargetCount && i < static_cast<int>(kOldTargets.size()); ++i) {
        const auto t = static_cast<LfoTarget>(i);
        check(std::string(modtargets::name(t)) == kOldTargets[i].first, "name of target " + std::to_string(i));
        check(std::string(catalogue::name(modtargets::scopeOf(t))) == kOldTargets[i].second,
              std::string("scope of ") + kOldTargets[i].first);
    }
    check(static_cast<int>(LfoTarget::CamShake) == 52 && static_cast<int>(LfoTarget::EndlessZoomSpeed) == 55 &&
              static_cast<int>(LfoTarget::DiveAimY) == 58 && static_cast<int>(LfoTarget::Macro) == 59 &&
              static_cast<int>(LfoTarget::PaletteAmount1) == 60 && static_cast<int>(LfoTarget::PaletteShift) == 67 &&
              static_cast<int>(LfoTarget::KaleidoFolds) == 68 && static_cast<int>(LfoTarget::LayerMix) == 69 &&
              static_cast<int>(LfoTarget::SimFluid) == 70 && static_cast<int>(LfoTarget::SimLayerOrder) == 73 &&
              static_cast<int>(LfoTarget::Spawn) == 74 && static_cast<int>(LfoTarget::BackLayer) == 77 &&
              static_cast<int>(LfoTarget::Formula) == 78 && static_cast<int>(LfoTarget::Shapes) == 79 &&
              static_cast<int>(LfoTarget::Shadow) == 80 && static_cast<int>(LfoTarget::EscapeColor) == 81 &&
              static_cast<int>(LfoTarget::Life) == 82 && static_cast<int>(kLastLfoTarget) == 141,
          "frozen ordinals");
    check(paramSlotOf(LfoTarget::Spawn) == static_cast<int>(ParamSlot::spawn) &&
              paramSlotOf(LfoTarget::Fractal) == static_cast<int>(ParamSlot::fractal) &&
              paramSlotOf(LfoTarget::FrontLayer) == static_cast<int>(ParamSlot::frontLayer) &&
              paramSlotOf(LfoTarget::BackLayer) == static_cast<int>(ParamSlot::backLayer),
          "each Grow target writes its own row");
    check(paramSlotOf(LfoTarget::Formula) == static_cast<int>(ParamSlot::formula) && !isLuminanceTarget(LfoTarget::Formula),
          "Formula writes its row, a structural target like Morph and no luminance target");
    check(paramSlotOf(LfoTarget::Shapes) == static_cast<int>(ParamSlot::shapes) && !isLuminanceTarget(LfoTarget::Shapes) &&
              !modtargets::reaches(LfoTarget::Shapes, "plasma") && !modtargets::reaches(LfoTarget::Shapes, "flame_veil"),
          "Shapes writes its row, a structural target, and reaches only a style that melts the shape graph in");
    check(paramSlotOf(LfoTarget::Shadow) == static_cast<int>(ParamSlot::shadow) && isLuminanceTarget(LfoTarget::Shadow) &&
              modtargets::reaches(LfoTarget::Shadow, "fold_spire") && !modtargets::reaches(LfoTarget::Shadow, "fold_lace") &&
              !modtargets::reaches(LfoTarget::Shadow, "plasma") && !modtargets::reaches(LfoTarget::Shadow, "flame_veil"),
          "Soft shadows writes its row, held to the flash rate, and reaches only a style with a lit surface");
    check(paramSlotOf(LfoTarget::EscapeColor) == static_cast<int>(ParamSlot::escapeColor) && isLuminanceTarget(LfoTarget::EscapeColor) &&
              modtargets::reaches(LfoTarget::EscapeColor, "fold_lace") && modtargets::reaches(LfoTarget::EscapeColor, "bulb_glow") &&
              !modtargets::reaches(LfoTarget::EscapeColor, "plasma") && !modtargets::reaches(LfoTarget::EscapeColor, "flame_veil"),
          "Escape colour writes its row, held to the flash rate, and reaches only a family whose folds feed it");
    check(paramSlotOf(LfoTarget::Life) == static_cast<int>(ParamSlot::life) && !isLuminanceTarget(LfoTarget::Life) &&
              modtargets::reaches(LfoTarget::Life, "plasma") && modtargets::reaches(LfoTarget::Life, "flame_veil") &&
              modtargets::reaches(LfoTarget::Life, "pool") && modtargets::reaches(LfoTarget::Life, "glass_gem"),
          "Life writes its row, a structural target, and reaches every style");
    for (LfoTarget t : {LfoTarget::Spawn, LfoTarget::Fractal, LfoTarget::FrontLayer, LfoTarget::BackLayer}) {
        // Drawn by the families with a field of their own and by the loose styles on lib_shell (plasma); not by
        // Pool, which grows nothing, Flame (owner), or Glass Gem, traced in closed form.
        check(!isLuminanceTarget(t) && modtargets::reaches(t, "petal_rose") && modtargets::reaches(t, "plasma") &&
                  modtargets::reaches(t, "bulb_classic") && !modtargets::reaches(t, "pool") &&
                  !modtargets::reaches(t, "flame_veil") && !modtargets::reaches(t, "glass_gem"),
              std::string(modtargets::name(t)) + ": a shape, reaching a style that draws it and no other");
    }
    check(paramSlotOf(LfoTarget::KaleidoFolds) == static_cast<int>(ParamSlot::kaleidoFolds) && !isLuminanceTarget(LfoTarget::KaleidoFolds),
          "the kaleidoscope's target writes its folds, a shape and no luminance target");
    // The physics layers' mixes and the fluid's place change the picture's light; their force moves it.
    check(paramSlotOf(LfoTarget::SimFluid) == static_cast<int>(ParamSlot::simFluid) &&
              paramSlotOf(LfoTarget::SimParticles) == static_cast<int>(ParamSlot::simParticles) &&
              paramSlotOf(LfoTarget::SimForce) == static_cast<int>(ParamSlot::simForce) &&
              paramSlotOf(LfoTarget::SimLayerOrder) == static_cast<int>(ParamSlot::simLayerOrder),
          "each physics target writes its own row");
    check(isLuminanceTarget(LfoTarget::SimFluid) && isLuminanceTarget(LfoTarget::SimParticles) &&
              isLuminanceTarget(LfoTarget::SimLayerOrder) && !isLuminanceTarget(LfoTarget::SimForce),
          "the physics mixes and the fluid's place are held to the flash rate and the route floors, the force is not");
    check(paramSlotOf(LfoTarget::PaletteShift) == static_cast<int>(ParamSlot::paletteShift) && isLuminanceTarget(LfoTarget::PaletteShift),
          "the palette's position writes its own row and is held to the flash rate and the route floors");
}

// The targets as data (viz/modulation/ModTable.hpp, the mod rows of viz/params/ParamTable.inc) keep what the hand-written tables said:
// the luminance set (held to the flash rate and the route floors) and every target's scale, as first shipped.
void legacyTargetsKeepTheirLightAndScale() {
    using T = LfoTarget;
    const std::vector<T> light = {T::ColorShift, T::PaletteMix, T::Saturation, T::Brightness, T::Intensity, T::Bloom, T::Temperature,
                                  T::Vignette, T::PaletteShift,
                                  T::SimFluid, T::SimParticles, T::SimLayerOrder, T::Shadow, T::EscapeColor};
    for (int i = 0; i <= static_cast<int>(T::Life); ++i) {
        const auto t = static_cast<T>(i);
        const bool want = std::find(light.begin(), light.end(), t) != light.end();
        check(isLuminanceTarget(t) == want, std::string(modtargets::name(t)) + ": the luminance set");
    }
    const std::vector<std::pair<T, float>> scales = {
        {T::Rotation, 1.5f}, {T::Tile, 2.0f}, {T::ColorShift, 0.5f}, {T::FluidCurl, 25.0f}, {T::FluidRadius, 0.15f},
        {T::FluidForce, 1.5f}, {T::FluidFade, 1.5f}, {T::FluidCatchPull, 1.5f}, {T::FluidCatchRadius, 0.12f}, {T::FlowCurl, 25.0f},
        {T::FlowForce, 1.5f}, {T::EndlessZoomSpeed, 0.5f}, {T::DiveTwist, 0.5f}, {T::DiveAimX, 0.5f}, {T::DiveAimY, 0.5f},
        {T::PaletteShift, 0.5f}, {T::KaleidoFolds, 8.0f}};
    for (int i = 0; i <= static_cast<int>(T::Life); ++i) {
        const auto t = static_cast<T>(i);
        const int slot = paramSlotOf(t);
        if (slot < 0) continue;
        float want = 1.0f;
        for (const auto& [target, scale] : scales) {
            if (target == t) want = scale;
        }
        check(kParamMods[static_cast<size_t>(slot)].scale == want, std::string(modtargets::name(t)) + " keeps its scale");
    }
}

// Every target that no longer moves anything: its ordinal stays, it writes no field and reaches no style.
void retiredTargetsWriteNothing() {
    using T = LfoTarget;
    const std::vector<T> gone = {T::None, T::Retired5, T::Retired13, T::PaletteMix, T::Retired25, T::Retired37, T::Retired38,
                                 T::Lfo1Rate, T::Lfo1Depth, T::Lfo2Rate, T::Lfo2Depth, T::Lfo3Rate, T::Lfo3Depth, T::Macro,
                                 T::PaletteAmount1, T::PaletteAmount3, T::PaletteAmount4, T::PaletteAmount5, T::PaletteAmount6,
                                 T::PaletteAmount7, T::PaletteAmount8, T::LayerMix};
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<T>(i);
        const bool want = std::find(gone.begin(), gone.end(), t) != gone.end();
        check((paramSlotOf(t) < 0) == want, std::string(modtargets::name(t)) + (want ? " writes no field" : " writes a field"));
        if (!want) continue;
        SceneParams p;
        const SceneParams before = p;
        applyLfoTargetInPlace(p, t, 1.0f);
        bool same = true;
        for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) same = same && p.getSlot(slot) == before.getSlot(slot);
        check(same && !modtargets::reaches(t, "julia"), std::string(modtargets::name(t)) + " moves nothing and reaches no style");
    }
}

// A target's scope is its field's meta row (viz/params/ParamTable.inc): kMod is set on exactly the rows a target writes,
// and a target's scope is its control's.
void targetsFollowTheirMetaRow() {
    std::vector<int> writers(SceneParams::kFieldCount, 0);
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        const int slot = paramSlotOf(t);
        if (slot < 0) continue;
        ++writers[static_cast<size_t>(slot)];
        const ParamMeta& m = SceneParams::meta(static_cast<ParamSlot>(slot));
        check(m.live, std::string(modtargets::name(t)) + " writes a live field");
        check(modtargets::scopeOf(t) == catalogue::scopeOf(m.label), std::string(modtargets::name(t)) + " has its control's scope");
    }
    for (int slot = 0; slot < SceneParams::kFieldCount; ++slot) {
        const ParamMeta& m = SceneParams::meta(static_cast<ParamSlot>(slot));
        const std::string field = SceneParams::fieldNames()[static_cast<size_t>(slot)];
        check(((m.flags & kMod) != 0) == (writers[static_cast<size_t>(slot)] > 0), field + ": kMod iff a target writes it");
        check(writers[static_cast<size_t>(slot)] <= 1, field + ": one target per field");
    }
}

void reachFollowsTheScope() {
    check(modtargets::reaches(LfoTarget::Morph, "julia"), "Morph reaches a shader style");
    check(!modtargets::reaches(LfoTarget::Morph, "silk_web"), "Morph does not reach Silk");
    check(modtargets::reaches(LfoTarget::FluidCurl, "fluid"), "Fluid curl reaches Fluid");
    check(!modtargets::reaches(LfoTarget::FluidCurl, "julia"), "Fluid curl does not reach a shader style");
    check(!modtargets::reaches(static_cast<LfoTarget>(200), "julia"), "an unknown target reaches nothing");
}

// The style knobs are the first targets past the legacy table, ordinals 83..88 in slot order: each writes its own row,
// half the range a full unit (a full-depth wave from 0.5 spans 0..1), held to the flash rate, and reaching a style
// whose shader reads that knob, never one that does not: Morph World, Silk, Fluid and Cymatics
// read none, Pool reads Tone alone and the Bulb family every one.
void theStyleKnobsAreTargets() {
    const char* const fields[] = {"knobPulse", "knobTexture", "knobFlow", "knobTone", "knobBuild", "knobSpace"};
    check(modtargets::kTargetCount >= modtable::kLegacyCount + 6, "the six knobs follow the legacy targets");
    for (int k = 0; k < 6; ++k) {
        const int ordinal = modtable::kLegacyCount + k;
        const auto t = static_cast<LfoTarget>(ordinal);
        const std::string field = fields[k];
        check(ordinal == 83 + k, field + " keeps its ordinal");
        check(std::string(modtargets::name(t)) == field, field + " is named by its field");
        check(paramSlotOf(t) == SceneParams::slotOf(field) && paramSlotOf(t) == 203 + k, field + " writes its own row");
        check(isLuminanceTarget(t) && modtargets::scopeOf(t) == static_cast<Scope>(static_cast<int>(Scope::KnobPulse) + k),
              field + ": on its own knob's scope, held to the flash rate");
        SceneParams p;
        applyLfoTargetInPlace(p, t, 1.0f);
        check(p.get(field) == 1.0f, field + ": a full unit up from 0.5 reaches 1");
        applyLfoTargetInPlace(p, t, -5.0f);
        check(p.get(field) == 0.0f, field + ": held to 0..1");
        for (const char* id : {"plasma", "neon_city", "arbor_willow", "flame_veil", "glass_gem", "life_bug", "mandala_dome"}) {
            check(modtargets::reaches(t, id), field + " reaches " + id);
        }
        for (const char* id : {"morph_world", "silk_web", "fluid_marble", "cymatics"}) {
            check(!modtargets::reaches(t, id), field + " does not reach " + id);
        }
        check(modtargets::reaches(t, "pool") == (k == 3), field + ": Pool reads Tone alone");
        check(modtargets::reaches(t, "bulb_glow"), field + ": the Bulb family reads every knob");
    }
}

// The screen effects follow the knobs, ordinals 89..92 in slot order: Edge glow, Edge hue, Halftone, Dot size. Each writes
// its own row, held to the flash rate and reaching every style (the composite draws them over any).
void theScreenEffectsAreTargets() {
    const char* const fields[] = {"edgeGlow", "edgeHue", "halftone", "halftoneSize"};
    const float scales[] = {1.0f, 0.5f, 1.0f, 0.5f};
    check(modtargets::kTargetCount == modtable::kLegacyCount + 59, "the other continuous controls, then the three finishing ones");
    for (int k = 0; k < 3; ++k) {
        const char* const last[] = {"exposure", "filmic", "sharpen"};
        const auto t = static_cast<LfoTarget>(139 + k);
        check(std::string(modtargets::name(t)) == last[k] && paramSlotOf(t) == 213 + k && isLuminanceTarget(t) &&
                  modtargets::reaches(t, "plasma"),
              std::string(last[k]) + ": appended, held to the flash rate, on every style");
    }
    for (int k = 0; k < 4; ++k) {
        const int ordinal = 89 + k;
        const auto t = static_cast<LfoTarget>(ordinal);
        const std::string field = fields[k];
        check(std::string(modtargets::name(t)) == field, field + " is named by its field, at its ordinal");
        check(paramSlotOf(t) == SceneParams::slotOf(field) && paramSlotOf(t) == 209 + k, field + " writes its own row");
        check(isLuminanceTarget(t) && modtargets::scopeOf(t) == Scope::Universal, field + ": on every style, held to the flash rate");
        check(kParamMods[static_cast<size_t>(paramSlotOf(t))].scale == scales[k], field + ": its scale");
        for (const char* id : {"plasma", "morph_world", "silk_web", "fluid_marble", "cymatics", "pool", "life_bug"}) {
            check(modtargets::reaches(t, id), field + " reaches " + id);
        }
    }
    SceneParams p;
    applyLfoTargetInPlace(p, static_cast<LfoTarget>(89), 1.0f);
    check(p.edgeGlow == 1.0f, "a full unit of Edge glow turns it all the way up");
    applyLfoTargetInPlace(p, static_cast<LfoTarget>(89), -5.0f);
    check(p.edgeGlow == 0.0f, "and is held to 0..1");
    applyLfoTargetInPlace(p, static_cast<LfoTarget>(92), 1.0f);
    check(p.halftoneSize == 1.0f, "a full unit of Dot size from 0.5 reaches the coarsest");
    applyLfoTargetInPlace(p, static_cast<LfoTarget>(90), 1.6f);
    check(std::fabs(p.edgeHue - 0.8f) < 1e-6f, "Edge hue turns unclamped, as a Circular field does");
    check(safety::limitLfoRate(10.0f, static_cast<LfoTarget>(89)) == safety::kWcagFlashesPerSecond &&
              safety::limitLfoRate(10.0f, static_cast<LfoTarget>(91)) == safety::kWcagFlashesPerSecond,
          "a wave on Edge glow or Halftone is held to the flash rate");
}

bool hasLine(const std::string& text, const std::string& line) { return text.find("\n" + line + "\n") != std::string::npos; }

void textCarriesEveryRow() {
    const std::string& t = modtargets::text();
    check(t.rfind("modulation|4\n", 0) == 0, "header first");
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto target = static_cast<LfoTarget>(i);
        check(hasLine(t, "target|" + std::to_string(i) + "|" + modtargets::name(target) + "|" +
                             catalogue::name(modtargets::scopeOf(target)) + "|" + std::to_string(paramSlotOf(target))),
              std::string("row of ") + modtargets::name(target));
    }
    check(t.back() == '\n', "ends with a newline");
}

void textEqualsTheFixture(const char* path) {
    std::ifstream in(path, std::ios::binary);
    std::stringstream ss;
    ss << in.rdbuf();
    check(in.good() || in.eof(), std::string("read ") + path);
    check(ss.str() == modtargets::text(),
          std::string("text() differs from ") + path + "; after a deliberate change run mod_targets_test --update " + path);
}

}  // namespace

int main(int argc, char** argv) {
    if (argc >= 2 && std::strcmp(argv[1], "--update") == 0) {
        const char* path = argc > 2 ? argv[2] : "core/tests/mod_targets.txt";
        std::ofstream(path, std::ios::binary) << modtargets::text();
        std::printf("wrote %s\n", path);
        return 0;
    }
    everyTargetKeepsItsNameAndScope();
    legacyTargetsKeepTheirLightAndScale();
    retiredTargetsWriteNothing();
    targetsFollowTheirMetaRow();
    reachFollowsTheScope();
    theStyleKnobsAreTargets();
    theScreenEffectsAreTargets();
    textCarriesEveryRow();
    textEqualsTheFixture(argc > 1 ? argv[1] : "core/tests/mod_targets.txt");
    if (failures) {
        std::printf("%d failure(s)\n", failures);
        return 1;
    }
    std::printf("mod_targets_test: OK\n");
    return 0;
}
