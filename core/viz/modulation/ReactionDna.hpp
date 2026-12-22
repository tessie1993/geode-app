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
// style changes hue, a Flash style blooms, a Swing style looks somewhere new, a
// Warp style bends. It draws a second one from another group for the snare
// side of the groove. The kick side always hears the kick and the snare side
// the snare or the hats, so every style answers the drums whatever else it
// hears; then layers for the big moments, the sustained levels,
// the top end, colour over the song, rises and the melody, then the
// transients, which every style hears, and last the song's long time (every
// 4 bars or every phrase, counted on the music's own bars) and its tune (the
// melody's line, height, notes or presence), its harmony or its form (chords
// and their motion, tension, key, scale; sections, their return and progress,
// the song part, builds, drops, novelty) and its feel and timbre (mood, the
// key's character, the kind of feeling, brightness, noisiness, how the tune is
// played), which every style hears too. No continuous layer follows the absolute loudness: volume is not
// what the picture hears. No layer has a
// fixed source: each draws its own from a pool of GeodeSoundFrame sources
// (which kick, which level, what drives hue), so styles that share a
// personality still listen to different parts of the music. A layer that follows a
// hit reads it Centred (its own strength, no floor: ReactMode::Centred); one that
// follows a level relative to the song reads it as it always has (typical reads 0.5),
// so the default looks rest where they did.
//
// Pure and deterministic: the same id, seed and traits always give the same
// routes, on every platform, so the live view and an
// export both react alike.

enum class Personality {
    Pulse,   // the camera pushes in on the beat (the old behaviour, now one of many)
    Chroma,  // the hue lands somewhere new on each beat
    Flash,   // brightness and bloom swell on the beat (soft: luminance floors and safety apply)
    Twist,   // a radial twist, a new direction per beat
    Warp,    // the domain bends on the beat
    Ripple,  // rings run out on the beat
    Split,   // the colour channels split apart on the beat
    Swing,   // the camera looks somewhere new per beat
    Lens,    // a fisheye bulge on the beat
    // No personality turns the picture on the beat: the owner took every sound-driven spin out.
    Morph,   // the shape morphs on the beat (only shader styles)
};
constexpr int kPersonalityCount = static_cast<int>(Personality::Morph) + 1;

// What the DNA needs to know about a style, from SceneRegistry.
struct StyleTraits {
    // SceneRegistry::spinRate: 0 for a style that holds still. Rotation and
    // camera roll routes go only to styles that turn.
    float spinRate = 0.0f;
    // A shader style reads morph and the second palette (ParamScope.SHADER_LOOK).
    bool shaderLook = false;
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

    // A deal for the music (dealStyleDna) adds the beat grid's layer after the DNA's own routes, into the slots the
    // DNA leaves the user, and never past the last.
    static constexpr int kGridRoutes = 2;
    static_assert(kMaxRoutes + kGridRoutes < kDnaRoutes, "the grid layer leaves the last slot free");

    std::array<ReactRoute, ReactionEngine::kRoutes> routes{};
    int count = 0;
    Personality lead = Personality::Pulse;    // on the kick side
    Personality second = Personality::Chroma; // on the snare side
    // How many of the first routes are the pulse's (the two personalities): the style's identity, which a deal for
    // the music never re-points.
    int pulse = 0;
};

// The style's own DNA: what Music › Reactions lists, and what a user's first edit copies.
StyleDna buildStyleDna(std::string_view styleId, int seed, const StyleTraits& traits);

// The style's traits as the catalogue knows them (SceneRegistry's spin rate and shader look).
StyleTraits catalogueTraits(const std::string& styleId);

// ── The DNA dealt for the music (R4b) ───────────────────────────────────────────────────────────────
//
// The DNA above is the style's; what plays while no list of the user's does is that DNA dealt again for the music
// it hears, so a song, and a chorus against a verse, each look their own while the style stays itself:
//
//   a new song    every layer may hear another source of its own kind (another kick, another level), each depth is
//                 drawn again, and up to two structural layers move somewhere else the style shows. The pulse keeps
//                 its targets (the style's personalities), so the same style keeps its family of reactions.
//   a section     a lighter variation of the song's deal: depths, one source, perhaps one target, seeded by Form's
//                 section number, so a chorus that comes back looks as it did.
//   its energy    every depth scales with the song part: deeper in a drop and a returning section (a chorus), gentler
//                 in an intro, a breakdown or an outro. Colour and toggles are left alone, and a luminance route
//                 never deepens past the style's own, by a song, a section or a part (VisualSafety clamps the rest).
//   the grid      one or two gentle moves locked to the beat and the bar (BeatSin/BeatTri, read Centred), so steady
//                 music shows a pulse when its transients are soft; they rest at 0 while no beat is locked.
//   Reduced Motion  the style's own DNA, undealt: no source heard anew, no target moved, no grid layer, no depth past
//                 its own (a gentle part still takes some away).
//
// Pure and deterministic: the same style, seed, traits and cue always deal the same routes, and the cue comes from
// the music's own frames and the play's seed (MusicWatch), never a clock, so an export deals as the screen does.

struct MusicCue {
    // The song: 0 deals the style's own DNA; any other value is a song of its own (MusicWatch::songKey).
    std::uint32_t song = 0;
    int section = -1;        // Form's section number in this song, 0..7; -1 before one is heard
    int state = -1;          // its GEODE_SECTION_* song part; -1 unknown
    bool returning = false;  // the section was heard before in this song (a chorus coming back)
    bool reducedMotion = false;

    bool operator==(const MusicCue& o) const {
        return song == o.song && section == o.section && state == o.state && returning == o.returning &&
               reducedMotion == o.reducedMotion;
    }
    bool operator!=(const MusicCue& o) const { return !(*this == o); }
};

StyleDna dealStyleDna(std::string_view styleId, int seed, const StyleTraits& traits, const MusicCue& cue);

// How far a song part takes the DNA's depths (1 for a verse or an unknown part).
float sectionDepth(int state, bool returning);

// Which style's DNA the routes a renderer was handed are, so it can deal them again for the music. An empty style:
// the routes are the user's own list (or none), never dealt again.
struct DnaOrigin {
    std::string style;
    int seed = 0;
    StyleTraits traits{};
};

// The music a deal is made for, one frame at a time. The song is the play (the director's seed, pinned for an export)
// and the analysis's count of its start-overs since the play began (Emotion::State::song: a new track, a seek, a
// re-warm), which every reader of one analysis shares, however late it attached. Form's part (intro … outro) is
// followed on any frame that plays; a section number only when the song reaches it (it changes after a section change,
// a drop's included, which Form names a bar later), as ReactSignals sees one. A new epoch, this reader's own count,
// forgets the sections, as the new song's Form numbers them afresh. Cheap: a few compares a frame.
class MusicWatch {
public:
    // True when the cue moved on.
    bool step(std::uint64_t play, const sound::Emotion::State* heard, const GeodeSoundFrame& f, float dt, bool reducedMotion);
    const MusicCue& cue() const { return cue_; }
    // The song's key: 0 only for no play and its first song.
    static std::uint32_t songKey(std::uint64_t play, int songs);

private:
    void newSong();

    MusicCue cue_{};
    bool primed_ = false;
    std::uint64_t play_ = 0;
    std::uint32_t song_ = 0;  // the analysis's song of the play (Emotion::State::song), as last heard
    std::uint32_t epoch_ = 0;
    bool epochHeard_ = false;
    unsigned int seen_ = 0;
    bool pending_ = false;
};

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
