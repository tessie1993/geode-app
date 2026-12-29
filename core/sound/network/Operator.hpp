#pragma once
#include <cstdint>
#include <span>

// One operator of the channel network (docs/sound-nodes.md). A wire carries a set of channels, one value each per
// analysis hop: 1 for a level, 12 for a chroma, 1025 for a whole spectrum.
namespace geode::sound::net {

struct Format {
    float rate = 0.0f;  // samples a second
    int hop = 0;        // samples from one step to the next
};

struct Hop {
    std::int64_t position = 0;  // the sample the hop ended on, in the caller's count
    float seconds = 0.0f;       // since the hop before
};

class Operator {
public:
    virtual ~Operator() = default;

    // Before the first step and again when the format or a width changes; the only call that may allocate. `in` is how
    // many channels each input carries. Writes how many each output will carry. False when it cannot run on these.
    virtual bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) = 0;
    // Once a hop, in order. No allocation, lock or logging. Every output channel is written, and finite.
    virtual void step(const Hop& hop, std::span<const std::span<const float>> in, std::span<const std::span<float>> out) = 0;
    // As after configure: a seek, a new play.
    virtual void reset() = 0;
};

}  // namespace geode::sound::net
