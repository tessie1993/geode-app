// Host-side checks for a renderer's reaction resolve (core/viz/modulation/ReactionResolve, #750). Built and run by CI
// ("Native host tests" in .github/workflows/native-host-tests.yml) with the system compiler; no GL, no device.
//
// What is pinned: what the native renderer plays is the style's DNA (buildStyleDna), slots past its count off. And it
// works the routes out again exactly when the seed or the scene changes: never on a repeat of the same inputs, and once
// for several changes made between two renders.
#include <cstdint>
#include <cstdio>
#include <string_view>

#include "viz/modulation/ReactionResolve.hpp"

using namespace geode::viz;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

// SceneRegistry stands in: the DNA only needs whether a style turns and whether it reads the shader look.
StyleTraits traitsOf(std::string_view id) {
    StyleTraits t;
    t.spinRate = id == "glow_vortex" ? 0.4f : 0.0f;
    t.shaderLook = id.substr(0, 4) == "neon" || id == "glow_vortex";
    return t;
}

bool sameRoute(const ReactRoute& a, const ReactRoute& b) {
    return a.enabled == b.enabled && a.source == b.source && a.target == b.target && a.mode == b.mode &&
           a.amount == b.amount && a.curve == b.curve && a.attackSeconds == b.attackSeconds &&
           a.releaseSeconds == b.releaseSeconds;
}

// Every enabled slot the same, every slot past the count off: what the matrix plays is identical.
bool plays(const RouteArray& got, const StyleDna& want) {
    for (int i = 0; i < ReactionEngine::kRoutes; ++i) {
        const ReactRoute& g = got[static_cast<size_t>(i)];
        const ReactRoute& w = want.routes[static_cast<size_t>(i)];
        if (i < want.count) {
            if (!sameRoute(g, w)) return false;
        } else if (g.enabled) {
            return false;
        }
    }
    return true;
}

// One resolve call: did it work the routes out, and is the result the style's DNA?
bool step(ReactionResolve& r, std::string_view scene, int seed, const char* what) {
    // Every slot on to begin with: resolve() clears what the last style left.
    RouteArray got{};
    for (ReactRoute& route : got) route.enabled = true;
    const bool resolved = r.resolve(got);
    if (resolved) check(plays(got, buildStyleDna(scene, seed, traitsOf(scene))), what);
    return resolved;
}

void testPlaysTheDna() {
    const char* scenes[] = {"neon_chrome_sea", "glow_vortex", "fluid", "arbor_1"};
    for (const char* scene : scenes) {
        for (int seed : {0, 1, 7, 4242}) {
            ReactionResolve r(&traitsOf);
            r.setScene(scene);
            r.setSeed(seed);
            check(step(r, scene, seed, "a style plays its DNA"), "resolved the DNA");
        }
    }
}

void testResolvesExactlyOnChange() {
    ReactionResolve r(&traitsOf);
    RouteArray out{};
    check(!r.resolve(out), "nothing to resolve before a scene is set");
    r.setSeed(3);
    check(!r.resolve(out) && r.resolves() == 0, "a seed alone does not resolve without a scene");

    r.setScene("neon_chrome_sea");
    check(step(r, "neon_chrome_sea", 3, "first scene"), "the first scene resolves");
    check(!r.resolve(out), "the same inputs do not resolve again");
    r.setScene("neon_chrome_sea");
    r.setSeed(3);
    check(!r.resolve(out) && r.resolves() == 1, "setting the same scene and seed again does not resolve");

    r.setSeed(4);
    check(step(r, "neon_chrome_sea", 4, "seed"), "a new seed resolves");
    r.setScene("glow_vortex");
    check(step(r, "glow_vortex", 4, "scene"), "a new scene resolves");
    check(r.resolves() == 3, "one resolve per change");

    const int before = r.resolves();
    r.setScene("arbor_1");
    r.setSeed(9);
    check(step(r, "arbor_1", 9, "coalesced"), "several changes before a render resolve");
    check(r.resolves() == before + 1, "several changes between two renders resolve once");

    r.setScene("glow_vortex");
    r.setSeed(10);
    r.setScene("arbor_1");
    r.setSeed(9);
    check(!r.resolve(out) && r.resolves() == before + 1, "inputs changed and changed back between two renders do not resolve");
}

// An export's style schedule feeds setScene mid-render (#352): each switch deals that style's own DNA.
void testScheduleSwitchesFollowTheirStyle() {
    ReactionResolve r(&traitsOf);
    r.setSeed(2);
    r.setScene("neon_chrome_sea");
    RouteArray first{};
    check(r.resolve(first), "the starting style resolves");
    for (const char* scene : {"glow_vortex", "arbor_1", "neon_chrome_sea"}) {
        r.setScene(scene);  // a scheduled cue, same seed
        check(step(r, scene, 2, "a scheduled switch plays the new style's DNA"), "the switch resolves");
    }
}

}  // namespace

int main() {
    testPlaysTheDna();
    testResolvesExactlyOnChange();
    testScheduleSwitchesFollowTheirStyle();
    if (failures) {
        std::printf("reaction_resolve_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("reaction_resolve_test: ok\n");
    return 0;
}
