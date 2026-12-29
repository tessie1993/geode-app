#pragma once
#include <array>
#include <optional>
#include <span>
#include <string>
#include <vector>

// The scene and style catalogue: every style id the engine can draw, which renderer (kind)
// builds it, the style families, which Customize parameters reach which styles (scopes), and the
// few ranges the shell's controls quote. Pure: no GL, no JNI, so the host tests build it.
//
// The shell asks it one question at a time through core/api/geode_catalogue_api.cpp and keeps the
// answers; text() is the same catalogue as one table for the tools and the fixture. Display labels
// are not here: they are Android string resources keyed by id, so Android can translate them.
// Neither is the Pro rule: the catalogue says which style opens a family, pro/FreeTier decides what
// a free user gets.
namespace geode::viz::catalogue {

// Bumped whenever a row type or field changes meaning, so a reader of the table can refuse one it
// does not know.
// 2: the style row carries its look group. 3: picker rows.
constexpr int kTextVersion = 3;

// Which scene class an id builds. One per renderer, not per style.
enum class Kind { Shader, Silk, Life, Mycelium, Acid, Fluid, CurlFlow, Cymatics, Burst, Solids };
constexpr int kKindCount = 10;

// Which styles a Customize parameter can move (R4: no dead controls; a control that cannot move
// the style on screen is hidden). The shell names a scope by name(Scope).
enum class Scope {
    Universal,      // applied to the finished frame by the composite pass, so every style
    SceneClock,     // the scene clock: every style
    AudioDrive,     // the audio drive: every style
    BassBand,
    MidBand,
    TrebleBand,
    BandGains,      // reads at least one band envelope
    ShaderLook,     // morph, dual palette, colour map, duotone: the fragment programs
    MarchDetail,    // the raymarch step budget; per STYLE, only the marched ones
    EndlessZoom,    // a stage over the finished picture (DivePass): every kind
    Turbulence,     // an in-scene force
    DyeDensity,
    TrailToggle,
    TrailLength,
    TrailEcho,      // TrailPass zoom/warp
    ParticleSprite,
    FluidSim,
    Emitters,       // Fluid splats
    Journey,        // spawn/catch choreography: Fluid, Curl Flow
    Cymatics,
    FlowFieldSim,   // Fluid drives its field from its own solver instead
    Spin,           // per STYLE, like MarchDetail: only the styles spinRate turns
    FamilyForm,     // per STYLE: Spawn, Fractal and the two layers, drawn by the family libraries that honour them
    Formula,        // per STYLE: the styles that keep alternative distance formulas and read uFormula
    Shapes,         // per STYLE: the raymarched styles that melt the shape graph into their form (uShapeMix)
    Shadow,         // per STYLE: the raymarched styles whose key-lit surface casts soft shadows (uShadow, lib_shade)
    Escape,         // per STYLE: the styles whose fractal folds colour by escape (uEscapeColor, lib_shade)
    // per STYLE, one per style knob (uKnob[0..5], lib_scene_uniforms): the styles whose shaders read that knob
    KnobPulse,
    KnobTexture,
    KnobFlow,
    KnobTone,
    KnobBuild,
    KnobSpace,
};
constexpr int kScopeCount = 33;

// The Styles page's group a style is shown in: what it looks like, not which renderer draws it
// (the owner's groups, 2026-11-02). Per-style metadata is engine data, so the tags live here beside the
// kind and family they mostly follow, and a style the engine moves between families moves group too.
enum class Look { Flowing, Living, Psychedelic, Fractals, Space, FlyThrough, Glass, Patterns, Classic };
constexpr int kLookCount = 9;

struct Range {
    float min;
    float max;
};

// Fragment styles on one shared GLSL library (GLOSSARY "Style family"). A family carries its own
// count (twelve in the first ten, ten since); ids[0] opens it: the first and most basic style.
struct Family {
    const char* name;
    const char* prefix;
    const char* library;  // on core/viz/glsl/ShaderSource.cpp's include allow-list
    Look look;            // every style of the family is shown in this group
    std::span<const char* const> ids;
    const char* opener() const { return ids[0]; }
};

// Morph World: the one style whose ShaderScene runs a World Genome driver (core/viz/world).
constexpr const char* kMorphWorld = "morph_world";
// Pool: a swimming pool seen from above; its ShaderScene runs the surface driver (core/viz/pool).
constexpr const char* kPool = "pool";

// The user's Detail control; ShaderScene turns it into the march step budget.
constexpr Range kMarchDetail{0.25f, 1.5f};
// A pinch scales Zoom and a twist turns Rotation, held to these.
constexpr Range kTouchZoom{0.3f, 3.0f};
constexpr Range kTouchRotation{-3.0f, 3.0f};
constexpr float kTouchRotationPerDegree = 0.012f;

// Every id, in the order the picker lists them: silk, life, mycelium, acid, shaders (loose, then
// the families in family order), fluid, curl flow, marble burst, crystal tumble, cymatics.
const std::vector<std::string>& allIds();
bool knows(const std::string& id);
// A retired id and the style that replaced it, so a look, playlist entry, take or template saved on
// it opens on the new one. Every other id, known or not, is itself.
struct Retired {
    const char* id;
    const char* now;
};
constexpr std::array<Retired, 1> kRetired = {{{"water", kPool}}};
const std::string& resolveId(const std::string& id);
// Unknown ids are Silk: the default style is a Silk one and the registry falls back to it, so the
// Customize panel describes what will actually be on screen.
Kind kindOf(const std::string& id);
bool isShaderStyle(const std::string& id);
// Spends the Detail budget (MarchDetail reaches it).
bool isMarched(const std::string& id);
// It draws the camera rig's 3D pose itself (Scene::drawsCamera), so the Camera framing and feel controls move its
// view and not a flat picture of it: a shader that reads uCamBasis, or Marble Burst and Crystal Tumble, whose scenes
// project their meshes from the rig's pose. style_reads_test pins both facts to the shaders and the scene.
bool fliesCamera(const std::string& id);
// Solid 3D objects the composite finishes (Scene::finishesItself false): no reaction may bend its picture.
bool holdsShape(const std::string& id);
// How the style turns by default: a signed multiplier on the style's turn, 0 for a
// style that holds still (bars, grids, landscapes and trees read as broken when they roll). The
// user's Spin control (Scope::Spin) scales it, and shows only where it is not 0.
float spinRate(const std::string& id);
// Its family library (or, for a loose style, lib_shell) draws Spawn, Fractal, Front layer and Back layer
// (Scope::FamilyForm); style_reads_test holds every such style to reading their uniforms.
bool drawsFamilyForm(const std::string& id);
// It keeps alternative distance formulas and steps through them by Formula (Scope::Formula, uFormula).
bool hasFormulas(const std::string& id);
// It melts the shape graph (viz/styles/shared/ShapeGraph, lib_shapes) into its own form by Shapes (Scope::Shapes, uShapeMix).
bool drawsShapes(const std::string& id);
// Its key-lit surface casts soft shadows by Soft shadows (Scope::Shadow, uShadow, lib_shade).
bool castsShadows(const std::string& id);
// Its fractal folds colour by escape by Escape colour (Scope::Escape, uEscapeColor, lib_shade).
bool colorsByEscape(const std::string& id);
// The style knobs, uKnob[0..5]: k0 Pulse, k1 Texture, k2 Flow, k3 Tone, k4 Build, k5 Space (Scope::KnobPulse ..
// KnobSpace, in that order). Its shader reads knob k: every shader style and 3D present reads all six but the ones
// StyleKnobReads.inc gives a mask of their own. False for a k outside 0..5.
constexpr int kStyleKnobs = 6;
bool readsKnob(const std::string& id, int k);
// What knob k does in a style whose world names it (StyleKnobNames.inc); null where the general name stands.
struct KnobName {
    const char* label;
    const char* description;
};
const KnobName* knobName(const std::string& id, int k);
std::span<const Family> families();
// The group a style is shown in: a family style by its family, a dedicated renderer's style by its
// kind, a loose shader style by its own tag. Unknown ids are Silk's, so Flowing.
Look lookOf(const std::string& id);

// The Styles page's families, one flat level in this order (owner, 2026-11-11: one dropdown, no
// family inside a family). A shader family is one; every loose shader style is in "shaders"; any
// other renderer's styles are one per kind, Fluid, Curl Flow, Marble Burst and Crystal Tumble together as "fluid". Every
// style is in exactly one, and their ids in this order are allIds(), the order the stage swipes.
struct PickerFamily {
    std::string name;
    std::vector<std::string> ids;
};
const std::vector<PickerFamily>& pickerFamilies();
// The family names, then one family's ids, each followed by a newline: how a list crosses the C ABI.
// An unknown family has no ids.
const std::string& pickerNamesText();
std::string pickerIdsText(const std::string& name);

// The questions the shell asks about a set of styles rather than one.
enum class Trait {
    Any,             // every style
    Shader,          // a fragment style: loose or in a family
    FamilyFollower,  // in a shader family and not its opener
    AutoDraw,        // what Auto's random step draws from: the generative renderers and the shader styles
    Fluid,           // the Fluid solver's looks (Curl Flow, Marble Burst and Crystal Tumble are renderers of their own)
    Cymatics,
};
constexpr int kTraitCount = 6;
bool has(Trait trait, const std::string& id);
// The styles with a trait in allIds() order, each followed by a newline. Built once.
const std::string& idsText(Trait trait);

// The style a saved look of this one is filed under: Fluid's and Cymatics' looks share one shelf
// each, named by the kind's first style; every other id is its own.
std::string presetStyle(const std::string& id);

// The value a style holds a Customize control at, so the panel shows it instead of a dead control:
// a cymatics style drawn on one plate geometry holds Geometry.
std::optional<float> overrideOf(const std::string& styleId, const std::string& paramKey);

// A size the shell's controls quote, by its name in text()'s value rows; nothing for any other name.
std::optional<float> valueOf(const std::string& name);

// The scope of a Customize control, named by its Customize key: the scope column of its fields'
// meta rows in viz/params/ParamTable.inc. A key no live row names (a panel piece, a typo) is Universal.
Scope scopeOf(const std::string& paramKey);
bool reaches(Scope scope, const std::string& styleId);
// Whether a control of this scope is SHOWN for the style: reaches(), except that the band scopes also hide where
// the style reads no such band (StyleBandReads.inc), so a gain on screen moves something. Display only: a macro
// link, a reaction route or a roll to such a param is still applied, so those ask reaches().
bool shows(Scope scope, const std::string& styleId);

const char* name(Kind kind);
const char* name(Scope scope);
const char* name(Look look);
// The scope with that name(Scope); none for any other text.
std::optional<Scope> scopeNamed(const std::string& name);

// The whole catalogue as the shell reads it. Built once; the reference lives for the process.
// Rows, '|'-separated, one per line, in this order:
//   catalogue|<kTextVersion>
//   kind|<KIND>|<SCOPE>,<SCOPE>,...       every scope that reaches the kind (MarchDetail and Spin never: per style)
//   retired|<id>|<id>                         resolveId(): a retired id, then the style that replaced it
//   style|<id>|<KIND>|<LOOK>[|MARCH_DETAIL][|SPIN]   allIds() order; the extra fields are its per-style scopes
//   family|<name>|<prefix>|<library>|<id>,<id>,...   opener first
//   picker|<name>|<id>,<id>,...           pickerFamilies() order
//   override|<id>|<Customize key>|<value>   the style holds that control at that value
//   key|<Customize key>|<SCOPE>         every non-Universal control, in the wire order of its first field
//   range|<Customize key>|<min>|<max>
//   value|<name>|<number>
const std::string& text();

}  // namespace geode::viz::catalogue
