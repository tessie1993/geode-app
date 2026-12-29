#pragma once
#include <string>

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/modulation/Lfo.hpp"

// The modulation-target table (#642): what every LfoTarget is called and which styles it reaches (the catalogue
// scope of the field it writes). Pure: the host tests build it beside the catalogue.
//
// text() is the whole table in one piece, which mod_targets_test holds to its fixture.
namespace geode::viz::modtargets {

// Bumped whenever a row type or field changes meaning.
constexpr int kTextVersion = 4;
constexpr int kTargetCount = static_cast<int>(kLastLfoTarget) + 1;

// A legacy target's frozen NAME, a later one its field's name; "" outside the targets.
const char* name(LfoTarget target);
catalogue::Scope scopeOf(LfoTarget target);
// Whether moving `target` changes anything on `styleId`. None, a retired target and anything outside the enum
// reach no style.
bool reaches(LfoTarget target, const std::string& styleId);

// Rows, '|'-separated, one per line, in this order:
//   modulation|<kTextVersion>
//   target|<ordinal>|<NAME>|<SCOPE>|<wire slot of the field it writes, -1 none>     every LfoTarget, in ordinal order
const std::string& text();

}  // namespace geode::viz::modtargets
