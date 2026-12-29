#include "viz/params/ParamsPalette.hpp"

#include "viz/colour/Colour.hpp"

namespace geode::viz::palette_params {

bool usesCustomPalette(const SceneParams& p) {
    return p.paletteBaseOverride >= 0.0f || p.paletteRangeOverride >= 0.0f || p.paletteStop0 != SceneParams::kNoStop;
}

int stopsOf(const SceneParams& p, int* out) {
    const auto stops = p.paletteStops();
    int n = 0;
    while (n < colour::kMaxStops && stops[static_cast<size_t>(n)] != SceneParams::kNoStop) {
        if (out) out[n] = stops[static_cast<size_t>(n)];
        ++n;
    }
    return n;
}

}  // namespace geode::viz::palette_params
