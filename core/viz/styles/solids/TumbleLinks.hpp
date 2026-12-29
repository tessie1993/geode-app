#pragma once
#include <array>
#include <cstddef>
#include <string>
#include <vector>

#include "viz/nodes/StyleLinks.hpp"
#include "viz/styles/solids/SolidWorld.hpp"

namespace geode::viz::solids {

// What of Crystal Tumble its links can move, in the order tumbleProperties() names them. What moves each one stands in
// app/src/main/assets/sound_nodes/styles/crystal_tumble.json.
enum class Moved : size_t {
    Columns, Rise, Lean, Float, Crowd, Dive, Bend, Broad, Fine, Spikes, Rough, Glow, Split, Hue, Trail, Count
};
constexpr size_t kMoved = static_cast<size_t>(Moved::Count);

inline std::vector<nodes::Property> tumbleProperties() {
    return {
        {.name = "columns", .width = kColumns},          // how high each stands, the middle one first, then outward
        {.name = "rise", .lo = -1.0f},                   // the crystals weigh nothing at 1 and twice as much at -1
        {.name = "lean", .lo = -1.0f},                   // they are drawn to the left or to the right
        {.name = "float"},                               // they hang in the air
        {.name = "crowd", .rest = 0.35f},                // how many there are
        {.name = "dive"},                                // how fast the marble comes towards the eye
        {.name = "bend", .lo = -1.0f},                   // how it is wrung round the dish
        {.name = "broad", .rest = 0.3f},                 // how large and deep its folds are
        {.name = "fine", .rest = 0.2f},                  // how many fine veins run through it
        {.name = "spikes", .rest = 0.2f},                // round drops to sharp points
        {.name = "rough"},                               // polished to hammered
        {.name = "glow", .rest = 0.3f, .light = true},   // how strongly the colours on the glass light up
        {.name = "split", .rest = 0.25f},                 // how far the glass takes the colours apart
        {.name = "hue", .turns = true},                  // how far the colours have wandered on
        {.name = "trail"},                               // how long the light the crystals leave behind stays
    };
}

}  // namespace geode::viz::solids
