#pragma once
#include <array>
#include <bitset>
#include <cstdint>

#include "api/geode_api.h"
#include "sound/Emotion.hpp"
#include "util/Circular.hpp"
#include "viz/modulation/Edge.hpp"
#include "viz/modulation/Lfo.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz {

// The reaction matrix: many audio features routed to many targets, each route
// with its own amount, curve, mode and smoothing. The matrix is
// the one place music moves a picture, the user's to see and edit; viz/modulation/ReactionDna seeds it per style, so two
// styles hear the same bar of music differently.
//
// Pure: no GL, no allocation, no locks. tick() runs on the render thread once
// per frame with the frame's sound (core/sound); the same frame/dt sequence always
// gives the same output, which is what keeps an exported frame equal to the
// one on screen.

// Wire ordinals; mirrored by dev.geode.render.ReactSource. Append only.
//
// One source per GeodeSoundFrame value (core/sound/SoundFrame.h), grouped as the Customize picker shows
// them. This is the second numbering: the old analyser's 34 sources were replaced wholesale, and saved
// routes from before it are dropped (ReactionText's "reactions/2"), so each style restarts on its DNA.
// What a route reads for each source is a 0..1 (StereoPan and Interval -1..1) view of the field; see
// kSourceTable in Reactions.cpp for how each kind is shaped.
enum class ReactSource {
    // Levels: relative to the song (~0.5 typical, 1 a strong hit), then the shaped 0..1 layer.
    Bass, Mid, Treble, Vol, BassAtt, MidAtt, TrebleAtt, VolAtt, Sub, SubAtt, MidHigh, MidHighAtt,
    Low, Middle, High, Level, BassPresence, MidPresence, TreblePresence, Intensity, Presence,
    // Clocks: how fast each clock runs right now (Spin integrates it back into the clock).
    BassTime, MidTime, TrebleTime, CurvedTime, HitTime, NoteTime,
    // Texture.
    Loudness, Centroid, Rolloff, Flatness, DensitySlow, DensityFast, Flux, EnergyTrend, PeakFreq, PeakMag,
    StereoWidth, StereoPan /* -1..1 */,
    // Drums: envelopes, toggles and the per-hit random, then the triggers (every hit, every Nth).
    KickEnv, SnareEnv, HatEnv, OnsetEnv, KickToggle, SnareToggle, KickRandom,
    Kick, Snare, Hat, Kick2, Kick4, Kick8, Kick16, Snare2, Snare4,
    // Events.
    HardCut, Onset, Silence, Returned, Surge,
    // Melody.
    NoteChange, Legato, Reattack, NoteRandom, PitchClass, PitchHeight, PitchConfidence, Interval /* -1..1 */,
    Glide, Vibrato, Evenness, RunDensity,
    // EQ: the 16 Band EQ centres (25 Hz … 22 kHz), each relative like the levels.
    Eq25, Eq40, Eq60, Eq90, Eq150, Eq240, Eq370, Eq590, Eq930, Eq1k5, Eq2k3, Eq3k6, Eq5k6, Eq8k9, Eq14k, Eq22k,
    // The musical layer (core/sound: Rhythm, Harmony, Form). Rhythm: phases ramp 0..1 per beat, bar and
    // 8-bar phrase; tempo reads bpm over the fastest the detector measures (0 while none is heard); the onset kinds are relative.
    BeatPhase, BarPhase, PhrasePhase, BeatConf, Bpm, Beat, Downbeat, Phrase, FluxLow, FluxMid, FluxHigh, Hfc,
    // Harmony: key, chord, tension, and the scale's mood from the musical intelligence database.
    KeyHue, KeyRoot, KeyMajor, KeyClarity, ChordHue, Tension, HarmonicChange, ScaleRoot, ScaleBrightness, ScaleTension, ScaleFit,
    // Form: the song part reads state / 5 (GEODE_SECTION_*), the section number id / 7.
    Novelty, SectionChange, SectionState, SectionId, BuildUp, Drop,
    // The player (core/sound/PlayerSignals): its fades, which the tap before the volume never hears.
    FadeGain,
    // Transients (core/sound/Transient): the sharp start of any sound, its envelope, and how steep the last one was.
    Transient, TransientEnv, TransientSharpness,
    // Counted on the music's own bars (Rhythm's downbeats, bar in the phrase, phrase): every bar, every 2, every 4
    // (16 beats in 4/4, 12 in 3/4) and every phrase (8 bars). Hold steps to a new value on each count and keeps it
    // until the next; Pulse is a trigger on the count (every bar's and every phrase's are Downbeat and Phrase above);
    // Flip toggles 0/1 on each count. Only a locked beat counts: with none heard they stay still.
    BarHold, BarFlip, Bar2Hold, Bar2Pulse, Bar2Flip, Bar4Hold, Bar4Pulse, Bar4Flip, PhraseHold, PhraseFlip,
    // The melody line: its contour (-1 falling … 1 rising, over the last second or two), every new note (a change
    // or the same one struck again), and whether a tune sounds at all.
    MelodyContour /* -1..1 */, MelodyNote, MelodyPresence,
    // The feeling (core/sound/Emotion, as the director heard it): the leading scale degree changed, the mood
    // (-1 sad … 1 happy) and the felt tension.
    DegreeAccent, Valence /* -1..1 */, FeltTension,
    // How the chord tension is moving: -1 easing … 1 tightening, over the last few seconds.
    TensionRise /* -1..1 */,
    // The feeling's other sides (core/sound/Emotion, as the director heard it): how much it drives (the felt
    // energy), the key's side of the circle of fifths (-1 mellow … 1 brilliant), and what kind of feeling it is:
    // the leading GEMS kind as kind / 8 (wonder, transcendence, tenderness, nostalgia, peace, power, joy, tension,
    // sadness, in Emotion::Gems order), held until another kind clearly leads; then five kinds' own shares, each
    // reading 1 at three times its even share. Transcendence sits beside wonder, tenderness and nostalgia beside
    // peace and sadness, and tension is FeltTension, so those four have no share of their own.
    FeltEnergy, KeySharpness /* -1..1 */, FeelingKind, FeelWonder, FeelPeace, FeelPower, FeelJoy, FeelSadness,
    // The song part as states (core/sound/Form's sectionState): 1 while Form calls this part an intro, a verse, a
    // build, a drop, a breakdown or an outro, else 0.
    InIntro, InVerse, InBuild, InDrop, InBreakdown, InOutro,
    // A section heard before comes back (Form names a new section with an old section's number), and how far
    // through its section the music is: 0 at the start … 1 at the length this song's sections have run so far.
    SectionReturn, SectionProgress,
    // How fast the chords move round the circle of fifths: 0 still … 1 at a quarter of the circle a second.
    ChordMotion,
    // Absolute loudness and drive (core/sound/LufsMeter), none relative to the song: momentary (400 ms) and
    // short-term (3 s) loudness, how busy the texture is, and the drive, the music's magnitude.
    LoudnessMomentary, LoudnessShortTerm, Busy, Drive,
    // The beat grid: waves on Rhythm's own phases, 0..1, 1 on the beat. Sin/Tri N run once every N beats, aligned to
    // the bar and phrase (4 is the bar in 4/4); BarSin is once a bar in any metre; PhraseRamp rises through the
    // 8-bar phrase. While no beat is locked they glide to 0.5 over about a second.
    BeatSin1, BeatSin2, BeatSin4, BeatSin8, BeatTri1, BeatTri2, BeatTri4, BeatTri8, BarSin, PhraseRamp,
    // Band spikes: the band's fast envelope over its ~4 s mean, less one, 0..1 (MilkDrop's bass over bass_att):
    // a steady band reads 0, a rise to twice its level reads 1.
    BassSpike, MidSpike, TrebleSpike,
};
constexpr int kReactSourceCount = static_cast<int>(ReactSource::TrebleSpike) + 1;

// The source catalogue: what the Customize picker, the Events recipes and the saved formats call each
// source. C++ owns it (the user's rule: the reaction feature lives in C++); the shell reads it in
// viz/modulation/ModCatalog's table and does not keep its own list. `name` is the stable saved name,
// `group` the picker section (LEVELS, DRUMS, EVENTS, MELODY, CLOCKS, TEXTURE, EQ, RHYTHM, HARMONY, FORM, BEAT_GRID), `event` a trigger
// held as an envelope rather than a level, `circle` a value on a circle (a hue, a pitch class, a phase):
// the route smoothing follows it round the seam (util/Circular.hpp) instead of sweeping back across the
// whole circle, so the rule is data, not a list in the smoother.
struct ReactSourceInfo {
    const char* name;
    const char* label;
    const char* group;
    bool event;
    Circle circle = Circle::None;
};
const ReactSourceInfo& reactSourceInfo(ReactSource s);
// Which float of GeodeSoundFrame a source reads (its place in the frame, scalars first), or -1 for a source
// ReactSignals works out from other fields. core/tests/sound_sources_test.cpp holds every analysis output to one.
int reactSourceField(ReactSource s);

// Follow: target += amount * curve(source).
// Step: each rising edge of the source adds amount to an accumulator (a hue
//   jump, a quarter turn, a new camera angle), glided by the route smoothing.
// Spin (shown as "Add up"): the accumulator integrates amount * source per
//   second, so a held value moves the target on (a melody or a tension
//   carries a path forward) instead of pushing it out and back.
// Jump: each rising edge holds a new seeded random value in -amount..amount
//   (sample and hold), glided by the route smoothing: a new hue, angle or
//   warp per hit instead of the same push every time.
// Toggle: each rising edge flips the target between 0 and amount (a palette
//   swap, a mirror on or off), glided by the route smoothing. Step cannot do
//   this: an amount of 2 folds back to 0 on every edge.
// JumpSettled: a Jump that takes a rising edge only once its last value has
//   had its glide (attack + release) to land, so a busy trigger (a hat, a
//   chord change after chord change) cannot flicker it: the threshold's
//   re-arm level is the hysteresis, the glide the minimum gap.
// Step and Spin accumulators are folded through a triangle wave into -1..1, so
// a target stepped forever stays bounded and never wraps with a pop: stepped on
// a bar count, it zig-zags up and down the range.
enum class ReactMode { Follow, Step, Spin, Jump, Toggle, JumpSettled };
constexpr int kReactModeCount = static_cast<int>(ReactMode::JumpSettled) + 1;

struct ReactRoute {
    bool enabled = false;
    ReactSource source = ReactSource::Bass;
    LfoTarget target = LfoTarget::None;
    ReactMode mode = ReactMode::Follow;
    float amount = 0.3f;      // -2..2
    ModCurve curve = ModCurve::Linear;
    float attackSeconds = 0.05f;
    float releaseSeconds = 0.3f;
    // True for a route an Event Responder response compiled (viz/modulation/Responder): it reads the level the
    // responder gives it (ReactionEngine::setExternal) instead of `source`. Never saved: the responses are.
    bool external = false;
    // True for a route the style's own DNA dealt (mergeHand), as against one the user added. Never saved. Only a
    // style route can be switched off on its own by the Event Responder; the user's are never held back.
    bool styleDefault = false;
};

// Every source value for one frame, computed once and shared by all routes.
//
// Most sources read one GeodeSoundFrame field. The bar counts, the melody line, the feeling, the song part's
// states, a section's return and progress and the chords' motion are derived here from the frame's own fields
// (and the director's feeling, when the caller has one), so they need no new wire field; they depend only on
// the frame sequence, so an export hears them as the screen does.
class ReactSignals {
public:
    void reset();
    // `feeling` is the Emotion state the director heard this frame; without one the feeling's levels read 0 (its
    // kind keeps the last one heard).
    void step(const GeodeSoundFrame& f, float dt, const sound::Emotion::State* feeling = nullptr);
    float value(ReactSource s) const { return values_[static_cast<size_t>(s)]; }
    // Whether the frame this step read carried a raw trigger for the source: the once-only hit itself, not its decayed envelope.
    bool hit(ReactSource s) const { return hit_[static_cast<size_t>(s)]; }
    bool keyChangeHit() const { return keyChangeHit_; }
    static bool isTrigger(ReactSource s);
    // Onsets seen so far, wrapping at kCountWrap: a per-hit seed for shaders.
    float onsetCount() const { return onsetCount_; }
    // Hard cuts seen so far, same wrap: lets a shader hold a variation per big moment.
    float cutCount() const { return cutCount_; }
    static constexpr float kCountWrap = 4096.0f;
    // A key change: 1 when the key the music is in (KeyHue) has held a new one for kKeyHoldSeconds, then fading
    // over kKeyChangeSeconds. Not a source of the matrix (the sources are append only); the Key change moment reads it.
    float keyChange() const { return keyChange_; }
    static constexpr float kKeyHoldSeconds = 1.0f;
    static constexpr float kKeyChangeSeconds = 1.5f;
    // Half a step of the circle of fifths: how far KeyHue must sit from the settled key to count as another.
    static constexpr float kKeyStep = 1.0f / 24.0f;
    // How clear the key must read to be believed, so a flicker between neighbours cannot fire it (as kTrustedBeat).
    static constexpr float kKeyTrusted = 0.3f;

private:
    void stepDerived(const GeodeSoundFrame& f, float dt, const sound::Emotion::State* feeling);

    std::array<float, kReactSourceCount> values_{};
    std::array<bool, kReactSourceCount> hit_{};
    bool keyChangeHit_ = false;
    // The clocks' values last frame, for their rates.
    std::array<float, kReactSourceCount> lastClock_{};
    bool clocksPrimed_ = false;
    // The melody line: its pitch (MIDI) through a fast and a slow follower while a note sounds.
    float melodyFast_ = 0.0f;
    float melodySlow_ = 0.0f;
    bool melodyPrimed_ = false;
    // The chord tension through a fast and a slow follower, for its rise.
    float tensionFast_ = 0.0f;
    float tensionSlow_ = 0.0f;
    // The leading kind of feeling (Emotion::Gems), -1 before any feeling is heard.
    int feelingKind_ = -1;
    // The sections Form has named so far (a bit per sectionId), the last one (-1 before the first frame), and
    // whether a section change waits for its name.
    unsigned int seenSections_ = 0;
    int lastSection_ = -1;
    bool sectionPending_ = false;
    // Section progress: the frame's sectionBars last frame, the bars since the section began, and how long this
    // song's sections have run (bars, learned at each boundary; two phrases until the first boundary is heard).
    static constexpr float kFirstSectionBars = 16.0f;
    float lastSectionBars_ = 0.0f;
    float barsInSection_ = 0.0f;
    float sectionLength_ = kFirstSectionBars;
    bool sectionPrimed_ = false;
    // Chord motion: the chord's place on the circle of fifths last frame, and its speed round it (circles a second).
    float lastChordHue_ = 0.0f;
    float chordSpeed_ = 0.0f;
    bool chordPrimed_ = false;
    float onsetCount_ = 0.0f;
    float cutCount_ = 0.0f;
    // The key the music has settled in (KeyHue), the candidate it may be moving to and for how long that has held.
    float settledKey_ = 0.0f;
    float candidateKey_ = 0.0f;
    float candidateSeconds_ = 0.0f;
    bool keyKnown_ = false;
    float keyChange_ = 0.0f;
    // The beat grid: its own position in the phrase (beats), pulled onto Rhythm's so a re-snapped grid glides; the
    // metre it reads (3 or 4 beats a bar); whether the beat counts as locked; and the waves' swing, 0 (resting at
    // 0.5) … 1.
    float gridBeats_ = 0.0f;
    int gridMeter_ = 4;
    bool gridLocked_ = false;
    float gridSwing_ = 0.0f;
};

// ── Customize › Music's moments and the hand mask ───────────────────────────────────────────────────
//
// The owner's rule: "Auto drives every untouched moment; a hand-set moment shows a 'mine' mark and the
// director leaves it alone; 'Reset to Auto' is in its ⋮." All of it is native: the moments and
// the mask here, where the director reads them; the merge with the live DNA and the page's edits in
// viz/modulation/ReactionDna. Kotlin only labels the rows and passes the mask along.
//
// WHY a moment is a set of sources, not one: the DNA and the director deal routes from every drum signal
// (the kick's envelope, its hit, every 4th kick, its toggle), and a listener hears all of them as "the
// kick". The sets never overlap, so a route belongs to at most one moment. Sources no moment claims (the
// mids, the stereo pan, an EQ band) are the "unclaimed" part, which only the whole-list route editor
// (Modulate › Reactions) takes over.

// Wire ordinals, in the page's order; the shell labels them in that order. Append only.
//
// The first ten are Customize › Music's rows (kPageMoments, GEODE_MUSIC_MOMENTS): they claim sources and take the
// hand mask's bits. The five after them are the Event Responder's (viz/modulation/Responder): events with no sources
// of their own to claim, so no saved route or mask changes owner. Beat and Bar come only when a beat is heard.
// Collide is the picture's own event, not the music's: two Things touched (Responder Bank::hear, fed from
// ThingPool::drainEvents). It has no source and no trigger, so MomentWatch never raises it.
enum class Moment {
    Kick, Snare, Hat, Bass, Drop, BuildUp, ChordChange, NewSection, Note, Loudness,
    Beat, Bar, Onset, LoudnessPeak, KeyChange, Collide,
};
constexpr int kPageMoments = static_cast<int>(Moment::Loudness) + 1;
constexpr int kMomentCount = static_cast<int>(Moment::Collide) + 1;

using ReactSourceMask = std::bitset<kReactSourceCount>;

// The hand mask: bit i is Moment i set by hand; kUnclaimed is every source no moment claims. kAll is the
// whole list (the route editor's edit, and a list saved before the mask existed).
namespace hand {
constexpr std::uint32_t kUnclaimed = 1u << 30;
constexpr std::uint32_t kAll = ((1u << kPageMoments) - 1u) | kUnclaimed;
constexpr std::uint32_t bit(Moment m) { return 1u << static_cast<int>(m); }
// Every source the mask hands to the user.
ReactSourceMask sources(std::uint32_t mask);
// The moment `s` belongs to, or -1 when no moment claims it. Only the page's moments claim sources.
int momentOf(ReactSource s);
// Process-wide like the macro bank and the director, so every renderer's director (screen, export)
// keeps off the same moments. 0 (nothing the hand's) until the shell pushes the saved mask.
// A mask counts only while the user has a list of their own (`hasUser`): with none the DNA plays every
// moment, so a mask left over from a stale or unreadable saved list (#355) must not switch off the
// director's routes. global() is then 0, whatever mask came with it.
void setGlobal(std::uint32_t mask, bool hasUser);
std::uint32_t global();
// The source a moment is heard on as a trigger: the first event in its set (the kick's hit, a drop, a new section),
// else its first source (bass, build-up, loudness have no event). The Responder's: Beat, Downbeat, Onset, Surge, and
// KeyHue for a key change (whose pulse is ReactSignals::keyChange, which MomentWatch reads in its place).
ReactSource trigger(Moment m);
}  // namespace hand

// Customize › Music's moments as triggers, for a wave or an envelope the user set "On a moment" (viz/modulation/Lfo, viz/modulation/Adsr).
// A moment comes when its trigger (hand::trigger) rises through 0.5, and comes again only after it fell below 0.3: the
// reaction matrix's Step rule, so a held level is one moment, not one a frame. Silence brings none.
class MomentWatch {
public:
    static constexpr float kRise = edge::kRise;
    static constexpr float kRearm = edge::kRearm;
    // The bit per Moment that came this frame: a trigger moment on its raw hit, a level moment on the rise through kRise.
    std::uint32_t step(const ReactSignals& signals);
    std::uint32_t step(const std::array<float, kMomentCount>& triggers);
    void reset() { high_.fill(edge::State{}); }

private:
    std::uint32_t stepEdges(const std::array<edge::In, kMomentCount>& in);
    std::array<edge::State, kMomentCount> high_{};
};

class ReactionEngine {
public:
    // Room for the style's DNA (its groove, its transient, its bar-count and its melody routes), the user's routes
    // and the recipes, and the routes the Event Responder compiles its parameter responses into. The DNA still
    // deals at most StyleDna::kMaxRoutes.
    static constexpr int kRoutes = 256;
    static constexpr int kConfigFloats = 8; // enabled, source, target, mode, amount, curve, attack, release

    std::array<ReactRoute, kRoutes> routes{};

    void reset();
    void tick(const GeodeSoundFrame& f, float dt, const sound::Emotion::State* feeling = nullptr);
    // tick() in its two halves, for a caller that gives the external routes their levels in between: the signals
    // first, then the routes. Call both, in this order, once a frame.
    void stepSignals(const GeodeSoundFrame& f, float dt, const sound::Emotion::State* feeling = nullptr);
    void tickRoutes();
    // The level an external route reads this frame (0..1); cleared by reset().
    void setExternal(int route, float level);
    // Adds every enabled route's output to its target's field in `p`, in place, scaled by its reactAmount and the drive.
    void apply(SceneParams& p) const;

    const ReactSignals& signals() const { return signals_; }
    float output(int route) const { return out_[static_cast<size_t>(route)]; }

    // Luminance targets get a floor on their smoothing so no route can turn a
    // drum into a strobe; the magnitude is still clamped by safety::apply.
    static constexpr float kLuminanceMinAttack = 0.08f;
    static constexpr float kLuminanceMinRelease = 0.35f;

    static float fold(float accumulator);

private:
    ReactSignals signals_;
    std::array<float, kRoutes> acc_{};
    std::array<float, kRoutes> out_{};
    std::array<float, kRoutes> external_{};
    float dt_ = 0.0f;
    const edge::State& edgeOf(size_t k, const ReactRoute& r, float level);
    // Whether the route has resolved a frame since it was enabled (or since reset): the first one snaps out_ to its target.
    std::array<bool, kRoutes> primed_{};
    // The (target, source, mode) the route resolved last: a route re-pointed in place is a new cable and snaps again.
    std::array<int, kRoutes> cableKey_{};
    // The music's absolute reach (core/sound/DriveGain) of the frame last ticked: apply() scales what the audio
    // adds by it, never the params' base values.
    float gain_ = 1.0f;
    std::array<edge::State, kRoutes> high_{};
    std::array<unsigned int, kRoutes> jumpSeed_{};
    // A settled Jump's wait before its next edge counts, seconds (0: ready).
    std::array<float, kRoutes> settle_{};
    // A Follow route on a circular source smooths the source on its circle, before the curve and the
    // amount; `circ_` is that smoothed value, `circSource_` the source it follows plus one (0: not primed, so a fresh engine needs no reset).
    std::array<float, kRoutes> circ_{};
    std::array<int, kRoutes> circSource_{};
    // Where the output was when the route started following its circle, and how far (0..1) it has
    // glided from there, so a route the director or the DNA swaps in eases in like any other.
    std::array<float, kRoutes> circFrom_{};
    std::array<float, kRoutes> circBlend_{};

    float nextJump(int route);
};

}  // namespace geode::viz
