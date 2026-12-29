#include "viz/panel/CustomizeMap.hpp"

#include <algorithm>
#include <iterator>
#include <mutex>

#include "viz/panel/ParamRandomizer.hpp"

namespace geode::viz::customize {

namespace {

using C = Category;
using S = Show;
using catalogue::Kind;
using catalogue::Scope;

// The owner's design (issue #333): Basics are the two to four controls a listener reaches for
// first, and free; the sections under them go deeper, then Expert last. Order inside a section is
// the order the panel draws it.
const std::vector<Section>& table() {
    static const std::vector<Section> kSections = {
        {C::QuickKnobs, "basics", true, S::Always, {"@macros"}},
        // Turning the knobs is free; making them and choosing what they move is the deeper layer.
        {C::QuickKnobs, "knob_editor", false, S::Always, {"@macro_editor"}},

        {C::Look, "basics", true, S::Always, {"Palette", "Brightness", "Saturation", "Bloom"}},
        // Your colours: the colour picker and eyedropper, first under the one palette list they add to. The
        // colour maps are palettes of that list (the stack's library), so they have no control of their own.
        {C::Look, "palette_maker", false, S::Always, {"@palette_maker"}},
        {C::Look, "colour_detail", false, S::Always, {"Hue shift", "Hue range", "Temperature", "Escape colour"}},
        {C::Look, "light_detail", false, S::Always, {"Exposure", "Filmic", "Contrast", "Gamma", "Intensity", "Soft shadows"}},

        // The auto-director's switch is not a Customize control: it is Visuals › Settings' first row (and
        // Settings › Visual playback), since it changes the look with the song rather than being part of it.
        {C::Music, "basics", true, S::Always, {"Audio drive", "Reaction strength", "Reaction DNA"}},
        // Song events (viz/modulation/Responder): each event row and the responses it plays, the page that edits them.
        {C::Music, "song_events", false, S::Always, {"@song_events"}},
        {C::Music, "listening", false, S::Always, {"Bass gain", "Mid gain", "Treble gain", "@rise_fall"}},
        // What reacts to what stays with the music; the waves and envelopes, slot editors for the deep
        // end, are Expert's (owner, 2026-11-12).
        {C::Music, "reactions", false, S::Always, {"@reactions"}},

        {C::Shape, "basics", true, S::Always, {"Morph", "Detail"}},
        {C::Shape, "form", false, S::Always, {"Domain warp", "Twist", "Ripple", "Turbulence", "Life"}},
        {C::Shape, "symmetry", false, S::Always, {"Mirror", "Tile"}},
        // Grow and layers: what the family libraries draw (catalogue::Scope::FamilyForm), for the music to move.
        {C::Shape, "grow", false, S::Always, {"Spawn", "Fractal", "Front layer", "Back layer", "Formula", "Shapes"}},
        // The style knobs: six roles each style reads its own way (catalogue::Scope::KnobPulse .. KnobSpace), for the music to move.
        {C::Shape, "style_knobs", false, S::Always, {"Pulse", "Texture", "Flow", "Tone", "Build", "Space"}},
        {C::Shape,
         "particles",
         false,
         S::Particles,
         {"Particle shape", "Particle size", "Density", "Particle life (s)", "Particle drag"}},
        // The style's own scene controls from the old Style page: where the particles and colour of
        // a Fluid or Curl Flow style are born, and what the hits throw into it.
        {C::Shape,
         "journey",
         false,
         S::Always,
         {"Path", "Spawn points", "Progression", "Catch points", "Catch pull", "Catch radius"}},
        // What the hits throw, what stirs between them, and how hard the solver works: three groups, so
        // the panel's collapsed list reads by purpose instead of one eleven-row block.
        {C::Shape,
         "emitters",
         false,
         S::Always,
         {"Hit pattern", "Hit splats", "Fluid splat radius", "Radius on hit", "Fluid splat force", "Bass pump",
          "Treble sparkle"}},
        {C::Shape, "stirrers", false, S::Always, {"Stirrers", "Stirrer speed"}},
        {C::Shape, "fluid_quality", false, S::Always, {"Fluid quality"}},

        {C::Motion, "basics", true, S::Always, {"Speed", "Zoom", "Rotation"}},
        {C::Motion, "drift", false, S::Always, {"Sway", "Drift X", "Drift Y"}},
        // Spin shows only on the styles that turn (catalogue::Scope::Spin); 0 holds them still.
        {C::Motion, "inner_motion", false, S::Always, {"Camera shake", "Spin"}},

        {C::Effects, "basics", true, S::Always, {"Trails", "Vignette", "@transition_style"}},
        // Sparks in depth in front of any style (viz/flying): how many, how they look, then how they move.
        {C::Effects,
         "flying",
         false,
         S::Always,
         {"Flying particles", "Flying music", "Flying speed", "Flying rise", "Flying swirl", "Flying burst", "Flying streaks",
          "Flying size"}},
        {C::Effects, "trail_detail", false, S::Always, {"Trail length", "Trail zoom (echo in/out)", "Trail warp (liquid echo)"}},
        {C::Effects, "lens", false, S::Always, {"Sharpen", "Chromatic aberration", "Fisheye"}},
        {C::Effects, "film", false, S::Always, {"Film grain", "Scanlines", "Posterize", "Duotone", "Solarize", "Invert"}},
        // The screen effects the composite lays over any style (viz/passes/CompositeTerms.hpp), each amount then its detail.
        {C::Effects, "stylise", false, S::Always, {"Edge glow", "Edge hue"}},
        {C::Effects, "transition_detail", false, S::Always, {"@transition_length", "Glide time"}},

        {C::Camera, "basics", true, S::Always, {"Camera path", "Fly speed"}},
        {C::Camera, "framing", false, S::Always, {"Field of view", "Swing", "Push in", "Look turn", "Look tilt", "Roll"}},
        {C::Camera, "feel", false, S::Always, {"Handheld shake", "Tilt phone to look", "Drag to look", "Camera smoothing"}},

        // The endless zoom (viz/passes/EndlessZoom.hpp): on, and how fast, then the tunnel it draws.
        {C::Dive, "basics", true, S::Always, {"Endless zoom", "Dive speed"}},
        {C::Dive, "tunnel", false, S::Always, {"Ring spacing", "Tunnel shape", "Dive blend", "Depth fade"}},
        {C::Dive, "spiral_aim", false, S::Always, {"Dive twist", "Dive aim X", "Dive aim Y", "Dive lens"}},
        {C::Dive, "travel", false, S::Always, {"Music follow", "Travel zoom"}},

        {C::Liquid, "basics", true, S::Always, {"Flow field on", "Flow strength"}},
        {C::Liquid, "push_swirl", false, S::Always, {"Flow force", "Flow curl"}},
        {C::Liquid, "surface", false, S::Always, {"Born inside", "Colour age", "Surface"}},

        // The style's own engine (Fluid, Cymatics): one section each, split so no list runs
        // past a dozen rows; each shows only where its controls reach, and the category only with one.
        {C::Engine,
         "fluid_flow",
         false,
         S::Engine,
         {"Solver iterations", "Fluid curl", "Motion fade", "Fluid fade", "Chromatic aging", "Pressure",
          "Curl from mids", "Fade when quiet"}},
        {C::Engine,
         "fluid_look",
         false,
         S::Engine,
         {"Shading (embossed ink)", "Glow (fluid)", "Fluid glow", "Glow threshold", "Glow from loudness",
          "Sunrays", "Sunrays weight", "Palette cycle"}},
        {C::Engine, "fluid_layers", false, S::Engine, {"Particle brightness", "Particle layer", "Ink layer"}},
        {C::Engine,
         "plate",
         false,
         S::Engine,
         {"Geometry", "Fundamental (Hz)", "Standing waves", "Tonal focus", "Plate ring", "Field scale", "Wave flow",
          "Field swirl"}},
        {C::Engine,
         "plate_look",
         false,
         S::Engine,
         {"Fill", "Nodal lines", "Nodal glow", "Iridescence", "Caustic sheen"}},

        {C::Expert, "waves", false, S::Always, {"@waves"}},
        {C::Expert, "envelopes", false, S::Always, {"@envelopes"}},
        {C::Expert, "layers", false, S::Always, {"@layers"}},
        {C::Expert, "shader_code", false, S::ShaderCode, {"@shader_code"}},
    };
    return kSections;
}

const std::vector<HeldControl>& held() {
    static const std::vector<HeldControl> kHeld = {
        {"Detail", {"marchDetail"}, std::nullopt},
        {"Travel zoom", {"camFlat"}, std::nullopt},
        {"Dive aim X", {"diveAimX"}, std::nullopt},
        {"Dive aim Y", {"diveAimY"}, std::nullopt},
        {"Music follow", {"diveFollow"}, std::nullopt},
        {"Push in", {"camPush"}, std::nullopt},
        {"Look turn", {"camYaw"}, std::nullopt},
        {"Look tilt", {"camPitch"}, std::nullopt},
        {"Roll", {"camRoll"}, std::nullopt},
        {"Camera smoothing", {"camSmooth"}, std::nullopt},
        {"Drag to look", {"camTouch"}, std::nullopt},
        {"Tilt phone to look", {"camGyro"}, std::nullopt},
        {"Reaction strength", {"reactAmount"}, std::nullopt},
        {"Flow field on", {"flowEnabled"}, std::nullopt},
        {"Born inside", {"liquidBorn"}, std::nullopt},
        {"Colour age", {"liquidAge"}, std::nullopt},
        {"Surface", {"liquidSurface"}, std::nullopt},
        {"Glide time", {"paramFadeSec"}, std::nullopt},
        // Whether a turning style spins is the user's alone: no roll moves it.
        {"Spin", {"motionDrift"}, std::nullopt},
        // Grow and layers: no roll deals them (ParamRandomizer's neverRolled); their scope is their meta row's.
        {"Spawn", {"spawn"}, std::nullopt},
        {"Fractal", {"fractal"}, std::nullopt},
        {"Front layer", {"frontLayer"}, std::nullopt},
        {"Back layer", {"backLayer"}, std::nullopt},
        {"Formula", {"formula"}, std::nullopt},
        {"Shapes", {"shapes"}, std::nullopt},
        // The shading pass: no roll deals them (ParamRandomizer's neverRolled); their scope is their meta row's.
        {"Soft shadows", {"shadow"}, std::nullopt},
        {"Escape colour", {"escapeColor"}, std::nullopt},
        // Births (viz/passes/Births): Universal, no roll deals it.
        {"Life", {"life"}, std::nullopt},
        // The style knobs: no roll deals them (ParamRandomizer's neverRolled); their scope is their meta row's.
        {"Pulse", {"knobPulse"}, std::nullopt},
        {"Texture", {"knobTexture"}, std::nullopt},
        {"Flow", {"knobFlow"}, std::nullopt},
        {"Tone", {"knobTone"}, std::nullopt},
        {"Build", {"knobBuild"}, std::nullopt},
        {"Space", {"knobSpace"}, std::nullopt},
        // The screen effects: no roll deals them (ParamRandomizer's neverRolled); Universal, as their meta rows say.
        // Exposure: no roll deals it (Brightness's roll covers the light).
        {"Exposure", {"exposure"}, std::nullopt},
        {"Edge glow", {"edgeGlow"}, std::nullopt},
        {"Edge hue", {"edgeHue"}, std::nullopt},
        // The flying particles: no roll deals them; Universal.
        {"Flying particles", {"flyAmount"}, std::nullopt},
        {"Flying music", {"flyMusic"}, std::nullopt},
        {"Flying speed", {"flySpeed"}, std::nullopt},
        {"Flying rise", {"flyRise"}, std::nullopt},
        {"Flying swirl", {"flySwirl"}, std::nullopt},
        {"Flying burst", {"flyPush"}, std::nullopt},
        {"Flying streaks", {"flyStreak"}, std::nullopt},
        {"Flying size", {"flySize"}, std::nullopt},
        {"Progression", {"fluidSpawnProgress"}, Scope::Journey},
        {"Fluid quality", {"fluidQuality"}, Scope::Emitters},
        {"Particle layer", {"fluidParticlesEnabled"}, Scope::FluidSim},
        {"Ink layer", {"fluidDyeEnabled"}, Scope::FluidSim},
        // Panel pieces that are not one parameter.
        {"@macros", {}, std::nullopt},
        {"@macro_editor", {}, std::nullopt},
        {"@palette_maker", {}, std::nullopt},
        {"@song_events", {}, std::nullopt},
        {"@rise_fall", {}, Scope::BandGains},
        {"@transition_style", {}, std::nullopt},
        {"@transition_length", {}, std::nullopt},
        {"@reactions", {}, std::nullopt},
        {"@waves", {}, std::nullopt},
        {"@envelopes", {}, std::nullopt},
        {"@layers", {}, std::nullopt},
        {"@shader_code", {}, std::nullopt},
    };
    return kHeld;
}

constexpr const char* kCategoryNames[] = {"QUICK_KNOBS", "LOOK",   "MUSIC", "SHAPE",  "MOTION", "EFFECTS",
                                          "CAMERA",      "DIVE",   "LIQUID", "ENGINE", "EXPERT"};
static_assert(std::size(kCategoryNames) == kCategoryCount, "one name per category");
constexpr const char* kShowNames[] = {"ALWAYS", "PARTICLES", "ENGINE", "SHADER_CODE"};

// The tab titles, in panel order. Look reads "Colour" and Engine "Style extras": their names above are in
// saved keep sets, opened groups and presets' locks, so only the words changed.
constexpr const char* kCategoryTitles[] = {"Quick knobs", "Colour", "Music",  "Shape",        "Motion", "Effects",
                                           "Camera",      "Dive",   "Liquid", "Style extras", "Expert"};
static_assert(std::size(kCategoryTitles) == kCategoryCount, "one title per category");

// The group headers, by section id (one with no row here reads as its words): the title, and the line under it that says what is inside ("" where
// nothing folds: Basics is drawn open, and the wave and envelope groups are the modulation screens').
struct SectionWords {
    const char* id;
    const char* title;
    const char* what;
};
constexpr SectionWords kSectionWords[] = {
    {"basics", "Basics", ""},
    {"knob_editor", "Make your own knobs", "Name them and choose what each one turns"},
    {"palette_maker", "Your colours", "Up to eight you pick and can save"},
    {"colour_detail", "Colour detail", "Shift, range and warmth"},
    {"light_detail", "Light detail", "Exposure, contrast and midtones"},
    {"song_events", "What each sound does", "Kick, snare, hats, drops"},
    {"listening", "Bass, mids & highs", "How hard each one pushes"},
    {"reactions", "What follows the music", "Every link from a sound to a control"},
    {"form", "Form", "Warp, twist, ripple and turbulence"},
    {"symmetry", "Symmetry", "Mirror and tile"},
    {"grow", "Copies & depth", "More copies, fractals and layers in depth"},
    {"style_knobs", "Made for this style", "What this style reads its own way"},
    {"particles", "Particles", "Their shape, size and number"},
    {"journey", "Paths", "Where the colour is born and where it is pulled"},
    {"emitters", "Splashes on hits", "What each beat throws in"},
    {"stirrers", "Stirring", "What moves it between the beats"},
    {"fluid_quality", "Quality", "Finer fluid, or a cooler phone"},
    {"drift", "Drift", "Sway, sideways, up and down"},
    {"inner_motion", "Shake & spin", "How the music shakes it, and its spin"},
    {"flying", "Flying particles", "Sparks that fly through the picture"},
    {"trail_detail", "Trail detail", "Length, zoom and ripple"},
    {"lens", "Lens", "Sharpen, colour fringe and bulge"},
    {"film", "Film", "Grain, scanlines and colour tricks"},
    {"stylise", "Stylise", "Glowing edges"},
    {"transition_detail", "Transition detail", "How long a change of style takes"},
    {"framing", "Framing", "Field of view, swing, turn and roll"},
    {"feel", "Feel", "Wobble, tilt and drag to look"},
    {"tunnel", "Tunnel", "Rings, shape and depth"},
    {"spiral_aim", "Spiral & aim", "Twist it, and where it heads"},
    {"travel", "Travel", "How the music and zoom carry you"},
    {"push_swirl", "Push & swirl", "How hard it pushes and curls"},
    {"surface", "Surface", "Where it is born, and how its colour ages"},
    {"fluid_flow", "Fluid: flow", "Swirl, fade and pressure"},
    {"fluid_look", "Fluid: glow", "Its glow, sunrays and embossing"},
    {"fluid_layers", "Fluid: layers", "The ink and the particles over it"},
    {"plate", "Plate", "Its shape, base note and waves"},
    {"plate_look", "Plate: look", "Lines, glow and sheen"},
    {"waves", "Waves", ""},
    {"envelopes", "Envelopes", ""},
    {"layers", "Second style on top", "Blend another style over this one"},
    {"shader_code", "Shader code", "Edit the code this style runs"},
};

const SectionWords* sectionWords(std::string_view id) {
    for (const auto& w : kSectionWords) {
        if (id == w.id) return &w;
    }
    return nullptr;
}

const randomizer::RolledKey* rolled(std::string_view key) {
    for (const auto& roll : randomizer::rolledKeys()) {
        if (key == roll.key) return &roll;
    }
    return nullptr;
}

const HeldControl* heldNamed(std::string_view key) {
    for (const auto& h : held()) {
        if (key == h.key) return &h;
    }
    return nullptr;
}

bool rule(Show show, const std::string& styleId) {
    if (styleId.empty()) return true;
    const Kind kind = catalogue::kindOf(styleId);
    switch (show) {
        case Show::Always: return true;
        case Show::Particles: return catalogue::reaches(Scope::ParticleSprite, styleId);
        case Show::Engine: return kind == Kind::Fluid || kind == Kind::Cymatics;
        // Fluid's force and dye editors only: the owner took the style's own shader box out of
        // Customize (2026-11-11), so a shader style has no Shader code section to show.
        case Show::ShaderCode: return kind == Kind::Fluid;
    }
    return true;
}

// The steady waves' piece: no field of its own, but a roll of everything deals it, so it can be kept (WaveRandomizer).
constexpr std::string_view kWavesKey = "@waves";

// A switch and the controls the picture reads only while it is on.
struct Gate {
    const char* opener;
    const char* field;
    std::vector<const char*> controls;
};

const std::vector<Gate>& gates() {
    static const std::vector<Gate> kGates = {
        {"Endless zoom",
         "endlessZoom",
         {"Dive speed", "Ring spacing", "Tunnel shape", "Dive blend", "Depth fade", "Dive twist", "Dive aim X", "Dive aim Y",
          "Dive lens"}},
        {"Flow field on", "flowEnabled", {"Flow strength", "Flow force", "Flow curl", "Born inside", "Colour age", "Surface"}},
        {"Trails", "trails", {"Trail length", "Trail zoom (echo in/out)", "Trail warp (liquid echo)"}},
    };
    return kGates;
}

const Gate* gateOf(std::string_view key) {
    for (const auto& gate : gates()) {
        for (const char* control : gate.controls) {
            if (key == control) return &gate;
        }
    }
    return nullptr;
}

// The switches a category is named for, in the order its roll tries to open them.
std::vector<const char*> masters(Category category) {
    switch (category) {
        case Category::Dive: return {"Endless zoom"};
        case Category::Liquid: return {"Flow field on"};
        default: return {};
    }
}

// Every category shows on every style with a control for it. Camera too, whole: the rig steps on every style, and the
// composite pans, tilts, zooms, rolls and shakes a flat picture by its pose.
Show categoryRule(Category) { return Show::Always; }

}  // namespace

const std::vector<Section>& sections() { return table(); }

const std::vector<HeldControl>& heldControls() { return held(); }

std::optional<Category> categoryNamed(std::string_view categoryName) {
    for (int i = 0; i < kCategoryCount; ++i) {
        if (categoryName == kCategoryNames[i]) return static_cast<Category>(i);
    }
    return std::nullopt;
}

const char* name(Category category) { return kCategoryNames[static_cast<int>(category)]; }

const char* name(Show show) { return kShowNames[static_cast<int>(show)]; }

const char* title(Category category) { return kCategoryTitles[static_cast<int>(category)]; }

std::string sectionTitle(std::string_view sectionId) {
    if (const SectionWords* words = sectionWords(sectionId)) return words->title;
    // Its words: "trail_detail" reads "Trail detail".
    std::string out(sectionId);
    for (char& c : out) {
        if (c == '_') c = ' ';
    }
    if (!out.empty() && out[0] >= 'a' && out[0] <= 'z') out[0] = static_cast<char>(out[0] - 'a' + 'A');
    return out;
}

const char* sectionWhat(std::string_view sectionId) {
    const SectionWords* words = sectionWords(sectionId);
    return words ? words->what : "";
}

std::optional<Category> categoryOf(std::string_view key) {
    for (const auto& section : table()) {
        for (const char* control : section.controls) {
            if (key == control) return section.category;
        }
    }
    return std::nullopt;
}

const std::vector<const char*>& freeControls() {
    static const std::vector<const char*> kFree = {"@macros", "Palette", "Audio drive", "Speed"};
    return kFree;
}

bool isFree(std::string_view key) {
    const auto& free = freeControls();
    return std::any_of(free.begin(), free.end(), [key](const char* control) { return key == control; });
}

std::set<std::string> expandLocks(const std::set<std::string>& locked) {
    std::set<std::string> out;
    for (const auto& key : locked) {
        if (key.empty() || key[0] != kCategoryLockPrefix) {
            out.insert(key);
            continue;
        }
        if (key == kProLock) {
            for (const auto& section : table()) {
                for (const char* control : section.controls) {
                    if (!isFree(control)) out.insert(control);
                }
            }
            continue;
        }
        const auto category = categoryNamed(std::string_view(key).substr(1));
        if (!category) continue;
        for (const auto& section : table()) {
            if (section.category != *category) continue;
            for (const char* control : section.controls) out.insert(control);
        }
    }
    return out;
}

std::set<std::string> expandKeeps(const std::set<std::string>& locked) {
    std::set<std::string> keeps = locked;
    keeps.erase(kProLock);
    return expandLocks(keeps);
}

bool reaches(std::string_view key, const std::string& styleId) {
    if (styleId.empty()) return true;
    // The composite grades the fluid family with brightness * intensity and nothing there reads Intensity alone: a
    // second Brightness slider. Hidden there; the param still holds, modulates and glides.
    if (key == "Intensity") {
        const Kind kind = catalogue::kindOf(styleId);
        if (kind == Kind::Fluid || kind == Kind::CurlFlow) return false;
    }
    // Both work on a flat picture only: Travel zoom scales one as the camera flies (CameraRig::flatDive), and Born
    // inside picks what forms at the centre of Liquid's zoom, which a style that flies the camera itself never draws.
    // Hidden there; what the user set still holds for the next flat style.
    if ((key == "Travel zoom" || key == "Born inside") && catalogue::fliesCamera(styleId)) return false;
    // Two styles draw their own shape and leave out one control the rest of their family reads.
    if ((key == "Turbulence" && styleId == "loom_rope") || (key == "Morph" && styleId == "shard_spires")) return false;
    if (const auto* h = heldNamed(key); h && h->scope) return catalogue::shows(*h->scope, styleId);
    return catalogue::shows(catalogue::scopeOf(std::string(key)), styleId);
}

bool shows(const Section& section, const std::string& styleId) {
    if (!rule(section.show, styleId) || !rule(categoryRule(section.category), styleId)) return false;
    for (const char* control : section.controls) {
        if (reaches(control, styleId)) return true;
    }
    return false;
}

bool shows(Category category, const std::string& styleId) {
    for (const auto& section : table()) {
        if (section.category == category && shows(section, styleId)) return true;
    }
    return false;
}

bool offered(std::string_view key, const std::string& styleId) {
    if (styleId.empty()) return true;
    if (!reaches(key, styleId)) return false;
    for (const auto& section : table()) {
        for (const char* control : section.controls) {
            if (key == control) return rule(section.show, styleId) && rule(categoryRule(section.category), styleId);
        }
    }
    return false;
}

bool live(std::string_view key, const SceneParams& params, const std::string& styleId) {
    const Gate* gate = gateOf(key);
    // A switch the style does not have gates nothing there.
    if (!gate || !reaches(gate->opener, styleId)) return true;
    return params.get(gate->field) != 0.0f;
}

bool rolls(Category category, const std::string& styleId) {
    for (const auto& roll : randomizer::rolledKeys()) {
        if (categoryOf(roll.key) == category && offered(roll.key, styleId)) return true;
    }
    return false;
}

std::vector<const char*> fieldsOf(std::string_view key) {
    std::vector<const char*> out;
    if (const auto* roll = rolled(key)) {
        for (const char* field : roll->fields) {
            if (field) out.push_back(field);
        }
    } else if (const auto* h = heldNamed(key)) {
        out = h->fields;
    }
    return out;
}

std::bitset<SceneParams::kFieldCount> slotsOf(const std::set<std::string>& keys) {
    std::bitset<SceneParams::kFieldCount> out;
    for (const auto& key : keys) {
        for (const char* field : fieldsOf(key)) {
            if (const int slot = SceneParams::slotOf(field); slot >= 0) out.set(static_cast<size_t>(slot));
        }
    }
    return out;
}

SceneParams randomize(const SceneParams& current, uint64_t seed, Category category, const std::string& styleId,
                      const std::set<std::string>& locked) {
    // The roll table's own groups do not line up with the categories, so roll every group and hold
    // what this category does not own, the same way a lock holds a control.
    std::set<std::string> held = locked;
    for (const auto& roll : randomizer::rolledKeys()) {
        if (categoryOf(roll.key) != category || !offered(roll.key, styleId)) held.insert(roll.key);
    }
    const auto switches = masters(category);
    held.insert(switches.begin(), switches.end());
    SceneParams out = randomizer::randomize(current, seed, std::nullopt, styleId, held);

    const Gate* closed = nullptr;
    for (const auto& roll : randomizer::rolledKeys()) {
        if (held.count(roll.key)) continue;
        bool moved = false;
        for (const char* field : roll.fields) moved = moved || (field && out.get(field) != current.get(field));
        if (!moved) continue;
        if (live(roll.key, out, styleId)) return out;
        const Gate* gate = gateOf(roll.key);
        const bool better = !closed || std::find(switches.begin(), switches.end(), std::string_view(gate->opener)) <
                                           std::find(switches.begin(), switches.end(), std::string_view(closed->opener));
        if (better) closed = gate;
    }
    // Everything the roll moved sits behind a switch that is off: open the category's own.
    if (closed && !locked.count(closed->opener) &&
        std::find(switches.begin(), switches.end(), std::string_view(closed->opener)) != switches.end()) {
        out.set(closed->field, 1.0f);
    }
    return out;
}

SceneParams randomizeAll(const SceneParams& current, uint64_t seed, const std::string& styleId,
                         const std::set<std::string>& locked) {
    std::set<std::string> held = locked;
    for (const auto& roll : randomizer::rolledKeys()) {
        if (!offered(roll.key, styleId)) held.insert(roll.key);
    }
    return randomizer::randomize(current, seed, std::nullopt, styleId, held);
}

SceneParams borrow(const SceneParams& current, const SceneParams& from, Category category) {
    SceneParams out = current;
    for (const auto& section : table()) {
        if (section.category != category) continue;
        for (const char* control : section.controls) {
            for (const char* field : fieldsOf(control)) out.set(field, from.get(field));
        }
    }
    return out;
}

SceneParams keepBasics(const SceneParams& current, const SceneParams& look) {
    SceneParams out = current;
    for (const char* control : freeControls()) {
        for (const char* field : fieldsOf(control)) out.set(field, look.get(field));
    }
    return out;
}

SceneParams reset(const SceneParams& current, Category category) { return borrow(current, SceneParams{}, category); }

int changedCount(const SceneParams& current) {
    float now[SceneParams::kFieldCount];
    float defaults[SceneParams::kFieldCount];
    float was[SceneParams::kFieldCount];
    current.toWire(now);
    SceneParams{}.toWire(defaults);
    // Reset keeps the input preferences (drag to look, tilt), so they are not a change from what Reset gives.
    SceneParams::keepInputs(now, defaults, was);
    int changed = 0;
    for (int i = 0; i < SceneParams::kFieldCount; ++i) {
        if (now[i] != was[i]) ++changed;
    }
    return changed;
}

const std::string& text() {
    static const std::string kText = [] {
        std::string out = "customize|" + std::to_string(kTextVersion) + "\n";
        for (int i = 0; i < kCategoryCount; ++i) {
            const auto category = static_cast<Category>(i);
            out += std::string("category|") + name(category) + "|" + name(categoryRule(category)) + "|" + title(category) + "\n";
        }
        for (const auto& section : table()) {
            out += std::string("section|") + name(section.category) + "|" + section.id + "|" + (section.basics ? "BASICS" : "FOLD") +
                   "|" + name(section.show) + "|";
            for (size_t i = 0; i < section.controls.size(); ++i) {
                if (i > 0) out += ',';
                out += section.controls[i];
            }
            out += "|" + sectionTitle(section.id) + "|" + sectionWhat(section.id) + "\n";
        }
        out += "free|";
        for (size_t i = 0; i < freeControls().size(); ++i) {
            if (i > 0) out += ',';
            out += freeControls()[i];
        }
        out += "\n";
        return out;
    }();
    return kText;
}

std::string shownOn(const std::string& styleId) {
    std::string out;
    for (int i = 0; i < kCategoryCount; ++i) {
        const auto category = static_cast<Category>(i);
        if (!shows(category, styleId)) continue;
        out += std::string(name(category)) + "\n";
        if (rolls(category, styleId)) out += std::string(name(category)) + ":roll\n";
        for (const auto& section : table()) {
            if (section.category == category && shows(section, styleId)) {
                out += std::string(name(category)) + "/" + section.id + "\n";
            }
        }
    }
    return out;
}

namespace {
std::mutex gKeptLock;
std::shared_ptr<const std::set<std::string>> gKept;  // guarded by gKeptLock; null keeps nothing
}  // namespace

void setKept(std::string_view lines) {
    std::set<std::string> keys;
    size_t start = 0;
    while (start <= lines.size()) {
        const size_t end = std::min(lines.find('\n', start), lines.size());
        if (end > start) keys.emplace(lines.substr(start, end - start));
        start = end + 1;
    }
    auto next = std::make_shared<const std::set<std::string>>(expandLocks(keys));
    std::lock_guard<std::mutex> guard(gKeptLock);
    gKept = std::move(next);
}

namespace {
std::set<std::string> keepKeys(std::string_view document) {
    std::set<std::string> keys;
    size_t start = 0;
    while (start <= document.size()) {
        const size_t end = std::min(document.find('\n', start), document.size());
        const std::string_view line = document.substr(start, end - start);
        if (keepable(line)) keys.emplace(line);
        start = end + 1;
    }
    return keys;
}

std::string keepText(const std::set<std::string>& keys) {
    std::string out;
    for (const auto& key : keys) out += key + "\n";
    return out;
}
}  // namespace

bool keepable(std::string_view key) {
    if (key.empty()) return false;
    if (key[0] == kCategoryLockPrefix) return categoryNamed(key.substr(1)).has_value();
    if (key == kWavesKey) return true;
    return categoryOf(key).has_value() && !fieldsOf(key).empty();
}

const std::string& keepableKeysText() {
    static const std::string kText = [] {
        std::string out;
        for (const auto& section : table()) {
            for (const char* control : section.controls) {
                if (keepable(control)) out += std::string(control) + "\n";
            }
        }
        return out;
    }();
    return kText;
}

std::string keepNormalize(std::string_view document) { return keepText(keepKeys(document)); }

bool keepHas(std::string_view document, std::string_view key) { return keepKeys(document).count(std::string(key)) > 0; }

std::string keepToggle(std::string_view document, std::string_view key) {
    auto keys = keepKeys(document);
    if (keepable(key) && keys.erase(std::string(key)) == 0) keys.emplace(key);
    return keepText(keys);
}

std::shared_ptr<const std::set<std::string>> kept() {
    {
        std::lock_guard<std::mutex> guard(gKeptLock);
        if (gKept) return gKept;
    }
    static const std::shared_ptr<const std::set<std::string>> kNone = std::make_shared<const std::set<std::string>>();
    return kNone;
}

}  // namespace geode::viz::customize
