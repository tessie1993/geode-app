#pragma once
#include <array>
#include <span>
#include <string_view>

#include "sound/network/Registry.hpp"

// Where the sound engine's own work enters: what its front end has made of the samples before any operator runs (the
// spectra, the filter bank's levels, the gate, the tuning: core/sound/ops/Ports.hpp).
namespace geode::sound::net {

// One set of channels the caller keeps, under the name kEngine's output has. The network reads it where it lies, at every
// step, so the memory must stay in place, and as wide, for as long as the network runs. Its values must be finite: the
// network replaces what is no number in its own memory only.
struct Given {
    std::string_view name;
    std::span<const float> values;
};

// Copies nothing: its wires are the caller's own memory.
class Engine final : public Operator {
public:
    static constexpr int kOutputs = 13;

    // Before configure(). An output nobody gives carries nothing, and nothing may read it.
    void give(std::span<const Given> given);
    std::span<const float> wire(int output) const { return wires_[static_cast<size_t>(output)]; }

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override;
    void step(const Hop&, std::span<const std::span<const float>>, std::span<const std::span<float>>) override {}
    void reset() override {}

private:
    std::array<std::span<const float>, kOutputs> wires_{};
};

extern const OperatorType kEngine;

}  // namespace geode::sound::net
