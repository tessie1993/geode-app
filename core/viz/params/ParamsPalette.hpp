#pragma once
#include "viz/params/Params.hpp"

// The look's own palette inside its scene params: the two hue overrides (paletteBaseOverride, paletteRangeOverride)
// and the colour stops (paletteStop0..7). Pure; host-tested in core/tests/look_files_test.cpp.
namespace geode::viz::palette_params {

// True when the look draws its own palette rather than built-in `palette`: a hue override set or a first stop set.
bool usesCustomPalette(const SceneParams& p);

// How many stops are set from the first, written to out[0..count-1] (out may be null).
int stopsOf(const SceneParams& p, int* out);

}  // namespace geode::viz::palette_params
