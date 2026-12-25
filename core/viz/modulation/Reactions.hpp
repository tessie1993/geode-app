#pragma once
#include <array>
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
// the one place music moves a picture; viz/modulation/ReactionDna seeds it per style, so two styles hear the same bar
// of music differently.
//
// Pure: no GL, no allocation, no locks. tick() runs on the render thread once
// per frame with the frame's sound (core/sound); the same frame/dt sequence always
// gives the same output, which is what keeps an exported frame equal to the
// one on screen.

// Nothing saves these: a style's routes are built from its id (ReactionDna) each time it loads.
//
// One source per GeodeSoundFrame value (core/sound/SoundFrame.h), by group.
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
    // The eight ranges over 40 Hz–16 kHz (GeodeSoundFrame's held, sudden, rise): what rings on in each, what just
    // started there, and the trigger where a start stands out. Every start at once is OnsetEnv.
    HeldSub, HeldLow, HeldWarm, HeldBody, HeldMid, HeldEdge, HeldBright, HeldAir,
    SuddenSub, SuddenLow, SuddenWarm, SuddenBody, SuddenMid, SuddenEdge, SuddenBright, SuddenAir,
    RiseSub, RiseLow, RiseWarm, RiseBody, RiseMid, RiseEdge, RiseBright, RiseAir, OnsetEnv,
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
    // 8-bar phrase (a phase, like PhrasePhase). While no beat is locked they glide to 0.5 over about a second, and
    // over a jump of Rhythm's grid they dip to 0.5 and back rather than race through the beats between.
    BeatSin1, BeatSin2, BeatSin4, BeatSin8, BeatTri1, BeatTri2, BeatTri4, BeatTri8, BarSin, PhraseRamp,
    // Band spikes: the band's fast envelope over its ~4 s mean, less one, 0..1 (MilkDrop's bass over bass_att):
    // a steady band reads 0, a rise to twice its level reads 1.
    BassSpike, MidSpike, TrebleSpike,
};
constexpr int kReactSourceCount = static_cast<int>(ReactSource::TrebleSpike) + 1;

// Range `range` (0 lowest .. 7 highest) of a group of eight, given its first source.
constexpr ReactSource ofRange(ReactSource first, int range) { return static_cast<ReactSource>(static_cast<int>(first) + range); }

// The source catalogue. `name` is the stable name, `group` the source's family (LEVELS, RANGES, EVENTS, MELODY, CLOCKS,
// TEXTURE, EQ, RHYTHM, HARMONY, FORM, BEAT_GRID), `event` a trigger held as an envelope rather than a level, `circle` a
// value on a circle (a hue, a pitch class, a phase): the route smoothing follows it round the seam
// (util/Circular.hpp) instead of sweeping back across the whole circle, so the rule is data, not a list in the
// smoother.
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
//   had its glide (attack + release) to land, so a busy trigger (a high range, a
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
    static bool isTrigger(ReactSource s);
    // Onsets seen so far, wrapping at kCountWrap: a per-hit seed for shaders.
    float onsetCount() const { return onsetCount_; }
    // Hard cuts seen so far, same wrap: lets a shader hold a variation per big moment.
    float cutCount() const { return cutCount_; }
    static constexpr float kCountWrap = 4096.0f;

private:
    void stepDerived(const GeodeSoundFrame& f, float dt, const sound::Emotion::State* feeling);

    std::array<float, kReactSourceCount> values_{};
    std::array<bool, kReactSourceCount> hit_{};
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
    // The musical epoch of the last feeling heard (Emotion::State::epoch), and whether one has been heard.
    uint32_t epoch_ = 0;
    bool epochHeard_ = false;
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
    // The beat grid: its own position in the phrase (beats), pulled onto Rhythm's; the metre it reads (3 or 4 beats a
    // bar); whether the beat counts as locked and how long the certainty has held over the lock line; the waves'
    // swing, 0 (resting at 0.5) … 1; and the dip over a jump of Rhythm's grid, 1 … 0 while it moves there.
    float gridBeats_ = 0.0f;
    int gridMeter_ = 4;
    bool gridLocked_ = false;
    float gridLockSeconds_ = 0.0f;
    float gridSwing_ = 0.0f;
    float gridDip_ = 1.0f;
    bool gridDipping_ = false;
};

class ReactionEngine {
public:
    // Room for the style's DNA (at most StyleDna::kMaxRoutes) and the routes the director deals.
    static constexpr int kRoutes = 256;

    std::array<ReactRoute, kRoutes> routes{};

    void reset();
    void tick(const GeodeSoundFrame& f, float dt, const sound::Emotion::State* feeling = nullptr);
    // Adds every enabled route's output to its target's field in `p`, in place, scaled by its reactAmount and the drive.
    void apply(SceneParams& p) const;

    const ReactSignals& signals() const { return signals_; }
    float output(int route) const { return out_[static_cast<size_t>(route)]; }

    // Luminance targets get a floor on their smoothing so no route can turn a
    // hit into a strobe; the magnitude is still clamped by safety::apply.
    static constexpr float kLuminanceMinAttack = 0.08f;
    static constexpr float kLuminanceMinRelease = 0.35f;

    static float fold(float accumulator);

private:
    ReactSignals signals_;
    std::array<float, kRoutes> acc_{};
    std::array<float, kRoutes> out_{};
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
