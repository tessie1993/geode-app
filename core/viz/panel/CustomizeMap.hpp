#pragma once
#include <bitset>
#include <cstdint>
#include <memory>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/params/Params.hpp"

// The Customize panel's map: eleven categories grouped by what their controls do, each split into a
// Basics section, drawn open, and sections that fold below it, and which control lives where. Which controls
// are free is a list of its own (freeControls): a Basics can hold Pro controls. Pure: no GL, no JNI.
//
// WHY native: the map decides what a category's Randomize rolls and what its Reset puts
// back, which is parameter maths, so it sits beside the roll table (ParamRandomizer) it is checked
// against, and the shell only draws what it says. Every control the panel shows lands in exactly
// one section (core/tests/customize_test proves it against randomizer::rolledKeys()).
//
// A control is named by its Customize key, the key the user locks by. Panel pieces that are not
// one SceneParams value (the macro bank's knobs, the moment rows, the route editor, shader code) are named
// "@<id>"; the shell draws each one with the composable it already has.
//
// The engine's roll groups (randomizer::Tab) keep their names: saved locks and tests use them. A
// category rolls its own controls whatever group the roll table files them under.
namespace geode::viz::customize {

// Bumped whenever a row type or field changes meaning; Kotlin refuses a table it cannot read.
constexpr int kTextVersion = 4;

// In panel order: what a listener reaches for first, then what goes deeper. Names match Kotlin's CustomizeCategory
// and are saved (keep sets, opened groups); the words on the tabs are title()'s.
enum class Category { QuickKnobs, Look, Music, Shape, Motion, Effects, Camera, Dive, Liquid, Engine, Expert };
constexpr int kCategoryCount = 11;

// Which styles a category or section is offered on, beyond each control's own scope. A section is
// also hidden when no control in it reaches the style (a dive on a style that cannot dive).
enum class Show {
    Always,
    Particles,   // styles with a particle layer (Scope::ParticleSprite)
    Engine,      // a style with an engine of its own to tune: Fluid, Cymatics
    ShaderCode,  // a style with shader code the user can edit in Customize: Fluid's force and dye
};

struct Section {
    Category category;
    // Unique within its category; the panel saves which sections are open by it.
    const char* id;
    // The free section at the top, drawn open with no header; the others fold under it. At most one per category.
    bool basics;
    Show show;
    std::vector<const char*> controls;
};

// A panel control no roll moves, with the SceneParams fields its Reset puts back (none for a "@"
// piece that is not a parameter) and, where its key has no catalogue scope of its own, the scope
// that says which styles it reaches.
struct HeldControl {
    const char* key;
    std::vector<const char*> fields;
    std::optional<catalogue::Scope> scope;
};

// Every section, category by category in panel order, Basics first in each.
const std::vector<Section>& sections();

// The panel controls outside the roll table.
const std::vector<HeldControl>& heldControls();

std::optional<Category> categoryNamed(std::string_view name);
const char* name(Category category);
const char* name(Show show);

// The words the panel shows: a category's tab title, and by a section's id its group's title and the line under
// it that says what is inside ("" for a group that never folds, and for an id the map has not). The shell keeps no
// words of its own for any of them.
const char* title(Category category);
std::string sectionTitle(std::string_view sectionId);
const char* sectionWhat(std::string_view sectionId);

// A kept category, each of which can be locked against the next
// random load: "#MOTION" in a lock set holds every control Motion owns. Returns the set with each
// such marker replaced by its category's controls; a marker naming no category is dropped.
inline constexpr char kCategoryLockPrefix = '#';
// "#PRO" holds every control that is not free: what a roll leaves alone without Pro (pro/FreeTier).
inline constexpr const char* kProLock = "#PRO";

// The controls a user without Pro may change, in panel order: the quick knobs and the most basic one of colour,
// music and motion (the owner's rule). Every other control is Pro, shown and tried but not kept.
const std::vector<const char*>& freeControls();
bool isFree(std::string_view key);

std::set<std::string> expandLocks(const std::set<std::string>& locked);

// What Keep holds in a lock set: expandLocks without "#PRO". "#PRO" only narrows a roll to the free
// controls; it is not the user keeping those controls, so a step that puts kept controls back (Randomize
// everything over a new preset) leaves the controls it names as the new look made them.
std::set<std::string> expandKeeps(const std::set<std::string>& locked);

// Customize's keep set, process-wide (geode_director_keep_set): one control key or "#CATEGORY" a line, expanded
// by expandLocks. The whole of the auto-director and the knob editor's Add random keep off it. Never null.
void setKept(std::string_view lines);
std::shared_ptr<const std::set<std::string>> kept();

// The wire slots the controls in keys write (an expanded set: control keys, no markers): what a stage that keeps off
// the kept controls holds (DirectorReach).
std::bitset<SceneParams::kFieldCount> slotsOf(const std::set<std::string>& keys);

// Customize's saved keep document (the shell stores it, one key a line): what the user keeps, before
// expandLocks. A key it may hold is a control of the map that writes a param, rolled or not (the auto-director turns
// some no roll deals: Detail, Fractal, Formula, Camera smoothing, Build), the steady waves ("@waves", which a roll of
// everything deals), or "#CATEGORY" for a category this map names; "#PRO" is a roll's, never the user's, so it is not one.
bool keepable(std::string_view key);
// Every keepable control, one key a line, each once, in panel order: the panel asks once for all its rows. Static.
const std::string& keepableKeysText();
// The document with every key it may not hold dropped (unknown, retired, blank) and each kept key
// once, sorted: one key a line, each line ending in a newline; "" keeps nothing.
std::string keepNormalize(std::string_view document);
// Whether the normalised document keeps key, as written (a category marker does not hold its controls here).
bool keepHas(std::string_view document, std::string_view key);
// The normalised document with key taken out when it keeps it, put in when it does not; a key it may
// not hold leaves it as it was.
std::string keepToggle(std::string_view document, std::string_view key);

// The category a control lives in, or nullopt for a key the panel does not show.
std::optional<Category> categoryOf(std::string_view key);

// Whether a control reaches styleId: its own catalogue scope, or the one heldControls() gives it.
bool reaches(std::string_view key, const std::string& styleId);
bool shows(const Section& section, const std::string& styleId);
bool shows(Category category, const std::string& styleId);

// Whether the panel offers a control on styleId: it reaches the style and its section shows there.
bool offered(std::string_view key, const std::string& styleId);

// Whether the picture reads a control in this look: false behind a switch that is off (a tunnel
// control with the endless zoom off, Liquid's with Liquid off).
bool live(std::string_view key, const SceneParams& params, const std::string& styleId);

// Whether a category's roll has anything to move on styleId. The shell greys the dice otherwise.
bool rolls(Category category, const std::string& styleId);

// The SceneParams fields a control writes: its roll's fields, or heldControls()'s.
std::vector<const char*> fieldsOf(std::string_view key);

// A new look for one category: every rolled control in it that the panel offers on styleId (any
// style when empty) and is not in locked. Controls in other categories hold. A category that sits
// behind a switch of its own (Dive, Liquid) never rolls that switch off, and turns it on when
// nothing the roll moved would show otherwise. Returns current when nothing can change.
SceneParams randomize(const SceneParams& current, uint64_t seed, Category category, const std::string& styleId,
                      const std::set<std::string>& locked);

// A new look across every category: each rolled control the panel offers on styleId, minus locked.
SceneParams randomizeAll(const SceneParams& current, uint64_t seed, const std::string& styleId,
                         const std::set<std::string>& locked);

// current with every field the category's controls write taken from another look: a mash-up,
// one bin loaded from another preset.
SceneParams borrow(const SceneParams& current, const SceneParams& from, Category category);

// current with every field a free control writes taken from look: the part of a look a user without Pro may
// apply. The rest stays as it is on screen.
SceneParams keepBasics(const SceneParams& current, const SceneParams& look);

// current with every field the category's controls write put back to its default.
SceneParams reset(const SceneParams& current, Category category);

// How many fields differ from SceneParams{} (the badge on the Customize header). A retired slot always
// reads its default, so it never counts.
int changedCount(const SceneParams& current);

// The map as the shell reads it. Rows, '|'-separated, one per line, in this order:
//   customize|<kTextVersion>
//   category|<CATEGORY>|<SHOW>|<title>                        panel order
//   section|<CATEGORY>|<id>|BASICS or FOLD|<SHOW>|<key>,<key>,...|<title>|<what is inside>   sections() order
//   free|<key>,<key>,...                                      freeControls()
// Built once; the reference lives for the process.
const std::string& text();

// What the panel offers on styleId: one line per shown category ("<CATEGORY>"), one more when its
// roll has something to move there ("<CATEGORY>:roll"), and one per shown section
// ("<CATEGORY>/<id>"), in panel order.
std::string shownOn(const std::string& styleId);

}  // namespace geode::viz::customize
