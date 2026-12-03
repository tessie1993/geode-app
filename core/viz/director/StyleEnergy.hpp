#pragma once
#include <string>
#include <string_view>

// Each style's energy, 0 (calm) .. 1 (intense), so Auto can match the music's (owner: "match energy"). The catalogue
// has no energy field, so it is derived from what the catalogue does hold, in this order:
//
//   look group   the style's group (Catalogue::lookOf): Space and Flowing rest low, Psychedelic and FlyThrough run high
//   motion       its turn (spinRate) and, for the dedicated renderers, their own tables' motion (StyleCatalog: Acid's
//                overdrive and hue rate, Fluid's curl and splat force, Silk's flow and strokes, Myco's step and
//                jitter, Cymatics' flow and swirl)
//   words        what the id says it is ("storm", "nova", "neon" up; "veil", "drift", "ink" down): a short hand
//                vocabulary, for what the tables do not carry
//   by hand      a few styles the rules above misread, set outright
//
// The result for every style is pinned in core/tests/style_energy.txt (style_energy_test). Pure, built once.
namespace geode::viz::style_energy {

enum class Tier { Calm, Medium, Intense };
inline constexpr float kCalmBelow = 0.4f;
inline constexpr float kIntenseFrom = 0.6f;

// The style's energy, 0..1; an id the catalogue does not know is 0.5.
float of(std::string_view id);
Tier tierOf(float energy);
const char* name(Tier tier);

// The weight a style of energy `energy` gets in a draw whose music asks for `target` (0..1), at `strength` (0 none ..
// 1 full): near the target 1, far from it down to a floor that keeps every style drawable (a weighting, never a
// filter). 1 for every style with no target (target < 0) or no strength: the draw is as it was.
float weight(float energy, float target, float strength);

// What the music asks of a draw: the energy it wants (-1: none, no tempo or no Form heard) and how strongly.
struct Lean {
    float target = -1.0f;
    float strength = 0.0f;
    bool on() const { return target >= 0.0f && strength > 0.0f; }
    float weightOf(std::string_view id) const { return on() ? weight(of(id), target, strength) : 1.0f; }
};

// The table: "id|tier|energy" a line, in the catalogue's order (what style_energy_test compares).
std::string text();

}  // namespace geode::viz::style_energy
