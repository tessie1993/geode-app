#pragma once
#include <array>
#include <cstdint>
#include <string>
#include <string_view>

#include "viz/modulation/Reactions.hpp"

namespace geode::viz {

// Style DNA: the reaction routes a style plays until the user edits them,
// built from the style id and a seed.
//
// Each style draws a personality: what its picture does on the pulse. A Chroma
// style changes hue, a Swing style looks somewhere new, a Warp style bends. It
// draws a second one from another group for the snare side of the groove. The
// kick side always hears the kick and the snare side the snare or the hats, so
// every style answers the drums whatever else it hears; then layers for the
// big moments, the sustained levels, the top end, colour over the song, rises
// and the melody, then the transients, which every style hears, and last the
// song's long time (every 4 bars or every phrase, counted on the music's own
// bars) and its tune (the melody's line, height, notes or presence), its
// harmony or its form (chords and their motion, tension, key, scale; sections,
// their return and progress, the song part, builds, drops, novelty) and its
// feel and timbre (mood, the key's character, the kind of feeling, brightness,
// noisiness, how the tune is played), which every style hears too. No
// continuous layer follows the absolute loudness: volume is not what the
// picture hears. No layer has a fixed source: each draws its own from a pool
// of GeodeSoundFrame sources (which kick, which level, what drives hue), so
// styles that share a personality still listen to different parts of the
// music.
//
// Pure and deterministic: the same id, seed and traits always give the same
// routes, on every platform, so the live view and an
// export both react alike.

enum class Personality {
    Pulse,   // the camera pushes in on the beat (the old behaviour, now one of many)
    Chroma,  // the hue lands somewhere new on each beat
    // No personality lights the picture up on the beat: the owner took the flash out.
    Twist,   // a radial twist, a new direction per beat
    Warp,    // the domain bends on the beat
    Ripple,  // rings run out on the beat
    Split,   // the colour channels split apart on the beat
    Swing,   // the camera looks somewhere new per beat
    Lens,    // a fisheye bulge on the beat
    // No personality turns the picture on the beat: the owner took every sound-driven spin out.
    Morph,   // the shape morphs on the beat (only shader styles)
};

// What the DNA needs to know about a style, from SceneRegistry.
struct StyleTraits {
    // SceneRegistry::spinRate: 0 for a style that holds still. Rotation and
    // camera roll routes go only to styles that turn.
    float spinRate = 0.0f;
    // A shader style reads morph and the second palette (ParamScope.SHADER_LOOK).
    bool shaderLook = false;
    // One solid 3D object whose finished picture the composite bends (catalogue::holdsShape): the DNA deals it
    // no Twist, Warp or Ripple, which would wind the object and smear what flies round it.
    bool holdsShape = false;
};

struct StyleDna {
    // The DNA leaves the last of its sixteen slots free, so the user can add routes
    // without removing any. Sixteen is what the DNA was dealt for; the matrix itself has room for more
    // (ReactionEngine::kRoutes), and a style's DNA must not grow with it.
    static constexpr int kDnaRoutes = 16;
    static constexpr int kMaxRoutes = kDnaRoutes - 3;
    // The groove's layers (the pulse … the transient) fill at most this many;
    // the musical layers (bars, tune, harmony and form, feel and timbre) come
    // after, within kMaxRoutes. The groove gave up one slot for them: a full
    // groove now drops its last-drawn optional layer (a texture, an accent, a
    // rise, a cruise, a lean, a lift) where it used to keep it. A zoom
    // personality's beat zoom brings one more slot of its own.
    static constexpr int kGrooveRoutes = 8;
    static constexpr int kMusicalLayers = 4;
    static_assert(kGrooveRoutes + 1 + kMusicalLayers <= kMaxRoutes, "the beat zoom and the musical layers fit");

    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    int count = 0;
    Personality lead = Personality::Pulse;    // on the kick side
    Personality second = Personality::Chroma; // on the snare side
};

StyleDna buildStyleDna(std::string_view styleId, int seed, const StyleTraits& traits);

// ── The user's own routes ───────────────────────────────────────────────────────────────────────────

using RouteArray = std::array<ReactRoute, ReactionEngine::kRoutes>;

// The user's side of the matrix (Customize › Music › Reactions): their own list, which plays in place of the DNA.
// `user` false is Auto (no list of their own): the style's DNA plays.
struct HandRoutes {
    RouteArray routes{};
    int count = 0;
    bool user = false;
};

// What plays: the user's list when there is one, else the DNA (each route marked styleDefault). Returns the count;
// slots past it are disabled.
int mergeHand(const HandRoutes& user, const StyleDna& dna, RouteArray& out);

// Whether a route on `target` can move the style `styleId` (the target's catalogue::Scope reaches it).
bool targetReaches(LfoTarget target, const std::string& styleId);

}  // namespace geode::viz
