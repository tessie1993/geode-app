#pragma once
#include <cmath>

#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Drums.hpp"
#include "sound/ops/Ports.hpp"

// Absolute loudness and the drive. The meter's readings join the frame, and the texture (onset and hit density, the
// beat) makes the drive: how MUCH the music is, from fixed scales only. A closed gate is no drive and no density.
//
//   input     width               what
//   meter     3 (Meter)           LufsMeter's momentary(), shortTerm() and trend(), each 0..1
//   hits      Drums::kHitWidth    this hop's kick and snare (0 none); the hat is not read
//   onset     1                   this hop's onset (0 none)
//   beatConf  1                   the beat tracker's confidence on this hop
//   flow      flow::kWidth        the hop's state (Ports.hpp); only kSilent is read
//
//   output    width               what
//   loudness  5 (Loudness)        the frame's fields of the same names
//   eased     1                   the drive before its clamp, which DrumHits and Attacks read one hop later
namespace geode::sound::ops {

class Drive final : public Operator {
public:
    enum Input { kMeter, kHits, kOnset, kBeatConf, kFlow, kInputs };
    enum Output { kLoudness, kEased, kOutputs };
    enum Meter { kMomentary, kShortTerm, kTrend, kMeterWidth };
    enum Loudness { kLoudnessM, kLoudnessS, kBusy, kDrive, kIntensity, kLoudnessWidth };

    bool configure(const Format&, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || !widthsAre(in, {kMeterWidth, Drums::kHitWidth, 1, 1, flow::kWidth})) return false;
        out[kLoudness] = kLoudnessWidth;
        out[kEased] = 1;
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outputs) override {
        const float dt = hop.seconds;
        const std::span<float> out = outputs[kLoudness];
        State& s = state_;
        const bool open = !on(in[kFlow][flow::kSilent]);
        out[kLoudnessM] = in[kMeter][kMomentary];
        out[kLoudnessS] = in[kMeter][kShortTerm];
        const float decay = std::exp(-dt / kRateTau);
        const float hits = (in[kHits][Drums::kKick] > 0.0f ? 1.0f : 0.0f) + (in[kHits][Drums::kSnare] > 0.0f ? 1.0f : 0.0f);
        // An onset counts by how clear it is (its strength is flux over twice the threshold: half is a bare pass, 1 a clear hit),
        // so the flutter of beating partials in a pad does not read as a busy passage.
        const float clear = clamp01((in[kOnset][0] - 0.5f) * 2.0f);
        s.onsetRate = s.onsetRate * decay + (open ? clear / kRateTau : 0.0f);
        s.hitRate = s.hitRate * decay + (open ? hits / kRateTau : 0.0f);
        out[kBusy] = clamp01(0.5f * clamp01(s.onsetRate / kBusyOnsetsPerSecond) + 0.25f * clamp01(s.hitRate / kBusyHitsPerSecond) +
                             0.25f * clamp01((in[kBeatConf][0] - 0.35f) / 0.5f));  // the tracker counts as locked above ~0.35
        const float raw = open ? out[kLoudnessS] * (kDriveBase + kDriveBusy * out[kBusy]) : 0.0f;
        s.drive = lag(s.drive, raw, kDriveRise, kDriveFall, dt);
        out[kDrive] = clamp01(s.drive);
        // How far the loudness has just risen (the meter's trend), eased: a build or a drop reads as more than the
        // steady level, a fade as less. Intensity is the drive with that rise on top.
        s.rise = follow(s.rise, open ? in[kMeter][kTrend] : 0.0f, 1.0f, dt);
        out[kIntensity] = clamp01(0.75f * out[kDrive] + 0.25f * s.rise);
        outputs[kEased][0] = s.drive;
    }

private:
    // Onset density: 8 note starts a second is "busy" (1.0). Kicks and snares: 4 a second.
    static constexpr float kBusyOnsetsPerSecond = 8.0f;
    static constexpr float kBusyHitsPerSecond = 4.0f;
    static constexpr float kRateTau = policy::kBusyRate.decay;
    // drive = loudnessS * (kDriveBase + kDriveBusy * busy), eased: 0.5 s up, 1.5 s down.
    static constexpr float kDriveBase = 0.35f;
    static constexpr float kDriveBusy = 0.65f;
    static constexpr float kDriveRise = policy::kDrive.attack;
    static constexpr float kDriveFall = policy::kDrive.release;

    // Everything reset() clears.
    struct State {
        float drive = 0.0f;      // the eased magnitude of the music (SoundFrame.h)
        float rise = 0.0f;       // momentary loudness over the short-term one, eased
        float onsetRate = 0.0f;  // onsets per second over ~2 s
        float hitRate = 0.0f;    // kicks and snares per second over ~2 s
    };
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kDriveType{
    "drive", Drive::kInputs, Drive::kInputs, "meter|hits|onset|beatConf|flow", "loudness|eased", {}, net::make<Drive>, nullptr, nullptr,
    "loudnessM|loudnessS|busy|drive|intensity;eased"};

}  // namespace geode::sound::ops
