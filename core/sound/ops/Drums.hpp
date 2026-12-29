#pragma once
#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstdlib>

#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

// Kick, snare and hat: the filter bank's punches made into hits, their envelopes, and every second, fourth ... hit.
//
//   input     width            what
//   slices    slice::kWidth    the filter bank's level per band this hop
//   punch     slice::kWidth    each band's highest punch this hop, 0 when it held none
//   punchAge  slice::kWidth    samples from that punch to the hop's end. Matters only for a band whose punch is over 0,
//                              so it is always within the hop and exact in a float
//   flow      flow::kWidth     the hop's state (Ports.hpp)
//   tuning    kTuningWidth     drum and drumDecay are read
//   drive     1                the PREVIOUS hop's eased drive, unclamped (Drive's `eased`); 0 on the first hop
//   silence   1                the PREVIOUS hop's silence event (Events' `silence`); 0 on the first hop. The counts
//                              start over after it
//
//   output    width            what
//   hits      3 (Hit)          this hop's strength, 0 when nothing fired
//   env       3 (Env)          their envelopes
//   counted   6 (Counted)      the hit's strength on every 2nd, 4th, 8th and 16th kick, and every 2nd and 4th snare
namespace geode::sound::ops {

class Drums final : public Operator {
public:
    enum Input { kSlices, kPunch, kPunchAge, kFlow, kTuning, kDrive, kSilence, kInputs };
    enum Output { kHits, kEnv, kCounted, kOutputs };
    enum Hit { kKick, kSnare, kHat, kHitWidth };
    enum Env { kKickEnv, kSnareEnv, kHatEnv, kEnvWidth };
    enum Counted { kKick2, kKick4, kKick8, kKick16, kSnare2, kSnare4, kCountedWidth };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || !(format.rate > 0.0f) || format.hop <= 0) return false;
        if (!widthsAre(in, {slice::kWidth, slice::kWidth, slice::kWidth, flow::kWidth, kTuningWidth, 1, 1})) return false;
        near_ = static_cast<int64_t>(0.025f * format.rate);
        out[kHits] = kHitWidth;
        out[kEnv] = kEnvWidth;
        out[kCounted] = kCountedWidth;
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outputs) override {
        static constexpr float kAttack = policy::kDrumEnvelope.attack;
        // Short enough for metal and drum & bass double kicks (~85 ms) and trap hat rolls (~40 ms); the
        // trigger's hysteresis (re-arm below half the threshold) is what separates hits, not this.
        static constexpr std::array<float, 3> kRefractory = {0.05f, 0.05f, 0.03f};
        const float dt = hop.seconds;
        const std::span<const float> slices = in[kSlices];
        const std::span<const float> tuningDrum = in[kTuning].subspan(GEODE_SOUND_TUNING_DRUM, 3);
        const std::span<const float> tuningDrumDecay = in[kTuning].subspan(GEODE_SOUND_TUNING_DRUM_DECAY, 3);
        const bool silent = on(in[kFlow][flow::kSilent]);
        const std::span<float> counted = outputs[kCounted];
        State& s = state_;
        if (on(in[kSilence][0])) {
            s.kickCount = 0;
            s.snareCount = 0;
        }
        // Punch, measured per sample in the filter bank: each drum band's level over its own mean, over its
        // own recent past (150 ms), so a held bass note is quiet and the front of a kick is loud. A band only
        // counts while it holds more than another band's leakage, measured against the whole mix (which the
        // bass dominates). The 4-pole skirts fall 24 dB an octave: kick and snare body sit an octave or two
        // from the bass, where its leakage reaches -30 dB, while the noise and hat bands sit five or more
        // away, where it is below -100. So -30 dB for those two and -50 for the top two, which a dark,
        // bass-heavy master's hats still clear.
        static constexpr std::array<float, 4> kLeakage = {0.0316f, 0.0316f, 0.00316f, 0.00316f};
        const float total = slices[slice::kAll];
        std::array<float, 4> punch{};
        for (size_t i = 0; i < 4; i++) {
            const size_t band = slice::kKick + i;
            const float floor = std::max(kBandFloorAbs, kLeakage[i] * total);
            punch[i] = slices[band] > floor ? in[kPunch][band] : 0.0f;
        }
        // A snare is body and noise at once: it needs both to jump, which a kick's harmonics or a sung
        // syllable alone do not. A kick's own click jumps both too, so noise within 25 ms of a stronger kick
        // punch is the kick's. Timed in samples, not frames, so it means the same at any frame rate.
        std::array<float, 3> drumPunch = {punch[0], std::min(punch[1], punch[2]), punch[3]};
        if (punch[0] > 0.5f * tuningDrum[0]) {
            s.kickPeakAt = punchAt(hop, in, slice::kKick);
            s.kickPeakPunch = punch[0];
        }
        if (s.kickPeakAt >= 0 && std::llabs(punchAt(hop, in, slice::kSnareNoise) - s.kickPeakAt) < near_ &&
            punch[2] <= s.kickPeakPunch) {
            drumPunch[1] = 0.0f;
        }
        std::array<float, 3> hit{};
        // Detection stays relative (a punch over its own recent past); what a hit is worth is absolute: none in
        // the near-silence below kHitFloorLufs, and its strength scales with the drive of the music playing.
        const bool allowed = on(in[kFlow][flow::kAllowed]);
        const float strength = hitWorth(in[kDrive][0]);
        for (size_t d = 0; d < 3; d++) {
            hit[d] = silent ? 0.0f
                            : s.drumTrigger[d].step(drumPunch[d], std::max(0.1f, tuningDrum[d]), kRefractory[d], dt);
            hit[d] = allowed ? hit[d] * strength : 0.0f;
            outputs[kHits][d] = hit[d];
            outputs[kEnv][d] = s.envelope[d].step(hit[d], kAttack, std::max(0.01f, tuningDrumDecay[d]), dt);
        }
        std::fill(counted.begin(), counted.end(), 0.0f);
        if (hit[0] > 0.0f) {
            s.kickCount++;
            if (s.kickCount % 2 == 0) counted[kKick2] = hit[0];
            if (s.kickCount % 4 == 0) counted[kKick4] = hit[0];
            if (s.kickCount % 8 == 0) counted[kKick8] = hit[0];
            if (s.kickCount % 16 == 0) counted[kKick16] = hit[0];
        }
        if (hit[1] > 0.0f) {
            s.snareCount++;
            if (s.snareCount % 2 == 0) counted[kSnare2] = hit[1];
            if (s.snareCount % 4 == 0) counted[kSnare4] = hit[1];
        }
    }

private:
    // A band quieter than this holds nothing worth measuring. Absolute (about -74 dBFS), like everything that
    // says how loud the music is: a floor that followed the track's own peak made a quiet ambient master as
    // "loud" as a mastered one to every detector below it.
    static constexpr float kBandFloorAbs = 2e-4f;

    // Everything reset() clears.
    struct State {
        std::array<Trigger, 3> drumTrigger;
        int64_t kickPeakAt = -1;  // the last strong kick-band punch, in samples, and how strong
        float kickPeakPunch = 0.0f;
        std::array<Envelope, 3> envelope;  // kick, snare, hat
        uint32_t kickCount = 0;
        uint32_t snareCount = 0;
    };

    // When a band's punch was, on the hop's own count of samples.
    static int64_t punchAt(const Hop& hop, In in, slice::Channel band) {
        return hop.position - static_cast<int64_t>(in[kPunchAge][band]);
    }

    int64_t near_ = 0;
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kDrumsType{
    "drums", Drums::kInputs, Drums::kInputs, "slices|punch|punchAge|flow|tuning|drive|silence", "hits|envelopes|counted", {}, net::make<Drums>, nullptr, nullptr,
    "kick|snare|hat;kickEnv|snareEnv|hatEnv;kick2|kick4|kick8|kick16|snare2|snare4"};

}  // namespace geode::sound::ops
