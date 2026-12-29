#pragma once
#include <array>
#include <cstdint>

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
// step() takes no lock, allocates nothing and writes no log. One thread. Around 41 KB, all of it here.
class NodeRunner {
public:
    // What an Out on a light target rises and falls at least this slowly by (time constants, seconds): the floors the
    // reaction routes hold such a target to, so no graph turns a drum into a strobe (Resolver.cpp keeps the two equal).
    static constexpr float kLightRise = 0.08f;
    static constexpr float kLightFall = 0.35f;
    // Hops an envelope or a filter remembers: a second at every rate the engine analyses at.
    static constexpr int kHistory = 192;
    // And a delay or an echo: two seconds, 12 KB for the kMaxDelays of them.
    static constexpr int kDelayHistory = 2 * kHistory;
    // A turned knob is 90% of the way there in this long, so a finger's steps, or a MIDI knob's, make no jump.
    static constexpr float kKnobEase = 0.1f;

    // Every node at rest. `seed` moves the noise nodes to another pattern.
    void reset(std::uint32_t seed);
    // Null `knobs` is each at its default.
    void step(const Program& program, const GeodeSoundFrame& frame, const HopTime& hop, const KnobValues* knobs = nullptr);

    // A node's last value, by its place in Program::ops (an editor's meter), and an Out's, by its place in Program::outs.
    float value(int op) const { return values_[static_cast<size_t>(op)]; }
    float out(int i) const { return outs_[static_cast<size_t>(i)]; }

private:
    enum class Stage : uint8_t { Idle, Delay, Attack, Peak, Decay, Sustain, Release };
    struct State {
        double t = 0.0;      // Trigger: into its stage. Noise: periods since the reset. Wave: into its cycle, 0..1.
        double since = 0.0;  // Trigger: seconds since it last fired
        double y = 0.0;      // what it stands at; Wave: the beat phase it has reached
        double v = 0.0;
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

    float source(const Program::Op& op, State& s, const GeodeSoundFrame& frame, const HopTime& hop) const;
    float band(const Program::Op& op, State& s, const GeodeSoundFrame& frame, const HopTime& hop, float topHz);
    // The same from the frame's 64 points, for a hop that came without its detail.
    float coarseBand(const Program::Op& op, State& s, const GeodeSoundFrame& frame, float topHz) const;
    float lag(const Program::Op& op, State& s, float x, float dt) const;
    float envelope(const Program::Op& op, State& s, float x, float dt);
    float trigger(const Program::Op& op, State& s, float x, float dt) const;
    float filter(const Program::Op& op, float x, float dt);
    float noise(const Program::Op& op, State& s, float dt) const;
    float area(const Program::Op& op, State& s, float x, float dt) const;
    float count(const Program::Op& op, State& s, float x) const;
    float delayed(const Program::Op& op, float x, float dt);
    float wave(const Program::Op& op, State& s, float beatPhase, float dt) const;
    float choose(const Program::Op& op, float index) const;
    float logic(const Program::Op& op, State& s) const;
    float knob(const Program::Knob& knob, State& s, float to, float dt) const;
    // Whether an op's last input, the one that starts it over, is on: above 0, as a hit is on its one hop.
    bool restarted(const Program::Op& op, int input) const { return op.inputs > input && values_[op.in[static_cast<size_t>(input)]] > 0.0f; }

    std::uint32_t seed_ = 0;
    std::uint64_t hops_ = 0;
    std::array<float, kMaxNodes> values_{};
    std::array<float, kMaxOuts> outs_{};
    std::array<State, kMaxNodes> states_{};
    std::array<std::array<float, kHistory>, kMaxHistories> history_{};
    // A gaussian filter's weights, newest hop first, and the width in hops they were worked out for (0: none).
    std::array<std::array<float, kHistory>, kMaxHistories> weights_{};
    std::array<int, kMaxHistories> weightHops_{};
    std::array<std::array<float, kDelayHistory>, kMaxDelays> delays_{};
    // Where the detail's points begin, in Hz and in octaves over 1 Hz, for the analysis rate they were worked out for.
    struct Edges {
        float fineHz = 0.0f;
        float topHz = 0.0f;
        std::array<float, sound::SoundDetail::kPoints + 1> hz{};
        std::array<float, sound::SoundDetail::kPoints + 1> octave{};
    } edges_;
};

}  // namespace geode::viz::nodes
