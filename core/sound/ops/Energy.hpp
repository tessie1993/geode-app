#pragma once
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// Where the energy is heading: the last moment's against the last while's.
//
//   port         width       meaning
//   in  rms      1           the window's RMS
//   out energy   Channel     energyTrend 0..1 (0.5 = steady); energyShort and energyLong, the mean square over
//                            0.4 s and 8 s, as they are
class Energy final : public Operator {
public:
    enum Input { kRms, kInputs };
    enum Output { kEnergy, kOutputs };
    enum Channel { kEnergyTrend, kEnergyShort, kEnergyLong, kWidth };

    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || !widthsAre(in, {1})) return false;
        out[kEnergy] = kWidth;
        reset();
        return true;
    }

    void reset() override {
        energyShort_ = 0.0f;
        energyLong_ = 0.0f;
    }

    void step(const Hop& hop, In in, Out outs) override {
        const float dt = hop.seconds;
        const float rms = in[kRms][0];
        const float energy = rms * rms;
        energyShort_ = follow(energyShort_, energy, 0.4f, dt);
        energyLong_ = follow(energyLong_, energy, 8.0f, dt);
        const float trend = energyLong_ > 1e-12f ? energyShort_ / energyLong_ : 1.0f;
        outs[kEnergy][kEnergyTrend] = clamp01(0.5f * trend);
        outs[kEnergy][kEnergyShort] = energyShort_;
        outs[kEnergy][kEnergyLong] = energyLong_;
    }

private:
    float energyShort_ = 0.0f;
    float energyLong_ = 0.0f;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kEnergyType{
    "energy", Energy::kInputs, Energy::kInputs, "rms", "energy", {}, net::make<Energy>, nullptr, nullptr,
    "energyTrend|energyShort|energyLong"};

}  // namespace geode::sound::ops
