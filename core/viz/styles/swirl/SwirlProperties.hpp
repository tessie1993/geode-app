#pragma once
#include <cstddef>
#include <vector>

#include "viz/nodes/StyleLinks.hpp"

namespace geode::viz::swirl {

// A trial: it plays by this id and stands in no list, until the owner says whether it becomes a style.
inline constexpr const char* kStyleId = "chord_swirl";

// What the style's links can move, and where each stands in properties().
enum Place : std::size_t { Emit, Seed, Flow };

inline std::vector<nodes::Property> properties() {
    return {
        {.name = "emit", .lo = 0.0f, .hi = 1.0f, .rest = 0.0f},                 // how far the gate stands open
        {.name = "seed", .lo = 0.0f, .hi = 1.0f, .rest = 0.0f, .turns = true},  // the burst's number over source.seeds
        {.name = "flow", .lo = 0.0f, .hi = 4.0f, .rest = 1.0f},                 // the scale of the swirl
    };
}

}  // namespace geode::viz::swirl
