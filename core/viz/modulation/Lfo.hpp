#pragma once
#include <array>
#include <cstdint>

#include "viz/params/Config.hpp"
#include "viz/modulation/ModTable.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz {

enum class LfoWave { Sine, Triangle, /* Every cycle picks a new random value and glides to it. */ RandomGlide };
enum class ModCurve { Linear, Exponential, Logarithmic, Smooth };
enum class ModChainField { Rate, Depth };

enum class LfoTarget {
    None, Speed, Zoom, Rotation, Sway, Retired5 /* was Pulse */, DriftX, DriftY, Warp, Ripple, Morph, Twist, Tile, Retired13 /* was Pixelate */, Posterize,
    ColorShift, PaletteMix /* was Palette blend: writes nothing */, Saturation, Brightness, Intensity, Bloom, Temperature, Turbulence, ChromaAb, Vignette,
    Retired25 /* was Glitch: the slot keeps every later ordinal */, Fisheye, ParticleSize, TrailLength, FluidCurl, FluidRadius, FluidForce, FluidGlow, FluidFade,
    FluidCatchPull, FluidCatchRadius, FlowStrength,
    Retired37 /* was WaterRipple */, Retired38 /* was RippleOverlay */,
    // Retired: a wave's own speed and depth. They write no param.
    Lfo1Rate, Lfo1Depth, Lfo2Rate, Lfo2Depth, Lfo3Rate, Lfo3Depth,
    // Appended: the camera rig's offsets (viz/CameraRig).
    CamFly, CamOrbit, CamPush, CamYaw, CamPitch, CamRoll, CamFov, CamShake,
    // Appended: Liquid mode's Swirl, Push and Dive (viz/liquid), after the camera rig's.
    FlowCurl, FlowForce, EndlessZoomSpeed,
    // Appended: the dive's spiral and where it points (viz/passes/EndlessZoom.hpp).
    DiveTwist, DiveAimX, DiveAimY,
    // Retired: a knob and the palette stack's amounts. They write no param.
    Macro, PaletteAmount1, PaletteAmount3, PaletteAmount4, PaletteAmount5, PaletteAmount6, PaletteAmount7, PaletteAmount8,
    // Appended: where along the palette's ramp the colours sit.
    PaletteShift,
    // Appended: the kaleidoscope's folds (1 off .. 16), the one amount that replaced its switch and count.
    KaleidoFolds,
    LayerMix /* Retired: writes nothing */,
    // Appended: the physics layers (viz/physics): the fluid's mix, the particles' mix, the force that stirs them
    // and where the fluid sits (the simFluid, simParticles, simForce and simLayerOrder params).
    SimFluid, SimParticles, SimForce, SimLayerOrder,
    // Appended: Grow and layers (viz/params/ParamTable.inc), drawn by the family libraries (ordinals 74..77).
    Spawn, Fractal, FrontLayer, BackLayer,
    // Appended: which of a style's own distance formulas draws it (viz/params/ParamTable.inc formula), ordinal 78.
    Formula,
    // Appended: how far a raymarched style takes in the shape graph (viz/params/ParamTable.inc shapes), ordinal 79.
    Shapes,
    // Appended: the soft shadows' darkness and the escape colour's reach (viz/params/ParamTable.inc shadow, escapeColor),
    // ordinals 80 and 81.
    Shadow, EscapeColor,
    // Appended: how much the picture is born and dies (viz/params/ParamTable.inc life, viz/passes/Births), ordinal 82.
    Life,
};
// The names above are the targets as first shipped (viz/modulation/ModTable.hpp kLegacy). Every later ordinal is a field with a mod
// row in viz/params/ParamTable.inc, in slot order, with no name here: a target is data, not an enumerator.
static_assert(static_cast<int>(LfoTarget::Life) == modtable::kLegacyCount - 1, "the named targets are the legacy table's");
// The last ordinal.
inline constexpr LfoTarget kLastLfoTarget = static_cast<LfoTarget>(modtable::kCount - 1);

struct ModChain {
    int slot;
    ModChainField field;
};

// The targets that steered a wave's speed or depth (Lfo1Rate .. Lfo3Depth); a route on one moves nothing.
bool chainOf(LfoTarget target, ModChain& out);
// A target whose field's mod row has kModLight, and the retired Palette blend.
bool isLuminanceTarget(LfoTarget target);

// One slot. Defaults and the period's range are the lfo rows of viz/params/ConfigTable.inc (#423).
struct LfoConfig {
    static constexpr float kDefaultRateSeconds = config::spec(config::Slot::lfo_rateSeconds).defaultValue;
    static constexpr float kMinRateSeconds = config::spec(config::Slot::lfo_rateSeconds).min;
    static constexpr float kMaxRateSeconds = config::spec(config::Slot::lfo_rateSeconds).max;

    bool enabled = false;
    LfoTarget target = LfoTarget::None;
    LfoWave wave = LfoWave::Sine;
    float rateSeconds = kDefaultRateSeconds;
    float depth = config::spec(config::Slot::lfo_depth).defaultValue;
};

float shape(float value, ModCurve curve);
// Moves `r` itself: the per-frame chains (waves, routes) use it so no frame copies the whole set. The field
// moves by v times its mod row's scale, held to its range (a Circular field adds unclamped).
void applyLfoTargetInPlace(SceneParams& r, LfoTarget target, float v);
// The wire slot of the field a target writes; -1 for None and the retired targets.
int paramSlotOf(LfoTarget target);

class LfoEngine {
public:
    static constexpr int kSlots = 3;

    std::array<LfoConfig, kSlots> configs{};

    const std::array<float, kSlots>& tick(float dt);
    // Adds each enabled slot's value to its target's field in `p`, in place.
    void apply(SceneParams& p, const std::array<float, kSlots>& values) const;

private:
    static constexpr float kTau = 6.2831853f;
    static constexpr float kMinRateHz = 0.01f;
    static constexpr float kMaxRateHz = 30.0f;
    // What the random wave draws from: a slot's value in a cycle is a hash of this, the slot and the
    // cycle's number, so it is the same at any frame rate and differs per slot.
    static constexpr std::uint32_t kSeed = 0x9E3779B9u;

    float oscillator(int i, const LfoConfig& c, float dt);
    /* The random wave's value for one cycle of a slot, -1..1. */
    float held(int i, std::uint32_t cycle) const;

    std::array<float, kSlots> phases_{};
    // Whole cycles since the slot started.
    std::array<std::uint32_t, kSlots> cycle_{};
    std::array<float, kSlots> out_{};
};

}  // namespace geode::viz
