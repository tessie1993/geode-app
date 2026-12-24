#pragma once
#include <string_view>
#include <vector>

#include <string>

#include "viz/director/Director.hpp"
#include "viz/director/StyleBag.hpp"
#include "viz/director/StyleEnergy.hpp"

// Which style Auto steps to at a director moment (owner: "make it morph and progress"): never a random jump.
// A returning section brings back a style of its own family, stepped on by its returns; a new section or a
// long stretch steps to the next style along the catalogue's order (family by family, as the stage swipes);
// a drop that opens a new section leaps to the next family. With Styles progress off, a return brings back
// its own style and anything else leaves the style on screen. A style the pool lists more than once (a
// saved look of it, once per look) is landed on at one of its entries drawn from the intent's draw (the play's seed
// and the moment), never the one on screen while another is there; a pool of one style's looks alone steps to another.
//
// The renderer whose moments the shell takes publishes its director's intent as it hands the moments out
// (Renderer::takeDirectorStyleMoments), and Auto's pick (geode_auto_pick_among) reads it once. Pure but for
// that one process-wide slot; host-tested in core/tests/director_style_test.cpp.
namespace geode::viz::director {

// The pick did not apply: no intent waits (Auto draws at random, as for a timer tick).
constexpr int kNoIntent = -2;
// Keep the style on screen.
constexpr int kKeep = -1;

// The intent of the moments just taken; replaces any not yet read.
void publishStyleIntent(const StyleIntent& intent);

// An index into `ids` (the shell's pool, one style id a line, in its order; `onScreen` the entry on screen, or
// -1), kKeep, or kNoIntent when no intent waits. Reads the waiting intent once. With Auto's `bag`, a step along the
// catalogue or a leap passes the styles played this round (style_bag::Bag), and the style it lands on joins it.
// `drop`, when given: whether the intent read was a drop's moment.
int pickStyle(std::string_view ids, int onScreen, style_bag::Bag* bag = nullptr, bool* drop = nullptr);

// The same rule for a given intent, without the slot: what pickStyle applies.
int pickFor(const StyleIntent& intent, std::string_view ids, int onScreen, style_bag::Bag* bag = nullptr);

// The shell's pool, one id a line, every line kept so an index is the shell's own.
std::vector<std::string_view> poolOf(std::string_view ids);

// Match energy (owner: "match energy"). An intent with an energy (StyleIntent::energy, the music's) leans its step. A
// family's styles sit close in energy, so a step looks past its own: a step along the catalogue chooses among the next
// kCandidates styles it may land on and, of each of the next kFamilies families, the style nearest the music's energy;
// a leap among those families' alone. Each is weighted by how near its energy is (viz/director/StyleEnergy) and by
// its place in that order (kAlong a place), from the intent's draw: never a random jump. A weighting, never a filter:
// the bag's no-repeat round holds, and with no energy (no tempo or no Form heard) the step is the next one, as before.
constexpr int kCandidates = 4;
constexpr int kFamilies = 4;
constexpr float kAlong = 0.85f;

// What Auto's timer and playlist draws lean toward: the live director's music (Director::energyLean), published by the
// renderer whose director drives, each frame. Any thread.
void publishLean(const style_energy::Lean& lean);
style_energy::Lean publishedLean();
// A draw of Auto's timer or playlist from Auto's `bag` (no intent): leaning toward `lean` when it is on, else the
// bag's plain draw, the same as before energy was matched.
int drawLeaning(style_bag::Bag& bag, std::string_view ids, int onScreen, const style_energy::Lean& lean);

// Auto's pick (geode_auto_pick_among): an index into `ids` (the shell's pool, one style id a line; `onScreen` its entry
// on screen, or -1). From Auto's shared bag (style_bag::detail::shared), reseeded by the play's `seed` once there is one.
// A director moment's pick (`directorMoment`) reads the waiting intent (pickStyle) and keeps its pool for the drop's
// style foreseen during a build (foresee); with no intent, or for a timer's or a playlist's draw, the bag draws, leaning
// toward the published music (publishedLean).
int autoPick(std::string_view ids, int onScreen, bool directorMoment, uint64_t seed);

// The drop's style, foreseen during a build (viz/director/DropWarm): what pickFor would answer `intent` (the drop's
// moment as the director foresees it, Director::foreseenDrop) from the pool Auto's last director moment drew from
// (style_bag::detail::Shared::momentPool), on a copy of Auto's bag, so nothing is drawn. "" for none: no intent, no
// pool yet, the style on screen kept, or a style off in this process (quarantined, auto_plan::refused).
// `busy` answers while Auto is drawing on another thread: a frame never waits for the bag, and asks again later.
std::string foresee(const StyleIntent& intent, const std::string& busy = {});

}  // namespace geode::viz::director
