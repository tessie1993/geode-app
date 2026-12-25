#pragma once
#include <array>
#include <cstdint>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "viz/params/Params.hpp"

// The one roll table: what each control rolls to, which tab owns it, which fields it writes and which styles it
// reaches. The director's shuffles (viz/director/DirectorReach) and Liquid's re-rolled style (Renderer) draw from it.
// Pure: no GL, no JNI, so the host tests build it.
//
// A control is named by its key (ParamTable.inc's label).
// A roll touches only what the style on screen can show (catalogue::reaches), so it never
// spends itself on a parameter nobody can see.
namespace geode::viz::randomizer {

// The groups a roll can be held to.
enum class Tab { Shape, Color, Motion, Fx, Reactivity, Fluid, Cymatics };

// The roll key of the style's reaction DNA seed.
constexpr const char* kReactionDna = "Reaction DNA";

// The most fields one control writes. It was 3 while the widest were Palette and Palette 2 (an index
// and its two hue overrides); Palette now also owns a look's own eight colour stops (paletteStop0..7).
inline constexpr size_t kMaxRollFields = 11;

struct RolledKey {
    Tab tab;
    const char* key;
    // The SceneParams fields the roll writes, in wire order; nullptr past the
    // last. They are the live rows whose meta row is labelled `key` (viz/params/ParamTable.inc), at most
    // kMaxRollFields of them (params_schema_test holds every label to it).
    std::array<const char*, kMaxRollFields> fields;
};

// Every rolled control in roll order, tab by tab.
const std::vector<RolledKey>& rolledKeys();

// The fields no roll writes, each with why. Every SceneParams field is either rolled by exactly
// one control or listed here.
const std::vector<std::pair<const char*, const char*>>& neverRolled();

// Whether control `key` changes anything on `styleId`. An empty id (no style yet) reaches everything.
bool reaches(std::string_view key, const std::string& styleId);

// A new look from `seed`: every rolled control not in `held`, owned by `tab` (every tab when
// empty), that reaches `styleId` (any style when empty). Tries up to eight seeds derived from
// `seed` until something changes; returns `current` unchanged when nothing can.
SceneParams randomize(const SceneParams& current, uint64_t seed, std::optional<Tab> tab, const std::string& styleId,
                      const std::set<std::string>& held);

}  // namespace geode::viz::randomizer
