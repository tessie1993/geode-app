#include "viz/modulation/ModTargets.hpp"

namespace geode::viz::modtargets {

namespace {

using catalogue::Scope;

bool known(LfoTarget t) { return static_cast<int>(t) >= 0 && static_cast<int>(t) < kTargetCount; }

std::string build() {
    std::string out = "modulation|" + std::to_string(kTextVersion) + "\n";
    for (int i = 0; i < kTargetCount; ++i) {
        const auto t = static_cast<LfoTarget>(i);
        out += "target|" + std::to_string(i) + "|" + name(t) + "|" + catalogue::name(scopeOf(t)) + "|" + std::to_string(paramSlotOf(t)) + "\n";
    }
    return out;
}

}  // namespace

// A legacy target's frozen name; any later one is its field's name (viz/modulation/ModTable.hpp).
const char* name(LfoTarget target) {
    if (!known(target)) return "";
    const int i = static_cast<int>(target);
    return i < modtable::kLegacyCount ? modtable::kLegacy[static_cast<size_t>(i)].name
                                      : SceneParams::fieldNames()[static_cast<size_t>(paramSlotOf(target))];
}

// The scope of the field the target writes; None and the retired targets write none and are Universal.
Scope scopeOf(LfoTarget target) {
    const int slot = known(target) ? paramSlotOf(target) : -1;
    return slot >= 0 ? SceneParams::meta(static_cast<ParamSlot>(slot)).scope : Scope::Universal;
}

bool reaches(LfoTarget target, const std::string& styleId) {
    return paramSlotOf(target) >= 0 && catalogue::reaches(scopeOf(target), styleId);
}

const std::string& text() {
    static const std::string kText = build();
    return kText;
}

}  // namespace geode::viz::modtargets
