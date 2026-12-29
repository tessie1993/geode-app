#pragma once
#include <array>
#include <cstdint>
#include <memory>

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
// One thread. set() allocates; nothing else does.
class GraphPlayer {
public:
    // Null takes the graph away. A new graph starts at rest.
    void set(std::shared_ptr<const Program> program);
    bool loaded() const { return program_ != nullptr; }
    const Program* program() const { return program_.get(); }
    const NodeRunner* runner() const { return runner_.get(); }

    // The play's seed (the director's), before its hops: another one is another play, and the graph starts at rest.
    void play(std::uint32_t seed);
    // At rest, until the next hop: a seek, a new source.
    void restart();
    // The player named a track boundary, which no hop carries: the next hop hears sectionChange at full strength.
    void oweSectionChange() { sectionChangeOwed_ = loaded(); }

    // One hop: `position` is the sample it ended on and `length` how many samples it is, in the caller's count.
    void hop(const GeodeSoundFrame& frame, const HopTime& time, std::int64_t position, std::int64_t length);
    // The sample the drawn frame is at.
    void at(std::int64_t position);

    // An out's value where the frame is, by its place in Program::outs; 0 before the first hop.
    float out(int i) const;
    // Adds or multiplies each out into its param, held to the param's range, scaled as a reaction route is: by
    // reactAmount, the music's drive (sound/DriveGain) and `amount`. Ahead of safety::apply.
    void apply(SceneParams& p, float amount = 1.0f) const;

private:
    std::shared_ptr<const Program> program_;
    std::unique_ptr<NodeRunner> runner_;
    std::array<float, kMaxOuts> before_{};  // the outs a hop before the runner's
    float gainBefore_ = 1.0f;
    float gain_ = 1.0f;
    std::int64_t position_ = 0;
    std::int64_t length_ = 0;
    float part_ = 1.0f;  // of the way from the hop before to the last one
    std::uint32_t seed_ = 0;
    bool heard_ = false;
    bool sectionChangeOwed_ = false;
};

}  // namespace geode::viz::nodes
