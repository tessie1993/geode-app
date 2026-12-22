// Host-side checks for the modulation-target table (core/viz/modulation/ModTargets, #642): which style each LFO,
// envelope and reaction target reaches, which slot a chained target steers, the config defaults and
// ranges, the polarity a source starts on, and the text table the shell reads instead of keeping its own.
// Built and run by CI (.github/workflows/android.yml, "Modulation target host tests"); no GL.
//
//   mod_targets_test core/tests/mod_targets.txt           checks, including text() against the fixture
//   mod_targets_test --update [core/tests/mod_targets.txt]   rewrites the fixture from text() after a deliberate
//                                                            change (run from the repo root, built as in CI)
//
// The fixture pins the table's text. The expected scopes below are each target's reach as first shipped,
// so no target's reach moves unseen; since the scopes are read from the params schema's meta rows
// (#1005 PR 4a), the three Liquid and dive targets carry their Customize control's scope.
#include <algorithm>
#include <cmath>
#include <cstdint>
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
#include "viz/modulation/ReactionDna.hpp"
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

// Every target as first shipped (name, scope), in wire order.
const std::vector<std::pair<const char*, const char*>> kOldTargets = {
    {"NONE", "UNIVERSAL"}, {"SPEED", "SCENE_CLOCK"}, {"ZOOM", "UNIVERSAL"}, {"ROTATION", "UNIVERSAL"},
    {"SWAY", "UNIVERSAL"}, {"RETIRED_5", "UNIVERSAL"}, {"DRIFT_X", "UNIVERSAL"}, {"DRIFT_Y", "UNIVERSAL"},
    {"WARP", "UNIVERSAL"}, {"RIPPLE", "UNIVERSAL"}, {"MORPH", "SHADER_LOOK"}, {"TWIST", "UNIVERSAL"},
    {"TILE", "UNIVERSAL"}, {"RETIRED_13", "UNIVERSAL"}, {"POSTERIZE", "UNIVERSAL"}, {"COLOR_SHIFT", "UNIVERSAL"},
    {"PALETTE_MIX", "SHADER_LOOK"}, {"SATURATION", "UNIVERSAL"}, {"BRIGHTNESS", "UNIVERSAL"}, {"INTENSITY", "UNIVERSAL"},
    {"BLOOM", "UNIVERSAL"}, {"TEMPERATURE", "UNIVERSAL"}, {"TURBULENCE", "TURBULENCE"}, {"CHROMA_AB", "UNIVERSAL"},
    {"VIGNETTE", "UNIVERSAL"}, {"RETIRED_25", "UNIVERSAL"}, {"FISHEYE", "UNIVERSAL"}, {"PARTICLE_SIZE", "PARTICLE_SPRITE"},
    {"TRAIL_LENGTH", "TRAIL_LENGTH"}, {"FLUID_CURL", "FLUID_SIM"}, {"FLUID_RADIUS", "EMITTERS"}, {"FLUID_FORCE", "EMITTERS"},
    {"FLUID_GLOW", "FLUID_SIM"}, {"FLUID_FADE", "FLUID_SIM"}, {"FLUID_CATCH_PULL", "JOURNEY"}, {"FLUID_CATCH_RADIUS", "JOURNEY"},
    {"FLOW_STRENGTH", "UNIVERSAL"}, {"RETIRED_37", "UNIVERSAL"}, {"RETIRED_38", "UNIVERSAL"},
    {"LFO1_RATE", "UNIVERSAL"}, {"LFO1_DEPTH", "UNIVERSAL"}, {"LFO2_RATE", "UNIVERSAL"}, {"LFO2_DEPTH", "UNIVERSAL"},
    {"LFO3_RATE", "UNIVERSAL"}, {"LFO3_DEPTH", "UNIVERSAL"},
    {"CAM_FLY", "UNIVERSAL"}, {"CAM_ORBIT", "UNIVERSAL"}, {"CAM_PUSH", "UNIVERSAL"}, {"CAM_YAW", "UNIVERSAL"},
    {"CAM_PITCH", "UNIVERSAL"}, {"CAM_ROLL", "UNIVERSAL"}, {"CAM_FOV", "UNIVERSAL"}, {"CAM_SHAKE", "UNIVERSAL"},
    // Were UNIVERSAL while this table kept its own scopes; now each is its Customize control's (Flow curl,
    // Flow force, Dive speed), so a wave is offered exactly where the slider is shown.
    {"FLOW_CURL", "FLOW_FIELD_SIM"}, {"FLOW_FORCE", "FLOW_FIELD_SIM"}, {"DIVE_SPEED", "ENDLESS_ZOOM"},
    // Appended after the port: the dive's spiral and aim, on Dive speed's scope.
    {"DIVE_TWIST", "ENDLESS_ZOOM"}, {"DIVE_AIM_X", "ENDLESS_ZOOM"}, {"DIVE_AIM_Y", "ENDLESS_ZOOM"},
    // A macro knob (#owner 2026-11-12): a wave or an envelope turns the knob, which moves what it links.
    {"MACRO", "UNIVERSAL"},
    // The palette stack's amounts and position (viz/colour/Palette.hpp), on their Look controls' scope.
    {"PALETTE_AMOUNT_1", "UNIVERSAL"}, {"PALETTE_AMOUNT_3", "UNIVERSAL"}, {"PALETTE_AMOUNT_4", "UNIVERSAL"},
    {"PALETTE_AMOUNT_5", "UNIVERSAL"}, {"PALETTE_AMOUNT_6", "UNIVERSAL"}, {"PALETTE_AMOUNT_7", "UNIVERSAL"},
    {"PALETTE_AMOUNT_8", "UNIVERSAL"}, {"PALETTE_SHIFT", "UNIVERSAL"},
    // The kaleidoscope's folds, the slider that replaced its switch: on Kaleidoscope's scope.
    {"KALEIDO_FOLDS", "UNIVERSAL"},
    // Customize › Layers' mix (viz/LayerState): added to the Layers page's mix, on every style.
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
    // The style knobs (lib_scene_uniforms' uKnob), saved by their field names: on the styles whose shaders read them.
    {"knobPulse", "KNOB_PULSE"}, {"knobTexture", "KNOB_TEXTURE"}, {"knobFlow", "KNOB_FLOW"}, {"knobTone", "KNOB_TONE"},
    {"knobBuild", "KNOB_BUILD"}, {"knobSpace", "KNOB_SPACE"},
    // The screen effects (the composite's Edge glow and Halftone), saved by their field names: every style has them.
    {"edgeGlow", "UNIVERSAL"}, {"edgeHue", "UNIVERSAL"}, {"halftone", "UNIVERSAL"}, {"halftoneSize", "UNIVERSAL"},
    // Every other continuous Customize slider of the look, ordinals 93 on, in the order ModTable.hpp appends them.
   
    // Every other continuous Customize slider of the look, ordinals 93 on, in the order ModTable.hpp appends them.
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
          "wire ordinals");
    check(paramSlotOf(LfoTarget::Spawn) == static_cast<int>(ParamSlot::spawn) &&
              paramSlotOf(LfoTarget::Fractal) == static_cast<int>(ParamSlot::fractal) &&
              paramSlotOf(LfoTarget::FrontLayer) == static_cast<int>(ParamSlot::frontLayer) &&
              paramSlotOf(LfoTarget::BackLayer) == static_cast<int>(ParamSlot::backLayer),
          "each Grow target writes its own row");
    check(paramSlotOf(LfoTarget::Formula) == static_cast<int>(ParamSlot::formula) && !isLuminanceTarget(LfoTarget::Formula),
          "Formula writes its row, a structural target like Morph and no luminance target");
    check(paramSlotOf(LfoTarget::Shapes) == static_cast<int>(ParamSlot::shapes) && !isLuminanceTarget(LfoTarget::Shapes) &&
              !modtargets::reaches(LfoTarget::Shapes, "plasma") && !modtargets::reaches(LfoTarget::Shapes, "flame_veil"),
          "Shapes writes its row, a structural target, offered only on a style that melts the shape graph in");
    check(paramSlotOf(LfoTarget::Shadow) == static_cast<int>(ParamSlot::shadow) && isLuminanceTarget(LfoTarget::Shadow) &&
              modtargets::reaches(LfoTarget::Shadow, "fold_spire") && !modtargets::reaches(LfoTarget::Shadow, "fold_lace") &&
              !modtargets::reaches(LfoTarget::Shadow, "plasma") && !modtargets::reaches(LfoTarget::Shadow, "flame_veil"),
          "Soft shadows writes its row, held to the flash rate, offered only on a style with a lit surface");
    check(paramSlotOf(LfoTarget::EscapeColor) == static_cast<int>(ParamSlot::escapeColor) && isLuminanceTarget(LfoTarget::EscapeColor) &&
              modtargets::reaches(LfoTarget::EscapeColor, "fold_lace") && modtargets::reaches(LfoTarget::EscapeColor, "bulb_glow") &&
              !modtargets::reaches(LfoTarget::EscapeColor, "plasma") && !modtargets::reaches(LfoTarget::EscapeColor, "flame_veil"),
          "Escape colour writes its row, held to the flash rate, offered only on a family whose folds feed it");
    check(paramSlotOf(LfoTarget::Life) == static_cast<int>(ParamSlot::life) && !isLuminanceTarget(LfoTarget::Life) &&
              modtargets::reaches(LfoTarget::Life, "plasma") && modtargets::reaches(LfoTarget::Life, "flame_veil") &&
              modtargets::reaches(LfoTarget::Life, "pool") && modtargets::reaches(LfoTarget::Life, "glass_gem"),
          "Life writes its row, a structural target, offered on every style");
    for (LfoTarget t : {LfoTarget::Spawn, LfoTarget::Fractal, LfoTarget::FrontLayer, LfoTarget::BackLayer}) {
        // Drawn by the families with a field of their own and by the loose styles on lib_shell (plasma); not by
        // Pool, which grows nothing, Flame (owner), or Glass Gem, traced in closed form.
        check(!isLuminanceTarget(t) && modtargets::reaches(t, "petal_rose") && modtargets::reaches(t, "plasma") &&
                  modtargets::reaches(t, "bulb_classic") && !modtargets::reaches(t, "pool") &&
                  !modtargets::reaches(t, "flame_veil") && !modtargets::reaches(t, "glass_gem"),
              std::string(modtargets::name(t)) + ": a shape, offered on a style that draws it and nowhere else");
    }
    check(paramSlotOf(LfoTarget::KaleidoFolds) == static_cast<int>(ParamSlot::kaleidoFolds) && !isLuminanceTarget(LfoTarget::KaleidoFolds),
          "the kaleidoscope's target writes its folds, a shape and no luminance target");
    check(paramSlotOf(LfoTarget::LayerMix) == static_cast<int>(ParamSlot::layerMix) && isLuminanceTarget(LfoTarget::LayerMix),
          "the layer's mix writes its own row and is held to the flash rate and the route floors");
    // The physics layers' mixes and the fluid's place change the picture's light; their force moves it.
    check(paramSlotOf(LfoTarget::SimFluid) == static_cast<int>(ParamSlot::simFluid) &&
              paramSlotOf(LfoTarget::SimParticles) == static_cast<int>(ParamSlot::simParticles) &&
              paramSlotOf(LfoTarget::SimForce) == static_cast<int>(ParamSlot::simForce) &&
              paramSlotOf(LfoTarget::SimLayerOrder) == static_cast<int>(ParamSlot::simLayerOrder),
          "each physics target writes its own row");
    check(isLuminanceTarget(LfoTarget::SimFluid) && isLuminanceTarget(LfoTarget::SimParticles) &&
              isLuminanceTarget(LfoTarget::SimLayerOrder) && !isLuminanceTarget(LfoTarget::SimForce),
          "the physics mixes and the fluid's place are held to the flash rate and the route floors, the force is not");
    check(paramSlotOf(LfoTarget::PaletteAmount1) == static_cast<int>(ParamSlot::paletteAmount0) &&
              paramSlotOf(LfoTarget::PaletteAmount3) == static_cast<int>(ParamSlot::paletteAmount2) &&
              paramSlotOf(LfoTarget::PaletteAmount8) == static_cast<int>(ParamSlot::paletteAmount7) &&
              paramSlotOf(LfoTarget::PaletteShift) == static_cast<int>(ParamSlot::paletteShift),
          "each palette target writes its own row");
    check(paramSlotOf(LfoTarget::PaletteMix) == static_cast<int>(ParamSlot::paletteAmount1), "Palette blend's target is Palette 2's amount");
    for (LfoTarget t : {LfoTarget::PaletteAmount1, LfoTarget::PaletteAmount3, LfoTarget::PaletteAmount8, LfoTarget::PaletteShift}) {
        check(isLuminanceTarget(t), std::string(modtargets::name(t)) + " is held to the flash rate and the route floors");
    }
}

// The targets as data (viz/modulation/ModTable.hpp, the mod rows of viz/params/ParamTable.inc) keep what the hand-written tables said:
// the luminance set (held to the flash rate and the route floors) and every target's scale, as first shipped.
void legacyTargetsKeepTheirLightAndScale() {
    using T = LfoTarget;
    const std::vector<T> light = {T::ColorShift, T::PaletteMix, T::Saturation, T::Brightness, T::Intensity, T::Bloom, T::Temperature,
                                  T::Vignette, T::PaletteAmount1, T::PaletteAmount3, T::PaletteAmount4, T::PaletteAmount5,
                                  T::PaletteAmount6, T::PaletteAmount7, T::PaletteAmount8, T::PaletteShift, T::LayerMix,
                                  T::SimFluid, T::SimParticles, T::SimLayerOrder, T::Shadow, T::EscapeColor};
    for (int i = 0; i <= static_cast<int>(T::Life); ++i) {
        const auto t = static_cast<T>(i);
        const bool want = std::find(light.begin(), light.end(), t) != light.end();
        check(isLuminanceTarget(t) == want, std::string(modtargets::name(t)) + ": the luminance set is unchanged");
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
    check(paramSlotOf(T::None) < 0 && paramSlotOf(T::Macro) < 0 && paramSlotOf(T::Lfo1Rate) < 0 && paramSlotOf(T::Retired13) < 0 &&
              paramSlotOf(T::Retired25) < 0,
          "None, Macro, the chained and the retired targets write no field");
}

bool retired(LfoTarget t) {
    return t == LfoTarget::Retired5 || t == LfoTarget::Retired13 || t == LfoTarget::Retired25 || t == LfoTarget::Retired37 || t == LfoTarget::Retired38;
}

void onlyTheRetiredSlotsAreHidden() {
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        check(modtargets::offered(t) == !retired(t), std::string("offered ") + modtargets::name(t));
    }
}

// A target's scope and whether it is offered are its field's meta row (viz/params/ParamTable.inc): kMod is set on
// exactly the rows a target writes, a target's scope is its Customize control's, and a retired field's
// target is offered nowhere.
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
    check(modtargets::reaches(LfoTarget::Lfo2Depth, "fluid"), "a chained target reaches every style");
    for (LfoTarget t : {LfoTarget::Retired5, LfoTarget::Retired13, LfoTarget::Retired25, LfoTarget::Retired37, LfoTarget::Retired38}) {
        check(!modtargets::reaches(t, "julia"), "a retired slot reaches nothing");
    }
    check(static_cast<int>(LfoTarget::Retired37) == 37 && static_cast<int>(LfoTarget::Retired38) == 38, "the water slots keep their ordinals");
    check(!modtargets::reaches(static_cast<LfoTarget>(200), "julia"), "an unknown target reaches nothing");
}

void chainedTargetsSteerTheirSlot() {
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        ModChain c{};
        check(modtargets::chainSlot(t) == (chainOf(t, c) ? c.slot : -1), std::string("chain slot of ") + modtargets::name(t));
    }
    check(modtargets::chainSlot(LfoTarget::Lfo3Rate) == 2, "Wave 3 speed steers slot 2");
}

void followersStartUpOnly() {
    check(modtargets::naturalPolarity(ModSource::Lfo) == ModPolarity::Bipolar, "an oscillator swings both ways");
    check(modtargets::naturalPolarity(ModSource::StereoPan) == ModPolarity::Bipolar, "pan swings both ways");
    for (ModSource s : {ModSource::Bass, ModSource::Mid, ModSource::Treble, ModSource::Level, ModSource::Brightness,
                        ModSource::Transient, ModSource::StereoWidth}) {
        check(modtargets::naturalPolarity(s) == ModPolarity::Positive, "a follower starts up only");
    }
}

// Who picks a target decides what it may move (#642 review): a reaction route moves scene params only
// (ReactionEngine skips chained routes); an envelope may steer any wave; a wave only a LATER wave, the
// order LfoEngine::step reads them in. Scene targets follow the style's reach for every picker.
void pickersOfferWhatTheEngineRuns() {
    using modtargets::kPickerEnvelope;
    using modtargets::kPickerReaction;
    check(!modtargets::offeredTo(LfoTarget::Lfo1Rate, "julia", kPickerReaction), "a reaction steers no wave");
    check(modtargets::offeredTo(LfoTarget::Lfo1Rate, "julia", kPickerEnvelope), "an envelope steers wave 1");
    check(modtargets::offeredTo(LfoTarget::Lfo3Depth, "fluid", kPickerEnvelope), "an envelope steers wave 3 anywhere");
    check(!modtargets::offeredTo(LfoTarget::Lfo1Rate, "julia", 0), "wave 1 does not steer itself");
    check(modtargets::offeredTo(LfoTarget::Lfo2Rate, "julia", 0) && modtargets::offeredTo(LfoTarget::Lfo3Depth, "julia", 0),
          "wave 1 steers the later waves");
    check(!modtargets::offeredTo(LfoTarget::Lfo1Depth, "julia", 1), "wave 2 does not steer an earlier wave");
    for (int i = 0; i < modtargets::kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        if (modtargets::chainSlot(t) >= 0) check(!modtargets::offeredTo(t, "julia", 2), "the last wave steers no wave");
    }
    for (int picker : {kPickerReaction, kPickerEnvelope, 0, 1, 2}) {
        check(modtargets::offeredTo(LfoTarget::Morph, "julia", picker) && !modtargets::offeredTo(LfoTarget::Morph, "silk_web", picker),
              "a scene target follows the style's reach for picker " + std::to_string(picker));
        check(!modtargets::offeredTo(LfoTarget::Retired5, "julia", picker) && !modtargets::offeredTo(LfoTarget::Retired25, "julia", picker),
              "a retired slot is offered to no picker");
    }
    check(!modtargets::offeredTo(LfoTarget::Zoom, "julia", 3) && !modtargets::offeredTo(LfoTarget::Zoom, "julia", -3),
          "an unknown picker is offered nothing");
    // A knob is the waves' and the envelopes' on every style, never a reaction route's, and writes no param.
    for (const auto& id : catalogue::allIds()) {
        check(!modtargets::offeredTo(LfoTarget::Macro, id, kPickerReaction), "a reaction route turns no knob on " + id);
        for (int picker : {kPickerEnvelope, 0, 1, 2}) check(modtargets::offeredTo(LfoTarget::Macro, id, picker), "a knob is offered on " + id);
    }
    check(paramSlotOf(LfoTarget::Macro) < 0 && modtargets::chainSlot(LfoTarget::Macro) < 0, "a knob is no param and steers no wave");
}

void offerMaskHasABitPerTarget() {
    for (const auto& id : catalogue::allIds()) {
        for (int picker = modtargets::kPickerReaction; picker < LfoEngine::kSlots; ++picker) {
            modtargets::Mask want;
            for (int i = 0; i < modtargets::kTargetCount; ++i) want[static_cast<size_t>(i)] = modtargets::offeredTo(static_cast<LfoTarget>(i), id, picker);
            check(modtargets::offerMask(id, picker) == want, "offer mask of " + id + " for picker " + std::to_string(picker));
        }
        check(modtargets::offerMask(id, modtargets::kPickerEnvelope) ==
                  [&] {
                      modtargets::Mask m;
                      for (int i = 0; i < modtargets::kTargetCount; ++i) m[static_cast<size_t>(i)] = modtargets::reaches(static_cast<LfoTarget>(i), id);
                      return m;
                  }(),
              "an envelope is offered exactly what reaches " + id);
    }
    // More targets than 64 bits: the hex the shell reads carries every one.
    modtargets::Mask m;
    check(modtargets::hex(m) == "0", "an empty mask is 0");
    m.set(0).set(4);
    check(modtargets::hex(m) == "11", "low bits, no leading zeros");
    m.reset().set(static_cast<size_t>(LfoTarget::PaletteShift));
    check(modtargets::hex(m) == "8" + std::string(16, '0'), "ordinal 67 is the top bit of the seventeenth digit");
    m.reset().set(static_cast<size_t>(LfoTarget::KaleidoFolds));
    check(modtargets::hex(m) == "1" + std::string(17, '0'), "ordinal 68 opens an eighteenth digit");
    m.reset().set(static_cast<size_t>(LfoTarget::LayerMix));
    check(modtargets::hex(m) == "2" + std::string(17, '0'), "ordinal 69 is the second bit of the eighteenth digit");
    m.reset().set(static_cast<size_t>(LfoTarget::SimLayerOrder));
    check(modtargets::hex(m) == "2" + std::string(18, '0'), "ordinal 73 is the second bit of the nineteenth digit");
    m.reset().set(static_cast<size_t>(LfoTarget::BackLayer));
    check(modtargets::hex(m) == "2" + std::string(19, '0'), "ordinal 77 is the second bit of the twentieth digit");
    m.reset().set(static_cast<size_t>(LfoTarget::Shapes));
    check(modtargets::hex(m) == "8" + std::string(19, '0'), "ordinal 79 is the top bit of the twentieth digit");
    m.reset().set(static_cast<size_t>(LfoTarget::Shadow));
    check(modtargets::hex(m) == "1" + std::string(20, '0'), "ordinal 80 opens a twenty-first digit");
    m.reset().set(static_cast<size_t>(LfoTarget::EscapeColor));
    check(modtargets::hex(m) == "2" + std::string(20, '0'), "ordinal 81 is the second bit of the twenty-first digit");
    m.reset().set(static_cast<size_t>(LfoTarget::Life));
    check(modtargets::hex(m) == "4" + std::string(20, '0'), "ordinal 82 is the third bit of the twenty-first digit");
}

// The style knobs are the first targets past the legacy table, ordinals 83..88 in slot order: each writes its own row,
// half the range a full unit (a full-depth wave from 0.5 spans 0..1), held to the flash rate, and offered by every
// picker on a style whose shader reads that knob, never on one that does not: Morph World, Silk, Fluid and Cymatics
// read none, Pool reads Tone alone, the Bulb family no Build and Mandala Dome no Flow.
void theStyleKnobsAreTargets() {
    const char* const fields[] = {"knobPulse", "knobTexture", "knobFlow", "knobTone", "knobBuild", "knobSpace"};
    check(modtargets::kTargetCount >= modtable::kLegacyCount + 6, "the six knobs follow the legacy targets");
    for (int k = 0; k < 6; ++k) {
        const int ordinal = modtable::kLegacyCount + k;
        const auto t = static_cast<LfoTarget>(ordinal);
        const std::string field = fields[k];
        check(ordinal == 83 + k, field + " keeps its wire ordinal");
        check(std::string(modtargets::name(t)) == field, field + " is saved by its field name");
        check(paramSlotOf(t) == SceneParams::slotOf(field) && paramSlotOf(t) == 203 + k, field + " writes its own row");
        check(modtargets::offered(t) && isLuminanceTarget(t) &&
                  modtargets::scopeOf(t) == static_cast<Scope>(static_cast<int>(Scope::KnobPulse) + k),
              field + ": offered on its own knob's scope, held to the flash rate");
        SceneParams p;
        applyLfoTargetInPlace(p, t, 1.0f);
        check(p.get(field) == 1.0f, field + ": a full unit up from 0.5 reaches 1");
        applyLfoTargetInPlace(p, t, -5.0f);
        check(p.get(field) == 0.0f, field + ": held to 0..1");
        for (int picker = modtargets::kPickerReaction; picker < LfoEngine::kSlots; ++picker) {
            for (const char* id : {"plasma", "neon_city", "arbor_willow", "flame_veil", "glass_gem", "life_bug"}) {
                check(modtargets::offeredTo(t, id, picker), field + " is offered on " + id);
            }
            for (const char* id : {"morph_world", "silk_web", "fluid_marble", "cymatics"}) {
                check(!modtargets::offeredTo(t, id, picker), field + " is not offered on " + id);
            }
            check(modtargets::offeredTo(t, "pool", picker) == (k == 3), field + ": Pool reads Tone alone");
            check(modtargets::offeredTo(t, "bulb_glow", picker) == (k != 4), field + ": the Bulb family reads every knob but Build");
            check(modtargets::offeredTo(t, "mandala_dome", picker) == (k != 2), field + ": Mandala Dome reads every knob but Flow");
        }
    }
}

// The screen effects follow the knobs, ordinals 89..92 in slot order: Edge glow, Edge hue, Halftone, Dot size. Each writes
// its own row, held to the flash rate and offered by every picker on every style (the composite draws them over any).
void theScreenEffectsAreTargets() {
    const char* const fields[] = {"edgeGlow", "edgeHue", "halftone", "halftoneSize"};
    const float scales[] = {1.0f, 0.5f, 1.0f, 0.5f};
    check(modtargets::kTargetCount == modtable::kLegacyCount + 59, "the slider targets, then the three finishing controls");
    for (int k = 0; k < 3; ++k) {
        const char* const last[] = {"exposure", "filmic", "sharpen"};
        const auto t = static_cast<LfoTarget>(139 + k);
        check(std::string(modtargets::name(t)) == last[k] && paramSlotOf(t) == 213 + k && isLuminanceTarget(t) &&
                  modtargets::offeredTo(t, "plasma", modtargets::kPickerReaction),
              std::string(last[k]) + ": appended, held to the flash rate, offered everywhere");
    }
    for (int k = 0; k < 4; ++k) {
        const int ordinal = 89 + k;
        const auto t = static_cast<LfoTarget>(ordinal);
        const std::string field = fields[k];
        check(std::string(modtargets::name(t)) == field, field + " is saved by its field name, at its ordinal");
        check(paramSlotOf(t) == SceneParams::slotOf(field) && paramSlotOf(t) == 209 + k, field + " writes its own row");
        check(modtargets::offered(t) && isLuminanceTarget(t) && modtargets::scopeOf(t) == Scope::Universal,
              field + ": offered everywhere, held to the flash rate");
        check(kParamMods[static_cast<size_t>(paramSlotOf(t))].scale == scales[k], field + ": its scale");
        for (int picker = modtargets::kPickerReaction; picker < LfoEngine::kSlots; ++picker) {
            for (const char* id : {"plasma", "morph_world", "silk_web", "fluid_marble", "cymatics", "pool", "life_bug"}) {
                check(modtargets::offeredTo(t, id, picker), field + " is offered on " + id);
            }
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
    check(t.rfind("modulation|3\n", 0) == 0, "header first");
    check(hasLine(t, "config|2|0.05|60|0.3|3"), "config row: default rate, rate range, default depth, slots");
    check(hasLine(t, "target|10|MORPH|SHADER_LOOK|-1|1"), "a scene target row");
    check(hasLine(t, "target|5|RETIRED_5|UNIVERSAL|-1|0") && hasLine(t, "target|13|RETIRED_13|UNIVERSAL|-1|0") &&
              hasLine(t, "target|25|RETIRED_25|UNIVERSAL|-1|0"),
          "the retired rows are not offered");
    check(hasLine(t, "target|37|RETIRED_37|UNIVERSAL|-1|0") && hasLine(t, "target|38|RETIRED_38|UNIVERSAL|-1|0"),
          "nor are the Water style's and the ripple overlay's old slots");
    check(hasLine(t, "target|43|LFO3_RATE|UNIVERSAL|2|1"), "a chained row names its slot");
    check(hasLine(t, "source|0|LFO|BIPOLAR") && hasLine(t, "source|1|BASS|POSITIVE") && hasLine(t, "source|8|STEREO_PAN|BIPOLAR"),
          "source rows carry their natural polarity");
    check(hasLine(t, "curve|3|SMOOTH") && hasLine(t, "wave|4|RANDOM") && hasLine(t, "polarity|2|NEGATIVE"), "enum rows");
    // One reach row per style (and "*" for an id the catalogue does not know): the offer mask, in hex, for a
    // reaction, an envelope and each wave slot, so the shell reads the answer and never works it out.
    const auto row = [](const std::string& id) {
        std::string out = "reach|" + id;
        for (int picker = modtargets::kPickerReaction; picker < LfoEngine::kSlots; ++picker) out += "|" + modtargets::hex(modtargets::offerMask(id, picker));
        return out;
    };
    check(hasLine(t, "target|68|KALEIDO_FOLDS|UNIVERSAL|-1|1"), "the kaleidoscope's row");
    check(hasLine(t, "target|69|LAYER_MIX|UNIVERSAL|-1|1"), "the layer mix's row");
    check(hasLine(t, "target|73|SIM_LAYER_ORDER|UNIVERSAL|-1|1"), "the physics layers' last row");
    check(hasLine(t, "target|78|FORMULA|FORMULA|-1|1"), "Formula's row");
    check(hasLine(t, "target|79|SHAPES|SHAPES|-1|1"), "Shapes' row");
    check(hasLine(t, "target|80|SHADOW|SHADOW|-1|1"), "Soft shadows' row");
    check(hasLine(t, "target|81|ESCAPE_COLOR|ESCAPE|-1|1"), "Escape colour's row");
    check(hasLine(t, "target|82|LIFE|UNIVERSAL|-1|1"), "Life's row");
    check(hasLine(t, "target|83|knobPulse|KNOB_PULSE|-1|1") && hasLine(t, "target|88|knobSpace|KNOB_SPACE|-1|1"),
          "the style knobs' rows");
    check(hasLine(t, "target|89|edgeGlow|UNIVERSAL|-1|1") && hasLine(t, "target|92|halftoneSize|UNIVERSAL|-1|1"),
          "the screen effects' rows, the last");
    for (const auto& id : catalogue::allIds()) check(hasLine(t, row(id)), "reach row of " + id);
    check(hasLine(t, "reach|*" + row("").substr(6)), "the fallback reach row answers as an unknown id");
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
    onlyTheRetiredSlotsAreHidden();
    targetsFollowTheirMetaRow();
    reachFollowsTheScope();
    chainedTargetsSteerTheirSlot();
    followersStartUpOnly();
    pickersOfferWhatTheEngineRuns();
    offerMaskHasABitPerTarget();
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
