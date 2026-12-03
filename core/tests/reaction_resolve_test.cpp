// Host-side checks for a renderer's reaction resolve (core/viz/modulation/ReactionResolve, #750). Built and run by CI
// ("Native host tests" in .github/workflows/native-host-tests.yml) with the system compiler; no GL, no device.
//
// What is pinned: what the native renderer plays equals the old Kotlin path (StyleReactionsCache): the
// style's DNA (buildStyleDna) with no list of the user's, else the user's routes (mergeHand). And it works the
// routes out again exactly when the seed, the scene or the user's routes change: never on a repeat of the same
// inputs, never on routes that are not a list of the user's, and once for several changes made between two renders.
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

// The old Kotlin path. No user list: the DNA, padded with disabled routes (ModConfigCodec.packReactions).
// A list: the user's routes.
int oldPath(std::string_view scene, int seed, const HandRoutes* user, RouteArray& out) {
    out = RouteArray{};
    const StyleDna dna = buildStyleDna(scene, seed, traitsOf(scene));
    if (!user) {
        for (int i = 0; i < dna.count; ++i) out[static_cast<size_t>(i)] = dna.routes[static_cast<size_t>(i)];
        return dna.count;
    }
    return mergeHand(*user, dna, out);
}

// Every enabled slot the same, every slot past the count off: what the matrix plays is identical.
bool plays(const RouteArray& got, const RouteArray& want, int count) {
    for (int i = 0; i < ReactionEngine::kRoutes; ++i) {
        const ReactRoute& g = got[static_cast<size_t>(i)];
        const ReactRoute& w = want[static_cast<size_t>(i)];
        if (i < count) {
            if (!sameRoute(g, w)) return false;
        } else if (g.enabled) {
            return false;
        }
    }
    return true;
}

HandRoutes userList(float amount) {
    HandRoutes h;
    h.user = true;
    h.count = 2;
    ReactRoute& kick = h.routes[0];
    kick.enabled = true;
    kick.source = ReactSource::Bass;
    kick.target = LfoTarget::Zoom;
    kick.mode = ReactMode::Follow;
    kick.amount = amount;
    ReactRoute& hat = h.routes[1];
    hat.enabled = true;
    hat.source = ReactSource::Treble;
    hat.target = LfoTarget::Bloom;
    hat.amount = 0.5f;
    return h;
}

// One resolve call: did it work the routes out, and is the result the old path's?
bool step(ReactionResolve& r, std::string_view scene, int seed, const HandRoutes* user, const char* what) {
    RouteArray got{};
    const bool resolved = r.resolve(got);
    if (resolved) {
        RouteArray want{};
        const int n = oldPath(scene, seed, user, want);
        check(plays(got, want, n), what);
    }
    return resolved;
}

void testMatchesOldPath() {
    const char* scenes[] = {"neon_chrome_sea", "glow_vortex", "fluid", "arbor_1"};
    for (const char* scene : scenes) {
        for (int seed : {0, 1, 7, 4242}) {
            ReactionResolve r(&traitsOf);
            r.setScene(scene);
            r.setSeed(seed);
            check(step(r, scene, seed, nullptr, "the DNA alone equals buildStyleDna"), "resolved the DNA");
            const HandRoutes user = userList(1.2f);
            r.setHand(user);
            check(step(r, scene, seed, &user, "the user's list equals mergeHand"), "resolved the user's list");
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
    check(step(r, "neon_chrome_sea", 3, nullptr, "first scene"), "the first scene resolves");
    check(!r.resolve(out), "the same inputs do not resolve again");
    r.setScene("neon_chrome_sea");
    r.setSeed(3);
    check(!r.resolve(out) && r.resolves() == 1, "setting the same scene and seed again does not resolve");

    r.setSeed(4);
    check(step(r, "neon_chrome_sea", 4, nullptr, "seed"), "a new seed resolves");
    r.setScene("glow_vortex");
    check(step(r, "glow_vortex", 4, nullptr, "scene"), "a new scene resolves");
    check(r.resolves() == 3, "one resolve per change");

    HandRoutes none = userList(1.0f);
    none.user = false;
    r.setHand(none);
    check(!r.resolve(out), "routes that are not a list of the user's do not resolve");

    HandRoutes user = userList(1.0f);
    r.setHand(user);
    check(step(r, "glow_vortex", 4, &user, "routes"), "the user's routes resolve");
    const HandRoutes copy = userList(1.0f);
    r.setHand(copy);
    check(!r.resolve(out), "the same routes again (a new list, equal values) do not resolve");

    user = userList(-0.7f);
    r.setHand(user);
    check(step(r, "glow_vortex", 4, &user, "route values"), "a changed route resolves");

    r.setHand(HandRoutes{});
    check(step(r, "glow_vortex", 4, nullptr, "back to Auto"), "dropping the user's list resolves the DNA");

    const int before = r.resolves();
    r.setScene("arbor_1");
    r.setSeed(9);
    user = userList(0.9f);
    r.setHand(user);
    check(step(r, "arbor_1", 9, &user, "coalesced"), "several changes before a render resolve");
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
        r.setScene(scene);  // a scheduled cue, same seed and hand
        check(step(r, scene, 2, nullptr, "a scheduled switch plays the new style's DNA"), "the switch resolves");
    }
}

// What the renderer is told the routes are, to deal them for the music (R4b): the scene's DNA while no list of the
// user's plays, nothing to deal while one does.
void testOriginNamesTheDna() {
    ReactionResolve r(&traitsOf);
    check(r.origin().style.empty(), "nothing resolved yet names no DNA");
    r.setScene("glow_vortex");
    r.setSeed(6);
    RouteArray out{};
    r.resolve(out);
    const DnaOrigin dna = r.origin();
    check(dna.style == "glow_vortex" && dna.seed == 6 && dna.traits.spinRate == traitsOf("glow_vortex").spinRate &&
              dna.traits.shaderLook == traitsOf("glow_vortex").shaderLook,
          "the DNA playing names its style, seed and traits");
    const HandRoutes user = userList(0.8f);
    r.setHand(user);
    r.resolve(out);
    check(r.origin().style.empty(), "the user's own list is never dealt again");
    r.setHand(HandRoutes{});
    r.resolve(out);
    check(r.origin().style == "glow_vortex", "back to Auto, the DNA is named again");
}

}  // namespace

int main() {
    testMatchesOldPath();
    testOriginNamesTheDna();
    testResolvesExactlyOnChange();
    testScheduleSwitchesFollowTheirStyle();
    if (failures) {
        std::printf("reaction_resolve_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("reaction_resolve_test: ok\n");
    return 0;
}
