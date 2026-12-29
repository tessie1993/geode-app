#pragma once
#include <algorithm>
#include <array>
#include <cassert>
#include <cstddef>
#include <span>
#include <vector>

#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// One operator with its wires on: where each input is read from, and the channels it writes, which hold until its next
// step. So a wire from an operator that runs later in the hop carries the hop before's value.
template <class Op>
class Wired {
public:
    using Sources = std::array<std::span<const float>, Op::kInputs>;

    // Makes the outputs, so another operator can be wired to them. The widths of the inputs say how wide they are, so
    // an operator that feeds this one on the same hop is made first; one that feeds it a hop later may be wired after.
    void make(const Format& format, const std::array<int, Op::kInputs>& widths) {
        std::array<int, Op::kOutputs> made{};
        [[maybe_unused]] const bool fits = op_.configure(format, {}, widths, made);
        assert(fits);
        size_t total = 0;
        for (const int width : made) total += static_cast<size_t>(width);
        channels_.assign(total, 0.0f);
        size_t from = 0;
        for (size_t o = 0; o < made.size(); o++) {
            out_[o] = std::span<float>(channels_).subspan(from, static_cast<size_t>(made[o]));
            from += static_cast<size_t>(made[o]);
        }
    }
    void wire(const Sources& sources) { in_ = sources; }

    void step(const Hop& hop) { op_.step(hop, in_, out_); }
    void reset() {
        op_.reset();
        std::fill(channels_.begin(), channels_.end(), 0.0f);
    }

    std::span<float> out(typename Op::Output port) { return out_[port]; }
    std::span<const float> out(typename Op::Output port) const { return out_[port]; }
    // One channel of an output, as a wire of its own.
    std::span<const float> out(typename Op::Output port, int channel, int width = 1) const {
        return std::span<const float>(out_[port]).subspan(static_cast<size_t>(channel), static_cast<size_t>(width));
    }
    Op& op() { return op_; }
    const Op& op() const { return op_; }

private:
    Op op_;
    std::vector<float> channels_;
    Sources in_{};
    std::array<std::span<float>, Op::kOutputs> out_{};
};

}  // namespace geode::sound::ops
