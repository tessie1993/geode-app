#pragma once
#include <optional>
#include <string>
#include <string_view>

#include "viz/nodes/NodeGraph.hpp"

namespace geode::viz::nodes {

// What an Out may move: a live scene param a wave or a reaction route could move too, by its field name (one with a
// GEODE_PARAM_MOD row in viz/params/ParamTable.inc). The row's scale is one unit of the Out.
std::optional<Target> paramTarget(std::string_view name);
// load() for a graph that moves scene params.
Loaded loadForParams(const std::string& text);

}  // namespace geode::viz::nodes
