#pragma once
#include <array>
#include <cstddef>
#include <cstdint>

#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Drums.hpp"
#include "sound/ops/Ports.hpp"

// What moves on with each hit and each note: two clocks that step once an event, two toggles and two random numbers,
// all eased.
//
//   input       width               what
//   hits        Drums::kHitWidth    this hop's kick and snare (0 none); the hat is not read
//   noteChange  1                   this hop's note change (0 none)
//   tuning      kTuningWidth        speed is read: how far a clock moves on an event
//
//   output      width               what
//   clocks      6 (Clock)           the frame's fields of the same names
namespace geode::sound::ops {

class Clocks final : public Operator {
public:
    enum Input { kHits, kNoteChange, kTuning, kInputs };
    enum Output { kClocks, kOutputs };
    enum Clock { kHitTime, kNoteTime, kKickToggle, kSnareToggle, kKickRandom, kNoteRandom, kClockWidth };

    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || !widthsAre(in, {Drums::kHitWidth, 1, kTuningWidth})) return false;
        out[kClocks] = kClockWidth;
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outputs) override {
        const float dt = hop.seconds;
        const float kick = in[kHits][Drums::kKick];
        const float snare = in[kHits][Drums::kSnare];
        const float noteChange = in[kNoteChange][0];
        const float speed = in[kTuning][GEODE_SOUND_TUNING_SPEED];
        const std::span<float> out = outputs[kClocks];
        State& s = state_;

        // One random sequence for both: the kick draws first, then the note.
        if (kick > 0.0f) {
            s.easedTarget[0] = 1.0f - s.easedTarget[0];
            s.easedTarget[2] = nextRandom();
        }
        if (snare > 0.0f) s.easedTarget[1] = 1.0f - s.easedTarget[1];
        if (noteChange > 0.0f) s.easedTarget[3] = nextRandom();

        if (kick > 0.0f || snare > 0.0f) s.hitCount += speed;
        if (noteChange > 0.0f) s.noteCount += speed;
        s.hitTime = follow(s.hitTime, s.hitCount, 0.05f, dt);
        s.noteTime = follow(s.noteTime, s.noteCount, 0.05f, dt);
        // Wrap the count and the clock together so the clock never runs backwards across the seam.
        if (s.hitCount >= kCountWrap && s.hitTime >= kCountWrap) {
            s.hitCount -= kCountWrap;
            s.hitTime -= kCountWrap;
        }
        if (s.noteCount >= kCountWrap && s.noteTime >= kCountWrap) {
            s.noteCount -= kCountWrap;
            s.noteTime -= kCountWrap;
        }
        out[kHitTime] = s.hitTime;
        out[kNoteTime] = s.noteTime;
        for (size_t i = 0; i < 4; i++) s.eased[i] = follow(s.eased[i], s.easedTarget[i], kEase, dt);
        out[kKickToggle] = s.eased[0];
        out[kSnareToggle] = s.eased[1];
        out[kKickRandom] = s.eased[2];
        out[kNoteRandom] = s.eased[3];
    }

private:
    static constexpr float kCountWrap = 4096.0f;
    static constexpr float kEase = policy::kEased.attack;

    // Everything reset() clears.
    struct State {
        std::array<float, 4> easedTarget{};  // kick toggle, snare toggle, kick random, note random
        std::array<float, 4> eased{};
        uint32_t random = 0x9E3779B9u;
        float hitCount = 0.0f;  // whole hits so far; the eased clock chases it
        float hitTime = 0.0f;
        float noteCount = 0.0f;
        float noteTime = 0.0f;
    };

    float nextRandom() {
        state_.random = state_.random * 1664525u + 1013904223u;
        return static_cast<float>(state_.random >> 8) / 16777216.0f;
    }

    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kClocksType{
    "clocks", Clocks::kInputs, Clocks::kInputs, "hits|noteChange|tuning", "clocks", {}, net::make<Clocks>, nullptr, nullptr,
    "hitTime|noteTime|kickToggle|snareToggle|kickRandom|noteRandom"};

}  // namespace geode::sound::ops
