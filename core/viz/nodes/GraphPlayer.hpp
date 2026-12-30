#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <string_view>
#include <utility>
#include <vector>

#include "sound/SoundFrame.h"
#include "viz/nodes/NodeGraph.hpp"
#include "viz/nodes/NodeRunner.hpp"
#include "viz/params/Params.hpp"

namespace geode::viz::nodes {

// A graph playing on a renderer: it hears each analysis hop once (hop()), is told where between two hops the drawn frame
// is (at()), and moves the params (apply()). With no graph loaded it holds no state and every call is a test of a
// pointer.
//
// A frame shows the line from the value a hop ago to the last hop's, so a move is as smooth at 120 fps as at 30 and the
// same at the same sample: one hop late (about 11 ms), because an export never has the hop after its frame.
//
// A steady out is a setting, not a reaction: it needs no hop, moves on drawn time (settle()) and goes into the look by
// itself (applySteady()), at its full reach whatever is heard.
//
// One thread. set() allocates; nothing else does.
class GraphPlayer {
public:
    // No program takes the graph away. A new graph starts at rest, its knobs where the setup has them.
    void set(Setup setup);
    void set(std::shared_ptr<const Program> program) { set(Setup(std::move(program))); }
    // Turns a knob, by its node's id, from the next hop on: eased (NodeRunner::kKnobEase) once the graph has heard one,
    // so a turn makes no jump. It stays there over a seek and a new play. False when the graph has no such knob. On this
    // player's thread; from any other, Renderer::setSoundKnob.
    bool setKnob(std::string_view id, float value) { return setup_.turn(id, value); }
    // All of them, by place in Program::knobs.
    void setKnobs(const KnobValues& knobs) { setup_.knobs = knobs; }
    bool loaded() const { return setup_.program != nullptr; }
    const Program* program() const { return setup_.program.get(); }
    const NodeRunner* runner() const { return runner_.get(); }

    // The play's seed (the director's), before its hops: another one is another play, and the graph starts at rest.
    void play(std::uint32_t seed);
    // At rest, until the next hop: a seek, a new source.
    void restart();
    // Whether it has heard a hop since it was last at rest.
    bool started() const { return heard_; }
    // How many seconds of hops, up to a minute.
    float heardFor() const { return heardFor_; }
    // The player named a track boundary, which no hop carries: the next hop hears sectionChange at full strength.
    void oweSectionChange() { sectionChangeOwed_ = loaded(); }

    // One hop: `position` is the sample it ended on and `length` how many samples it is, in the caller's count.
    void hop(const GeodeSoundFrame& frame, const HopTime& time, std::int64_t position, std::int64_t length);
    // The sample the drawn frame is at.
    void at(std::int64_t position);

    // An out's value where the frame is, by its place in Program::outs; 0 before the first hop, or a steady one's first
    // settle().
    float out(int i) const;
    // The same for an out that takes a set: channel `channel` of it.
    float out(int i, int channel) const;
    // The same as a place on a circle, `turns` turns an out's 1: one that wrapped between the two hops goes on the short way.
    float turned(int i, int channel, float turns) const;
    // The music's drive where the frame is (sound/DriveGain), which a reaction is scaled by.
    float gain() const { return gainBefore_ + (gain_ - gainBefore_) * part_; }
    int channels(int i) const { return setup_.program->ops[static_cast<size_t>(setup_.program->outs[static_cast<size_t>(i)].op)].channels; }
    // Adds or multiplies each out into its param, held to the param's range, scaled as a reaction route is: by
    // reactAmount and the music's drive (sound/DriveGain). Ahead of safety::apply. The steady ones are not in it.
    // `reach` 0..1 takes less of them all.
    void apply(SceneParams& p, float reach = 1.0f) const;

    bool steady() const { return loaded() && setup_.program->steady; }
    // One drawn frame: the steady outs `dt` seconds on, a turned knob easing there. A new graph's stand where its knobs
    // do at once; a seek, a new play or no sound at all changes nothing.
    void settle(float dt);
    // Adds or multiplies each steady out into its param, held to the param's range and scaled by nothing. Ahead of
    // everything that reads the look.
    void applySteady(SceneParams& p) const;

private:
    // Channel `channel` of out `i`: a hop before the last, and at the last.
    std::pair<float, float> hops(int i, int channel) const;

    Setup setup_;
    std::unique_ptr<NodeRunner> runner_;
    std::array<float, kMaxOuts> before_{};  // the outs a hop before the runner's
    std::vector<float> setsBefore_;  // the same of the outs that take a set, side by side
    float gainBefore_ = 1.0f;
    float gain_ = 1.0f;
    std::int64_t position_ = 0;
    std::int64_t length_ = 0;
    float part_ = 1.0f;  // of the way from the hop before to the last one
    std::uint32_t seed_ = 0;
    bool heard_ = false;
    float heardFor_ = 0.0f;
    bool sectionChangeOwed_ = false;
};

}  // namespace geode::viz::nodes
