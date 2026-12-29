#include "viz/panel/CustomizeControls.hpp"

namespace geode::viz::customize {

namespace {

using W = Widget;
using R = Rule;

constexpr int kOwn = -1;
constexpr int kSeconds = 2;  // ParamUnit::Seconds

// Every control the map places, as the panel used to draw it (was the shell's CustomizeControls).
// A label is the words on the row where they differ from the key, the key the user keeps and searches by.
const std::vector<Control>& table() {
    static const std::vector<Control> kControls = {
        // Look
        {"Palette", W::Palette, "palette", nullptr, kOwn, R::Always, false},
        {"Brightness", W::Slider, "brightness", nullptr, kOwn, R::Always, false},
        {"Saturation", W::Slider, "saturation", nullptr, kOwn, R::Always, false},
        {"Bloom", W::Slider, "bloom", "Glow", kOwn, R::Always, false},
        {"Hue shift", W::Slider, "colorShift", "Colour shift", kOwn, R::Always, false},
        {"Hue range", W::Slider, "hueRange", "Colour range", kOwn, R::Always, false},
        {"Temperature", W::Slider, "temperature", "Warmth", kOwn, R::Always, false},
        {"Contrast", W::Slider, "contrast", nullptr, kOwn, R::Always, false},
        {"Gamma", W::Slider, "gamma", "Midtones", kOwn, R::Always, false},
        {"Exposure", W::Slider, "exposure", nullptr, kOwn, R::Always, false},
        {"Filmic", W::Slider, "filmic", "Film look", kOwn, R::Always, false},
        {"Intensity", W::Slider, "intensity", nullptr, kOwn, R::Always, false},
        // The shading pass (lib_shade): the key's soft shadows (catalogue::Scope::Shadow) and the escape colour
        // (catalogue::Scope::Escape) on the raymarched families.
        {"Soft shadows", W::Slider, "shadow", nullptr, kOwn, R::Always, false},
        {"Escape colour", W::Slider, "escapeColor", "Fractal colour", kOwn, R::Always, false},
        // Shape
        {"Morph", W::Slider, "morph", nullptr, kOwn, R::Always, false},
        {"Detail", W::Slider, "marchDetail", nullptr, kOwn, R::Always, false},
        {"Domain warp", W::Slider, "warp", "Warp", kOwn, R::Always, false},
        {"Twist", W::Slider, "twist", nullptr, kOwn, R::Always, false},
        {"Ripple", W::Slider, "ripple", nullptr, kOwn, R::Always, false},
        {"Turbulence", W::Slider, "turbulence", nullptr, kOwn, R::Always, false},
        // Births on every style (viz/passes/Births): 0 draws as before.
        {"Life", W::Slider, "life", nullptr, kOwn, R::Always, false},
        {"Mirror", W::Check, "mirror", nullptr, kOwn, R::Always, false},
        {"Tile", W::Slider, "tile", nullptr, kOwn, R::Always, false},
        // Grow & layers: shapes the family libraries draw (catalogue::Scope::FamilyForm), Formula the styles that keep formulas.
        {"Spawn", W::Slider, "spawn", "More copies", kOwn, R::Always, false},
        {"Fractal", W::Slider, "fractal", "Grow fractals", kOwn, R::Always, false},
        {"Front layer", W::Slider, "frontLayer", "Front depth", kOwn, R::Always, false},
        {"Back layer", W::Slider, "backLayer", "Back depth", kOwn, R::Always, false},
        {"Formula", W::Slider, "formula", "Shape variant", kOwn, R::Always, false},
        // Shapes: how far the shape graph melts into a raymarched style's form (catalogue::Scope::Shapes).
        {"Shapes", W::Slider, "shapes", nullptr, kOwn, R::Always, false},
        // The style knobs (catalogue::Scope::KnobPulse .. KnobSpace): each shows where the style reads it; 0.5 is as tuned.
        {"Pulse", W::Slider, "knobPulse", nullptr, kOwn, R::Always, false, "customize_knob_pulse"},
        {"Texture", W::Slider, "knobTexture", nullptr, kOwn, R::Always, false, "customize_knob_texture"},
        {"Flow", W::Slider, "knobFlow", nullptr, kOwn, R::Always, false, "customize_knob_flow"},
        {"Tone", W::Slider, "knobTone", nullptr, kOwn, R::Always, false, "customize_knob_tone"},
        {"Build", W::Slider, "knobBuild", nullptr, kOwn, R::Always, false, "customize_knob_build"},
        {"Space", W::Slider, "knobSpace", nullptr, kOwn, R::Always, false, "customize_knob_space"},
        {"Particle shape", W::Chips, "particleShape", nullptr, kOwn, R::Always, false},
        {"Particle size", W::Slider, "particleSize", nullptr, kOwn, R::Always, false},
        {"Density", W::Slider, "density", nullptr, kOwn, R::Always, false},
        {"Particle life (s)", W::Slider, "fluidParticleLife", nullptr, kOwn, R::Always, false},
        {"Particle drag", W::Slider, "fluidParticleDrag", nullptr, kOwn, R::Always, false},
        {"Path", W::Chips, "fluidSpawnPath", nullptr, kOwn, R::Always, false},
        {"Spawn points", W::IntSlider, "fluidSpawnPoints", "Start points", kOwn, R::Always, false},
        {"Progression", W::Slider, "fluidSpawnProgress", nullptr, kOwn, R::Always, false},
        {"Catch points", W::IntSlider, "fluidCatchPoints", "Pull points", kOwn, R::Always, false},
        {"Catch pull", W::Slider, "fluidCatchPull", "Pull strength", kOwn, R::CatchPoints, false},
        {"Catch radius", W::Slider, "fluidCatchRadius", "Pull reach", kOwn, R::CatchPoints, false},
        {"Hit pattern", W::Chips, "fluidBeatPattern", nullptr, kOwn, R::Always, false},
        {"Hit splats", W::IntSlider, "fluidBeatSplats", "Splashes per hit", kOwn, R::Always, false},
        {"Stirrers", W::IntSlider, "fluidStirrers", nullptr, kOwn, R::Always, false},
        {"Stirrer speed", W::Slider, "fluidStirrerSpeed", nullptr, kOwn, R::Always, false},
        {"Fluid splat radius", W::Slider, "fluidSplatRadius", "Splash size", kOwn, R::Always, false},
        {"Radius on hit", W::Slider, "fluidRadiusPulse", nullptr, kOwn, R::Always, false},
        {"Fluid splat force", W::Slider, "fluidSplatForce", "Splash force", kOwn, R::Always, false},
        {"Bass pump", W::Check, "fluidBassPump", nullptr, kOwn, R::Always, false},
        {"Treble sparkle", W::Check, "fluidSparkle", nullptr, kOwn, R::Always, false},
        {"Fluid quality", W::Pick, "fluidQuality", nullptr, kOwn, R::Always, false},
        // Motion
        {"Speed", W::Slider, "speed", nullptr, kOwn, R::Always, false},
        {"Zoom", W::Slider, "zoom", nullptr, kOwn, R::Always, false},
        {"Rotation", W::Slider, "rotation", nullptr, kOwn, R::Always, false},
        {"Sway", W::Slider, "sway", nullptr, kOwn, R::Always, false},
        {"Drift X", W::Slider, "driftX", "Drift sideways", kOwn, R::Always, false},
        {"Drift Y", W::Slider, "driftY", "Drift up and down", kOwn, R::Always, false},
        {"Camera shake", W::Slider, "motionAmount", "Camera shake from music", kOwn, R::Always, false},
        {"Spin", W::Slider, "motionDrift", nullptr, kOwn, R::Always, false},
        // Dive
        {"Endless zoom", W::Check, "endlessZoom", "Endless dive", kOwn, R::Always, false},
        {"Dive speed", W::Slider, "endlessZoomSpeed", nullptr, kOwn, R::DiveOrLiquid, false},
        {"Ring spacing", W::Slider, "diveSpacing", nullptr, kOwn, R::Tunnel, false},
        {"Tunnel shape", W::Slider, "diveShape", nullptr, kOwn, R::Tunnel, false},
        {"Dive blend", W::Slider, "diveBlend", "Soft edges", kOwn, R::Tunnel, false},
        {"Depth fade", W::Slider, "diveFog", nullptr, kOwn, R::Tunnel, false},
        {"Dive twist", W::Slider, "diveTwist", "Spiral", kOwn, R::Tunnel, false},
        {"Dive aim X", W::Slider, "diveAimX", "Aim sideways", kOwn, R::Tunnel, false},
        {"Dive aim Y", W::Slider, "diveAimY", "Aim up and down", kOwn, R::Tunnel, false},
        {"Dive lens", W::Slider, "diveLens", "Lens", kOwn, R::Tunnel, false},
        {"Music follow", W::Slider, "diveFollow", nullptr, kOwn, R::Follow, false},
        {"Travel zoom", W::Slider, "camFlat", nullptr, kOwn, R::Always, false},
        // Camera. Below zero Fly travels backward, and a flat style zooms out instead of in.
        {"Camera path", W::Chips, "camPath", nullptr, kOwn, R::Always, false},
        {"Fly speed", W::Slider, "camFly", nullptr, kOwn, R::Always, false},
        {"Field of view", W::Slider, "camFov", nullptr, kOwn, R::Always, false},
        {"Swing", W::Slider, "camOrbit", nullptr, kOwn, R::Always, false},
        {"Push in", W::Slider, "camPush", nullptr, kOwn, R::Always, false},
        {"Look turn", W::Slider, "camYaw", nullptr, kOwn, R::Always, false},
        {"Look tilt", W::Slider, "camPitch", nullptr, kOwn, R::Always, false},
        {"Roll", W::Slider, "camRoll", nullptr, kOwn, R::Always, false},
        {"Handheld shake", W::Slider, "camShake", "Handheld wobble", kOwn, R::Always, false},
        {"Tilt phone to look", W::Check, "camGyro", nullptr, kOwn, R::Always, false},
        // One finger never reaches the visual (ui/VisualGestures); the look follows a two-finger drag.
        {"Drag to look", W::Check, "camTouch", "Two-finger drag to look", kOwn, R::Always, false},
        {"Camera smoothing", W::Slider, "camSmooth", nullptr, kOwn, R::Always, false},
        // Music
        {"Audio drive", W::Slider, "audioDrive", "Sound strength", kOwn, R::Always, false},
        {"Reaction strength", W::Slider, "reactAmount", nullptr, kOwn, R::Always, false},
        {"Reaction DNA", W::Piece, "", "customize_personality", kOwn, R::Always, false},
        {"Bass gain", W::Slider, "bassGain", "Bass", kOwn, R::Always, false},
        {"Mid gain", W::Slider, "midGain", "Mids", kOwn, R::Always, false},
        {"Treble gain", W::Slider, "trebGain", "Highs", kOwn, R::Always, false},
        // Effects
        {"Trails", W::Check, "trails", nullptr, kOwn, R::Always, false},
        {"Vignette", W::Slider, "vignette", "Dark edges", kOwn, R::Always, false},
        {"Trail length", W::Slider, "trailLength", nullptr, kOwn, R::Trails, false},
        {"Trail zoom (echo in/out)", W::Slider, "trailZoom", "Trail zoom", kOwn, R::Trails, false},
        {"Trail warp (liquid echo)", W::Slider, "trailWarp", "Trail ripple", kOwn, R::Trails, false},
        {"Chromatic aberration", W::Slider, "chromaAb", "Colour fringe", kOwn, R::Always, false},
        {"Sharpen", W::Slider, "sharpen", nullptr, kOwn, R::Always, false},
        {"Fisheye", W::Slider, "fisheye", "Bulge", kOwn, R::Always, false},
        {"Film grain", W::Slider, "grain", nullptr, kOwn, R::Always, false},
        {"Scanlines", W::Slider, "scanlines", nullptr, kOwn, R::Always, false},
        {"Posterize", W::Slider, "posterize", "Fewer colours", kOwn, R::Always, false},
        {"Duotone", W::Check, "duotone", "Two-colour", kOwn, R::Always, false},
        {"Solarize", W::Check, "solarize", nullptr, kOwn, R::Always, false},
        {"Invert", W::Check, "invert", "Invert colours", kOwn, R::Always, false},
        // The screen effects (Stylise): off at 0 on every style.
        // The flying particles (viz/flying): off at 0 on every style.
        {"Flying particles", W::Slider, "flyAmount", "Amount", kOwn, R::Always, false, "customize_fly_amount"},
        {"Flying music", W::Slider, "flyMusic", "Follow the music", kOwn, R::Flying, false, "customize_fly_music"},
        {"Flying speed", W::Slider, "flySpeed", "Toward you", kOwn, R::Flying, false, "customize_fly_speed"},
        {"Flying rise", W::Slider, "flyRise", "Rise or fall", kOwn, R::Flying, false, "customize_fly_rise"},
        {"Flying swirl", W::Slider, "flySwirl", "Wind swirl", kOwn, R::Flying, false, "customize_fly_swirl"},
        {"Flying burst", W::Slider, "flyPush", "Burst", kOwn, R::Flying, false, "customize_fly_push"},
        {"Flying streaks", W::Slider, "flyStreak", "Streaks", kOwn, R::Flying, false, "customize_fly_streak"},
        {"Flying size", W::Slider, "flySize", "Size", kOwn, R::Flying, false, "customize_fly_size"},
        {"Edge glow", W::Slider, "edgeGlow", nullptr, kOwn, R::Always, false, "customize_edge_glow"},
        {"Edge hue", W::Slider, "edgeHue", "Edge colour", kOwn, R::Always, false, "customize_edge_hue"},
        {"Glide time", W::Slider, "paramFadeSec", nullptr, kSeconds, R::Always, false},
        // Liquid
        {"Flow field on", W::Liquid, "flowEnabled", "Liquid mode", kOwn, R::Always, false},
        {"Flow strength", W::Slider, "flowStrength", "Liquidity", kOwn, R::Liquid, false},
        {"Flow force", W::Slider, "flowForce", "Push", kOwn, R::Liquid, false},
        {"Flow curl", W::Slider, "flowCurl", "Swirl", kOwn, R::Liquid, false},
        {"Born inside", W::Chips, "liquidBorn", nullptr, kOwn, R::Liquid, false},
        {"Colour age", W::Chips, "liquidAge", nullptr, kOwn, R::Liquid, false},
        {"Surface", W::Chips, "liquidSurface", nullptr, kOwn, R::Liquid, false},
        // Engine: Fluid's solver and look, and Cymatics' plate.
        {"Solver iterations", W::IntSlider, "fluidIterations", "Accuracy", kOwn, R::Always, false},
        {"Fluid curl", W::Slider, "fluidCurl", "Fluid swirl", kOwn, R::FluidStyle, false},
        {"Motion fade", W::Slider, "fluidVelocityDissipation", nullptr, kOwn, R::Always, false},
        {"Fluid fade", W::Slider, "fluidDensityDissipation", nullptr, kOwn, R::Always, false},
        {"Chromatic aging", W::Slider, "fluidChromaticAging", "Colour ageing", kOwn, R::Always, false},
        {"Pressure", W::Slider, "fluidPressure", nullptr, kOwn, R::Always, false},
        {"Curl from mids", W::Slider, "fluidCurlAudio", "Swirl from the mids", kOwn, R::Always, false},
        {"Fade when quiet", W::Slider, "fluidFadeAudio", nullptr, kOwn, R::Always, false},
        {"Shading (embossed ink)", W::Check, "fluidShading", "Embossed ink", kOwn, R::Always, false},
        {"Glow (fluid)", W::Check, "fluidBloom", "Fluid's own glow", kOwn, R::Always, false},
        {"Fluid glow", W::Slider, "fluidBloomIntensity", "Fluid's own glow amount", kOwn, R::FluidGlow, false},
        {"Glow threshold", W::Slider, "fluidBloomThreshold", "Fluid glow threshold", kOwn, R::FluidGlow, false},
        {"Glow from loudness", W::Slider, "fluidBloomAudio", "Fluid glow from volume", kOwn, R::Always, false},
        {"Sunrays", W::Check, "fluidSunrays", nullptr, kOwn, R::Always, false},
        {"Sunrays weight", W::Slider, "fluidSunraysWeight", "Sunray strength", kOwn, R::Sunrays, false},
        {"Palette cycle", W::Slider, "fluidPaletteCycleSpeed", nullptr, kOwn, R::Always, false},
        {"Particle brightness", W::Slider, "fluidParticleBrightness", nullptr, kOwn, R::Always, false},
        {"Particle layer", W::Check, "fluidParticlesEnabled", nullptr, kOwn, R::Always, false},
        {"Ink layer", W::Check, "fluidDyeEnabled", nullptr, kOwn, R::Always, false},
        {"Geometry", W::Geometry, "cymaticsGeometry", nullptr, kOwn, R::Always, false},
        {"Fundamental (Hz)", W::Slider, "cymaticsFundamental", "Base note (Hz)", kOwn, R::Always, true},
        {"Standing waves", W::IntSlider, "cymaticsModes", nullptr, kOwn, R::Always, false},
        {"Tonal focus", W::Slider, "cymaticsFocus", nullptr, kOwn, R::Always, false},
        {"Plate ring", W::Slider, "cymaticsRing", nullptr, kOwn, R::Always, false},
        {"Field scale", W::Slider, "cymaticsScale", nullptr, kOwn, R::Always, false},
        {"Wave flow", W::Slider, "cymaticsFlow", nullptr, kOwn, R::Always, false},
        {"Field swirl", W::Slider, "cymaticsSwirl", nullptr, kOwn, R::Always, false},
        {"Fill", W::Slider, "cymaticsFill", nullptr, kOwn, R::Always, false},
        {"Nodal lines", W::Slider, "cymaticsLine", "Still lines", kOwn, R::Always, false},
        {"Nodal glow", W::Slider, "cymaticsGlow", "Line glow", kOwn, R::Always, false},
        {"Iridescence", W::Slider, "cymaticsIridescence", "Rainbow sheen", kOwn, R::Always, false},
        {"Caustic sheen", W::Slider, "cymaticsCaustic", "Light ripples", kOwn, R::Always, false},
        // Panel pieces. A piece's label is a PanelText id: the shell's words Pro and the screen reader name it by.
        {"@macros", W::Piece, "", "", kOwn, R::Always, false},
        {"@macro_editor", W::Piece, "", "macro_editor_title", kOwn, R::Always, false},
        {"@palette_maker", W::Piece, "", "customize_your_colours", kOwn, R::Unsearched, false},
        {"@song_events", W::Piece, "", "customize_song_events", kOwn, R::Always, false},
        {"@rise_fall", W::Piece, "", "", kOwn, R::Always, false},
        {"@transition_style", W::Piece, "", "", kOwn, R::Always, false},
        {"@transition_length", W::Piece, "", "customize_transition_length", kSeconds, R::Transition, false},
        {"@reactions", W::Piece, "", "customize_reactions", kOwn, R::Always, false},
        {"@envelopes", W::Piece, "", "customize_envelopes", kOwn, R::Unsearched, false},
        {"@waves", W::Piece, "", "customize_waves", kOwn, R::Unsearched, false},
        {"@layers", W::Piece, "", "customize_layers", kOwn, R::Always, false},
        {"@shader_code", W::Piece, "", "customize_shader_code", kOwn, R::Unsearched, false},
    };
    return kControls;
}

}  // namespace

const std::vector<Control>& controls() { return table(); }

const Control* controlOfField(std::string_view field) {
    if (field.empty()) return nullptr;
    for (const auto& c : table()) {
        if (field == c.field) return &c;
    }
    return nullptr;
}

}  // namespace geode::viz::customize
