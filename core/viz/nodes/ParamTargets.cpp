#include "viz/nodes/ParamTargets.hpp"

#include "viz/params/Params.hpp"

namespace geode::viz::nodes {

std::optional<Target> paramTarget(std::string_view name) {
    const int slot = SceneParams::slotOf(name);
    if (slot < 0 || SceneParams::retired(static_cast<ParamSlot>(slot))) return std::nullopt;
    const ParamMod& mod = kParamMods[static_cast<size_t>(slot)];
    if (!mod.on) return std::nullopt;
    return Target{slot, mod.scale, (mod.flags & kModLight) != 0u, SceneParams::spec(static_cast<ParamSlot>(slot)).kind == ParamKind::Circular};
}

Loaded loadForParams(const std::string& text) { return load(text, &paramTarget); }

}  // namespace geode::viz::nodes
