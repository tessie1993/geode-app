#include "viz/styles/catalogue/StyleProperties.hpp"

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/solids/TumbleLinks.hpp"

namespace geode::viz {

std::vector<nodes::Property> propertiesOf(const std::string& styleId,
                                          const std::function<std::optional<std::string>(const std::string& path)>& readAsset,
                                          std::string* why) {
    if (catalogue::kindOf(styleId) == catalogue::Kind::Solids) return solids::tumbleProperties();
    if (!catalogue::isShaderStyle(styleId)) return {};
    // The style's own file only: what a library declares belongs to every style that includes it.
    const std::optional<std::string> source = readAsset("shaders/" + styleId + "_frag.glsl");
    return source ? nodes::propertiesIn(*source, why) : std::vector<nodes::Property>{};
}

}  // namespace geode::viz
