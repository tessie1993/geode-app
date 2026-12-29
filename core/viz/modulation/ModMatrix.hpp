#pragma once
#include <array>
#include <cstdint>

#include "api/geode_api.h"
#include "viz/modulation/Lfo.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/params/Params.hpp"

// Mappable modulators: LFOs and envelopes are pure sources, and the matrix rows say which source moves which
// parameter and by how much. One source may feed any number of rows. Pure: no GL, the host tests build it.
namespace geode::viz::modmatrix {

inline constexpr int kLfos = 6;
inline constexpr int kEnvs = 4;
inline constexpr int kRows = 32;
inline constexpr int kMaxPoints = 33;
inline constexpr float kMinHz = 1.0f / 60.0f;  // one cycle a minute
inline constexpr float kMaxHz = 30.0f;
inline constexpr float kMaxAmount = 1.5f;

// Every float field's reach: what an edit is held to and what the editor's sliders span.
struct Range {
    float min;
    float max;
};
inline constexpr Range kHzRange{kMinHz, kMaxHz};
inline constexpr Range kBeatsRange{0.0625f, 32.0f};
inline constexpr Range kUnitRange{0.0f, 1.0f};
inline constexpr Range kBendRange{-1.0f, 1.0f};
inline constexpr Range kDelayRange{0.0f, 10.0f};
inline constexpr Range kSmoothRange{0.0f, 2.0f};
inline constexpr Range kStageRange{0.0f, 5.0f};
inline constexpr Range kReleaseRange{0.0f, 10.0f};
inline constexpr Range kThresholdRange{0.01f, 1.0f};
inline constexpr Range kAmountRange{-kMaxAmount, kMaxAmount};

struct ShapePoint {
    float x = 0.0f;      // 0..1 along the cycle
    float y = 0.0f;      // 0..1
    float curve = 0.0f;  // -1..1 bend of the segment leaving this point
};

enum class ShapePreset { Triangle, Sine, SawDown, SawUp, Square, ExpDown };

// One cycle, drawn as points. The editor shows exactly this, with the playhead at Engine::lfoPhase.
struct LfoShape {
    std::array<ShapePoint, kMaxPoints> points{};
    int count = 0;

    static LfoShape preset(ShapePreset p);
    float at(float phase) const;
    // Sorted by x, held to 0..1, first point at x 0 and last at x 1.
    void normalize();
};

enum class LfoKind { Shape, SampleHold, RandomSmooth, Lorenz, Rossler };
// Free runs on; Retrig restarts on the trigger; OneShot plays one cycle per trigger and holds its end.
enum class LfoMode { Free, Retrig, OneShot };
enum class BeatFeel { Straight, Triplet, Dotted };

struct LfoConfig {
    LfoKind kind = LfoKind::Shape;
    LfoMode mode = LfoMode::Free;
    LfoShape shape = LfoShape::preset(ShapePreset::Triangle);
    bool sync = true;       // beats, else hz
    float hz = 1.0f;        // kMinHz..kMaxHz; also what a synced LFO runs on while the music gives no tempo
    float beats = 1.0f;     // cycle length in beats: 0.25 (1/16) .. 32 (8 bars)
    BeatFeel feel = BeatFeel::Straight;
    float phase = 0.0f;     // start offset, 0..1
    float delay = 0.0f;     // seconds at rest after a start
    float rise = 0.0f;      // seconds fading in after the delay
    float smooth = 0.0f;    // seconds of averaging over the output's recent past
    int trigger = static_cast<int>(ReactSource::Kick);  // Retrig and OneShot restart on this source's hit
};

struct EnvConfig {
    float attack = 0.01f;
    float hold = 0.0f;
    float decay = 0.3f;
    float sustain = 0.0f;
    float release = 0.3f;
    float attackCurve = 0.0f;   // -1..1
    float decayCurve = 0.5f;
    float releaseCurve = 0.5f;
    int trigger = static_cast<int>(ReactSource::Kick);
    // A trigger source fires on its hit; a level source opens the gate above this and closes it below 80% of it.
    float threshold = 0.5f;
    int gate = -1;          // a level source that holds the sustain while it stays near the threshold; -1 none
    bool retrigger = true;  // else a hit while the envelope is rising or held is ignored
    bool track = false;     // the sustain follows the gate's level
};

enum class SourceKind { None, Lfo, Env, Sound };

struct Source {
    SourceKind kind = SourceKind::None;
    int index = 0;  // LFO or envelope number, or a ReactSource ordinal

    bool operator==(const Source&) const = default;
};

struct Row {
    bool on = true;
    Source source{};
    ModCurve curve = ModCurve::Linear;
    float amount = 0.0f;   // -kMaxAmount..kMaxAmount; negative inverts
    bool bipolar = false;  // swings both ways round the parameter, else pushes one way from it
    LfoTarget dest = LfoTarget::None;
    int knob = 0;          // the macro knob a Macro destination turns
    Source aux{};          // scales the amount, 0..1
    bool auxInvert = false;
};

struct Document {
    std::array<LfoConfig, kLfos> lfos{};
    std::array<EnvConfig, kEnvs> envs{};
    std::array<Row, kRows> rows{};
    std::uint32_t seed = 0x9E3779B9u;

    // How many live rows read the source: the number shown on its tab.
    int mapped(Source s) const;
    // The rows in use: an editor's list is the leading rows that name a source.
    int rowCount() const;
};

// Where the frame sits. With a song position every LFO is a function of it (or of the beat clock) and the settings, so a
// render, a replay and a start in the middle agree; without one (the mic, another app's audio) the engine adds up dt.
struct Clock {
    double songSeconds = -1.0;   // below 0: none
    std::uint32_t playSeed = 0;  // another seed, other random values
};

// The on-screen surface's modulators as its last frame left them, for the editor's playheads. Process-wide, any thread.
struct Live {
    std::array<float, kLfos> lfoPhase{};
    std::array<float, kLfos> lfoValue{};
    std::array<float, kEnvs> envValue{};
};

class Engine;
void publishLive(const Engine& engine);
Live live();

class Engine {
public:
    Document doc{};

    void reset();
    void tick(float dt, const GeodeSoundFrame& sound, const ReactSignals& signals, const Clock& clock = {});
    void apply(SceneParams& p) const;
    // What the rows add to a macro knob's turn this frame.
    float knobOffset(int knob) const;

    // 0..1 along the shape: the editor's playhead.
    float lfoPhase(int i) const { return lfo_[static_cast<size_t>(i)].phase; }
    // Unipolar 0..1 after smooth; delay and rise scale the rows, not this.
    float lfoValue(int i) const { return lfo_[static_cast<size_t>(i)].out; }
    float envValue(int i) const { return env_[static_cast<size_t>(i)].level; }
    float rowValue(int i) const { return rowOut_[static_cast<size_t>(i)]; }

private:
    enum class Stage { Idle, Attack, Hold, Decay, Sustain, Release };
    // One LFO's place on its clock. A light row runs on the same state at a rate held to the flash limit.
    struct Track {
        double run = 0.0;   // cycles added up while there is no song position
        double ease = 0.0;  // cycles still being eased out after the beat clock came or went
        double last = 0.0;  // the cycles shown last frame
        bool locked = false;
        bool seen = false;
    };
    struct LfoState {
        float phase = 0.0f;
        float out = 0.0f;
        float light = 0.0f;  // out, for the rows on a light parameter
        float fade = 1.0f;
        double age = 0.0;    // seconds since a start or a hit, while there is no song position
        double hit = -1.0;   // the song position of the last trigger; below 0 none
        std::uint32_t hits = 0;
        Track plain{};
        Track slow{};
        bool started = false;
    };
    struct EnvState {
        Stage stage = Stage::Idle;
        float level = 0.0f;
        float peak = 1.0f;
        float t = 0.0f;
        float from = 0.0f;
        bool gate = false;
    };

    void tickLfo(int i, float dt, const GeodeSoundFrame& sound, const ReactSignals& signals, const Clock& clock, float push);
    void tickEnv(int i, float dt, const GeodeSoundFrame& sound, const ReactSignals& signals);
    // The shape's value `cycles` cycles in: a function of its arguments alone.
    float raw(int i, double cycles, std::uint32_t base, std::uint32_t playSeed) const;
    float held(int i, std::uint32_t cycle, std::uint32_t playSeed) const;
    // Unipolar 0..1 and its fade (an LFO's delay and rise; 1 for the rest).
    void read(Source s, bool light, const ReactSignals& signals, float& uni, float& fade) const;
    float contribution(const Row& r, bool light, float amount, const ReactSignals& signals) const;

    std::array<LfoState, kLfos> lfo_{};
    std::array<EnvState, kEnvs> env_{};
    std::array<float, kRows> rowOut_{};
};

}  // namespace geode::viz::modmatrix
