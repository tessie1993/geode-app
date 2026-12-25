#pragma once
#include <algorithm>
#include <string>
#include <string_view>

#include "viz/modulation/ReactionDna.hpp"

namespace geode::viz {

// What one renderer's reaction matrix plays, and when to work it out again (#750).
//
// The routes are the style's DNA (buildStyleDna), a pure function of two inputs: the scene playing
// (geode_viz_set_scene, and each switch of an export's style schedule, so a take's later styles play their own DNA,
// #352) and the params' reactSeed. Building the DNA every frame would be wasted work, so this keeps the inputs and
// resolves only when they differ from the ones it last resolved.
//
// Pure: the style's traits come through `traits` (SceneRegistry on the device, a stub on the host), so
// core/tests/reaction_resolve_test can drive it. Not thread-safe; geode_viz guards it.
class ReactionResolve {
public:
    using TraitsOf = StyleTraits (*)(std::string_view styleId);

    explicit ReactionResolve(TraitsOf traits) : traits_(traits) {}

    void setScene(std::string_view id) {
        scene_.assign(id);
        sceneSet_ = true;
    }

    void setSeed(int seed) { seed_ = seed; }

    // True when the inputs differ from the ones last resolved (or nothing was resolved yet) and a scene is
    // set: `out` then holds what plays, slots past the count disabled. False leaves `out` alone. Inputs that
    // change and change back between two calls resolve nothing.
    bool resolve(RouteArray& out) {
        if (!sceneSet_) return false;
        if (resolved_ && scene_ == lastScene_ && seed_ == lastSeed_) return false;
        resolved_ = true;
        lastScene_ = scene_;
        lastSeed_ = seed_;
        ++resolves_;
        const StyleDna dna = buildStyleDna(scene_, seed_, traits_ ? traits_(scene_) : StyleTraits{});
        out = RouteArray{};
        std::copy_n(dna.routes.begin(), dna.count, out.begin());
        return true;
    }

    // How many times the routes were worked out (the test's count).
    int resolves() const { return resolves_; }

private:
    TraitsOf traits_;
    // What the shell set last.
    std::string scene_;
    bool sceneSet_ = false;
    int seed_ = 0;
    // What the routes were last worked out from.
    bool resolved_ = false;
    std::string lastScene_;
    int lastSeed_ = 0;
    int resolves_ = 0;
};

}  // namespace geode::viz
