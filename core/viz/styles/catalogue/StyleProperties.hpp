#pragma once
#include <functional>
#include <optional>
#include <string>
#include <vector>

#include "viz/nodes/StyleLinks.hpp"

namespace geode::viz {

// What a style's own links can move beside the look's controls (viz/nodes/StyleLinks). A fragment style declares them in its
// source, a scene drawn in C++ in a table beside it, listed here. None for a style that names nothing.
std::vector<nodes::Property> propertiesOf(const std::string& styleId,
                                          const std::function<std::optional<std::string>(const std::string& path)>& readAsset,
                                          std::string* why = nullptr);

}  // namespace geode::viz
