#pragma once
#include <algorithm>
#include <cmath>

#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

// The moments of the whole mix: the hard cut, note starts, silence and the return from it, the surge, and how far the
// music is present at all.
//
//   input    width                what
//   rawVol   1                    the mean of the bass, mid and treble ratios before their soft limit
//   flux     1                    the frame's flux, 1.0 typical
//   rms      1                    the window's RMS, linear
//   energy   2                    the mean square followed over 0.4 s (energyShort) and over 8 s (energyLong)
//   flow     flow::kWidth         the hop's state (Ports.hpp)
//   tuning   kTuningWidth         hardCutLevel, hardCutHalfLife, onsetThreshold and silenceDb are read
//
//   output   width                what
//   events   7 (Event)            the frame's fields of the same names; hardCut, onset, silence, returned and surge
//                                 are one-hop triggers, 0 on every other hop
//   held     1                    1 while the engine counts as silent after this hop (SoundEngine::silent())
namespace geode::sound::ops {

class Events final : public Operator {
public:
    enum Input { kRawVol, kFlux, kRms, kEnergy, kFlow, kTuning, kInputs };
    enum Output { kEvents, kHeld, kOutputs };
    enum Energy { kEnergyShort, kEnergyLong, kEnergyWidth };
    enum Event { kHardCut, kOnset, kOnsetEnv, kSilence, kReturned, kSurge, kPresence, kEventWidth };

    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || !widthsAre(in, {1, 1, 1, kEnergyWidth, flow::kWidth, kTuningWidth})) return false;
        out[kEvents] = kEventWidth;
        out[kHeld] = 1;
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outputs) override {
        const float dt = hop.seconds;
        const std::span<const float> t = in[kTuning];
        const std::span<float> out = outputs[kEvents];
        const float flux = in[kFlux][0];
        const float rms = in[kRms][0];
        const float energyShort = in[kEnergy][kEnergyShort];
        const float energyLong = in[kEnergy][kEnergyLong];
        const bool warm = on(in[kFlow][flow::kWarm]);
        State& s = state_;
        std::fill(out.begin(), out.end(), 0.0f);

        const float silenceOn = std::pow(10.0f, t[GEODE_SOUND_TUNING_SILENCE_DB] / 20.0f);
        // The hard cut reads the unbounded ratios (Σ imm_rel > 3·T). `vol` is soft-limited below 4, and
        // the threshold starts at 5 and doubles on each cut, so on `vol` no cut could fire until it had relaxed
        // for 40–65 s: a slow timer instead of "an even bigger moment".
        const float rawVol = in[kRawVol][0];
        const bool allowed = on(in[kFlow][flow::kAllowed]);
        out[kHardCut] = warm || s.silent || !allowed ? 0.0f
                                                     : s.hardCut.step(rawVol, t[GEODE_SOUND_TUNING_HARD_CUT_LEVEL],
                                                                      t[GEODE_SOUND_TUNING_HARD_CUT_HALF_LIFE], dt);
        const float onset = s.onset.step(flux, std::max(1.1f, t[GEODE_SOUND_TUNING_ONSET_THRESHOLD]), 0.06f, dt);
        out[kOnset] = allowed ? onset : 0.0f;
        out[kOnsetEnv] = s.envelope.step(out[kOnset], policy::kOnsetEnvelope.attack, policy::kOnsetEnvelope.decay, dt);

        if (!s.silent) {
            s.belowSeconds = rms < silenceOn ? s.belowSeconds + dt : 0.0f;
            if (s.belowSeconds >= kSilenceHold) {
                s.silent = true;
                s.silentSeconds = s.belowSeconds;
                out[kSilence] = 1.0f;  // DrumHits starts its counts over on the next hop
            }
        } else {
            s.silentSeconds += dt;
            if (rms > 2.0f * silenceOn) {
                s.silent = false;
                s.belowSeconds = 0.0f;
                if (s.silentSeconds >= kReturnAfter) out[kReturned] = 1.0f;
            }
        }

        // Surge: the short loudness jumps well past the long one, having been well under it within the last
        // four seconds. Coming back from silence is `returned`, not a surge.
        const float ratio = energyLong > 1e-12f ? energyShort / energyLong : 1.0f;
        s.quietMemory = ratio < 0.75f ? 4.0f : std::max(0.0f, s.quietMemory - dt);
        if (out[kReturned] > 0.0f) {
            s.surgeArmed = false;
            s.quietMemory = 0.0f;
        }
        if (!s.surgeArmed && ratio < 1.1f) s.surgeArmed = true;
        if (s.surgeArmed && !s.silent && s.quietMemory > 0.0f && ratio > 1.6f) {
            out[kSurge] = std::clamp(0.5f * ratio, 0.05f, 1.0f);
            s.surgeArmed = false;
            s.quietMemory = 0.0f;
        }
        s.presenceFade = follow(s.presenceFade, rms > silenceOn ? 1.0f : 0.0f, 0.7f, dt);
        out[kPresence] = s.presenceFade;
        outputs[kHeld][0] = s.silent ? 1.0f : 0.0f;
    }

private:
    static constexpr float kSilenceHold = 0.5f;
    static constexpr float kReturnAfter = 1.0f;

    // Everything reset() clears.
    struct State {
        HardCut hardCut;
        Trigger onset;
        Envelope envelope;
        bool silent = false;
        float belowSeconds = 0.0f;
        float silentSeconds = 0.0f;
        bool surgeArmed = true;
        float quietMemory = 0.0f;
        float presenceFade = 0.0f;
    };
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kEventsType{
    "events", Events::kInputs, Events::kInputs, "rawVol|flux|rms|energy|flow|tuning", "events|silent", {}, net::make<Events>, nullptr, nullptr,
    "hardCut|onset|onsetEnv|silence|returned|surge|presence;silent"};

}  // namespace geode::sound::ops
