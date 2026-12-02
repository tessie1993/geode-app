#pragma once
#include <string_view>
#include <vector>

#include "viz/director/Director.hpp"
#include "viz/director/StyleBag.hpp"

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

}  // namespace geode::viz::director
