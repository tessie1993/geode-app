#include "viz/styles/catalogue/StyleProperties.hpp"

#include <algorithm>
#include <iterator>

#include "viz/nodes/LinkedStyles.hpp"
#include "viz/sparks/SparkStreams.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/solids/TumbleLinks.hpp"

namespace geode::viz {

std::vector<nodes::Property> propertiesOf(const std::string& styleId,
                                          const std::function<std::optional<std::string>(const std::string& path)>& readAsset,
                                          std::string* why) {
    std::vector<nodes::Property> all;
    if (catalogue::kindOf(styleId) == catalogue::Kind::Solids) all = solids::tumbleProperties();
    if (catalogue::isShaderStyle(styleId)) {
        // The style's own file only: what a library declares belongs to every style that includes it.
        if (const std::optional<std::string> source = readAsset("shaders/" + styleId + "_frag.glsl")) all = nodes::propertiesIn(*source, why);
    }
    // Its particles, whatever kind of style it is.
    if (const std::optional<std::string> links = readAsset(nodes::LinkedStyles::pathOf(styleId))) {
        std::ranges::move(sparks::propertiesOf(sparks::streamsIn(*links, why)), std::back_inserter(all));
    }
    return all;
}

}  // namespace geode::viz
