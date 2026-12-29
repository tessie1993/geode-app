#pragma once
#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

// The transient detector (sound/Transient) has run on every sample of this hop (the front end); here its report joins
// the frame. It hears in relative terms (an attack over the sound just before it), so whether it counts is absolute,
// like a hit: none behind the gate or under the hit floor, and its strength scales with the drive.
//
//   input    width                what
//   report   2 (Report)           Transient::hop(): the attack's strength, 0 when nothing fired, and its sharpness
//   flow     flow::kWidth         the hop's state (Ports.hpp)
//   drive    1                    the PREVIOUS hop's eased drive, unclamped (Drive's `eased`); 0 on the first hop
//
//   output   width                what
//   attack   3 (Attack)           the frame's fields of the same names; transient is a one-hop trigger, the sharpness
//                                 holds the last heard attack's
namespace geode::sound::ops {

class Attacks final : public Operator {
public:
    enum Input { kReport, kFlow, kDrive, kInputs };
    enum Output { kAttack, kOutputs };
    enum Report { kStrength, kSharpness, kReportWidth };
    enum Attack { kTransient, kTransientSharpness, kTransientEnv, kAttackWidth };

    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || !widthsAre(in, {kReportWidth, flow::kWidth, 1})) return false;
        out[kAttack] = kAttackWidth;
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outputs) override {
        const std::span<const float> f = in[kFlow];
        const std::span<float> out = outputs[kAttack];
        State& s = state_;
        const bool allowed = !on(f[flow::kSilent]) && !on(f[flow::kStarved]) && on(f[flow::kAllowed]);
        const float worth = hitWorth(in[kDrive][0]);
        out[kTransient] = allowed ? in[kReport][kStrength] * worth : 0.0f;
        if (out[kTransient] > 0.0f) s.transientSharpness = in[kReport][kSharpness];
        out[kTransientSharpness] = s.transientSharpness;
        out[kTransientEnv] =
            s.transientEnv.step(out[kTransient], policy::kOnsetEnvelope.attack, policy::kOnsetEnvelope.decay, hop.seconds);
    }

private:
    // Everything reset() clears.
    struct State {
        Envelope transientEnv;
        float transientSharpness = 0.0f;  // the last heard attack's, held
    };
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kAttacksType{
    "attacks", Attacks::kInputs, Attacks::kInputs, "report|flow|drive", "attack", {}, net::make<Attacks>, nullptr, nullptr,
    "transient|transientSharpness|transientEnv"};

}  // namespace geode::sound::ops
