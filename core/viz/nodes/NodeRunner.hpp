#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <span>
#include <vector>

#include "sound/SoundDetail.hpp"
#include "sound/SoundFrame.h"
#include "viz/nodes/NodeGraph.hpp"

namespace geode::viz::nodes {

// One analysis hop, as a graph counts time.
struct HopTime {
    float seconds = 512.0f / 48000.0f;  // how long the hop is
    float topHz = 20000.0f;             // where the frame's 64-point spectrum ends: 20 kHz, or half a slower track's rate
    // What the graph hears of it beyond the frame (Program::needs); null when the hop came without.
    const sound::SoundDetail* detail = nullptr;
};

// A graph's state, and its one step. A step reads one hop's frame, that hop's length and where the knobs stand, and
// nothing else: no clock, no frame rate, no global. So the same hops from the same reset give the same values, bit for bit, however they are dealt
// out between drawn frames.
//
// The steady outs are apart: settle() moves them, on drawn time, and neither a hop nor a reset touches them.
//
// The constructor sets aside what its program needs, from under 1 KB to about 260 KB for the largest a file can ask
// for. step() and settle() take no lock, allocate nothing and write no log. One thread.
class NodeRunner {
public:
    // What an Out on a light target rises and falls at least this slowly by (time constants, seconds): the floors the
    // reaction routes hold such a target to, so no graph turns a drum into a strobe (Resolver.cpp keeps the two equal).
    static constexpr float kLightRise = 0.08f;
    static constexpr float kLightFall = 0.35f;
    // A turned knob is 90% of the way there in this long, so a finger's steps, or a MIDI knob's, make no jump.
    static constexpr float kKnobEase = 0.1f;

    // At rest, as after reset(0). The program is not null.
    explicit NodeRunner(std::shared_ptr<const Program> program);

    // Every node the hops step at rest. `seed` moves the noise nodes to another pattern.
    void reset(std::uint32_t seed);
    // Null `knobs` is each at its default.
    void step(const GeodeSoundFrame& frame, const HopTime& hop, const KnobValues* knobs = nullptr);
    // The steady outs and what feeds them, `dt` seconds of drawn time on; the first call starts with every knob where it
    // stands. A knob goes the same way in the same time whatever the steps.
    void settle(float dt, const KnobValues* knobs = nullptr);

    // A node's last value, by its place in Program::ops and which of its channels (an editor's meter), and an Out's, by
    // its place in Program::outs.
    float value(int op, int channel = 0) const {
        const Program::Op& of = program_->ops[static_cast<size_t>(op)];
        return (of.heard ? values_ : steady_)[of.first + static_cast<size_t>(channel)];
    }
    float out(int i) const { return outs_[static_cast<size_t>(i)]; }
    // All the channels of an out that takes a set, as they came: the floors of a light are for one value alone.
    std::span<const float> outSet(int i) const {
        const Program::Op& of = program_->ops[static_cast<size_t>(program_->outs[static_cast<size_t>(i)].op)];
        return std::span<const float>(of.heard ? values_ : steady_).subspan(of.first, of.channels);
    }

private:
    // What an op reads: a wire of one gives every channel its value.
    struct Wires {
        const float* values;
        const Program::Op& op;
        float at(size_t input, size_t channel) const { return values[op.from[input] + ((op.wide >> input & 1u) != 0u ? channel : 0)]; }
        // Whether the last input, the one that starts an op over, is on: above 0, as a hit is on its one hop.
        bool restarts(size_t input, size_t channel) const { return op.inputs > input && at(input, channel) > 0.0f; }
    };
    // What a hop's length makes of a Lag's or a Spring's settings, the same for all its channels: kept until a hop of
    // another length, which a track at another rate brings.
    struct Swing {
        double omega = 0.0;
        double damping = 0.0;
        double a = 0.0, beta = 0.0, fade = 0.0, c = 0.0, s = 0.0;  // under critical
        double slow = 0.0, fast = 0.0, slowFade = 0.0, fastFade = 0.0;  // over it
        Swing() = default;
        Swing(double omega, double damping, double dt);
        void move(double& y, double& v, double target, double dt) const;
    };
    struct Pace {
        float dt = 0.0f;               // 0: not worked out yet
        std::array<float, 2> reach{};  // up, then down
        std::array<Swing, 2> swing{};  // the same; a Spring has the first alone
    };
    enum class Stage : uint8_t { Idle, Delay, Attack, Peak, Decay, Sustain, Release };
    struct State {
        double t = 0.0;      // Trigger: into its stage. Noise: periods since the reset. Wave: into its cycle, 0..1.
        double since = 0.0;  // Trigger: seconds since it last fired
        double y = 0.0;      // what it stands at; Wave: the beat phase it has reached; Range: the least
        double v = 0.0;      // its speed; Range: the most
        float last = 0.0f;  // the input a hop ago; Trigger: the level its stage began at; Band and Source: what it last heard
        float lo = 0.0f;    // Band: its ends in spectrum points, for topHz
        float hi = 0.0f;
        float topHz = 0.0f;
        Stage stage = Stage::Idle;
        bool primed = false;
        bool high = false;  // over the threshold, and not back under the release threshold yet
        bool up = true;     // Lag with overshoot: the way its input last moved
        bool held = false;  // Trigger: no release point since it fired
        uint8_t on = 0;     // Logic: a bit for each input that is on
    };

    // One op's channels, into y; `stateless` those that only their inputs decide, which settle() steps too.
    void stateless(const Program::Op& op, float* values) const;
    void source(const Program::Op& op, float* y, const GeodeSoundFrame& frame, const HopTime& hop);
    void bands(const Program::Op& op, float* y, const GeodeSoundFrame& frame, const HopTime& hop, float topHz);
    void envelope(const Program::Op& op, const Wires& in, float* y, float dt);
    void filter(const Program::Op& op, const Wires& in, float* y, float dt);
    void noise(const Program::Op& op, float* y, float dt);
    void delayed(const Program::Op& op, const Wires& in, float* y, float dt);
    void spread(const Program::Op& op, float x, float* y, float dt);

    const Pace& paceOf(const Program::Op& op, float dt);

    // And one channel of an op.
    float band(const Program::Op& op, State& s, float low, float high, const GeodeSoundFrame& frame, const HopTime& hop, float topHz, size_t& from);
    // The same from the frame's 64 points, for a hop that came without its detail.
    static float coarseBand(const Program::Op& op, State& s, float low, float high, const GeodeSoundFrame& frame, float topHz);
    static float range(const Program::Op& op, State& s, float x, float dt);
    static float lag(const Program::Op& op, State& s, float x, float dt, const Pace& pace);
    static float trigger(const Program::Op& op, State& s, float x, float dt);
    static float spring(const Program::Op& op, State& s, float x, float dt, const Swing& swing);
    static float area(const Program::Op& op, State& s, float x, bool restarted, float dt);
    static float count(const Program::Op& op, State& s, float x, bool restarted);
    static float wave(const Program::Op& op, State& s, bool restarted, float beatPhase, float dt);
    static float logic(const Program::Op& op, State& s, const Wires& in, size_t channel);
    static float knob(const Program::Knob& knob, State& s, float to, float dt);

    // Where this hop, and one `ago` hops before it, sits in an op's ring.
    size_t now(const Program::Op& op) const { return static_cast<size_t>(hops_ % op.ring); }
    static size_t before(const Program::Op& op, size_t now, size_t ago) { return now >= ago ? now - ago : now + op.ring - ago; }

    // Where the detail's points begin, in Hz and in octaves over 1 Hz, for the analysis rate they were worked out for.
    struct Edges {
        float fineHz = 0.0f;
        float topHz = 0.0f;
        std::array<float, sound::SoundDetail::kPoints + 1> hz{};
        std::array<float, sound::SoundDetail::kPoints + 1> octave{};
    };

    std::shared_ptr<const Program> program_;
    std::uint32_t seed_ = 0;
    std::uint64_t hops_ = 0;
    std::vector<float> values_;   // every op's channels, by Program::Op::first
    std::vector<State> states_;   // by Program::Op::state
    std::vector<Pace> paces_;     // by Program::Op::pace
    std::vector<float> history_;  // by Program::Op::at: a ring a channel, and after a filter's its weights, newest hop first
    // The width in hops each filter's weights were worked out for, by its op (0: none); only a graph with a ring has any.
    std::vector<int> weightHops_;
    std::array<float, kMaxOuts> outs_{};
    std::vector<float> steady_;  // values_ as settle() has them, and its knobs' states; none without a steady Out
    std::vector<State> steadyKnobs_;
    std::unique_ptr<Edges> edges_;  // for a graph with a band
};

}  // namespace geode::viz::nodes
