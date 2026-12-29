#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <vector>

#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/Tuning.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/DrumOnsets.hpp"
#include "sound/ops/Ports.hpp"

// Kick, snare and hat as the frame carries them: DrumOnsets' hits, made worth what the music is, with their envelopes
// and every second, fourth ... hit.
//
// Why both ears for the kick. In the spectrum a bass note that starts looks like a kick: both light 40-120 Hz. So a
// kick has to show one thing more, either of two:
//   a click, the beater's 4-10 kHz; every acoustic kick has it, many electronic ones have none;
//   or a punch in the filter bank's kick band, sharp enough to be a kick there by itself; an electronic kick has a
//   large one, a bass note only when it is plucked hard, and such a line still makes false kicks.
// Asking for the click alone lost every electronic kick; asking for neither made kicks of a synth bass line.
//
//   input    width            what
//   mag      n / 2 + 1        the short spectrum
//   punch    slice::kWidth    each band's highest punch this hop; only the kick band's is read
//   flow     flow::kWidth     the hop's state (Ports.hpp)
//   tuning   kTuningWidth     drum (the punch a hit must reach; the onset thresholds move with it) and drumDecay
//   drive    1                the PREVIOUS hop's eased drive, unclamped (Drive's `eased`); 0 on the first hop
//   silence  1                the PREVIOUS hop's silence event (Events' `silence`); 0 on the first hop. The counts
//                             start over after it
//
//   output   width            what
//   hits     drums::kWidth    this hop's strength, 0 when nothing fired. A hop after the hit: how hard it was is not in
//                             its first
//   env      3 (Env)          their envelopes
//   counted  6 (Counted)      the hit's strength on every 2nd, 4th, 8th and 16th kick, and every 2nd and 4th snare
namespace geode::sound::ops {

class DrumHits final : public Operator {
public:
    enum Input { kMag, kPunch, kFlow, kTuning, kDrive, kSilence, kInputs };
    enum Output { kHits, kEnv, kCounted, kOutputs };
    enum Env { kKickEnv, kSnareEnv, kHatEnv, kEnvWidth };
    enum Counted { kKick2, kKick4, kKick8, kKick16, kSnare2, kSnare4, kCountedWidth };

    // The rise in DrumOnsets' click band that is a beater's.
    static constexpr float kClick = 0.2f;
    // How far back from a kick's report its click and its punch are looked for: the attack and the wait after it.
    static constexpr float kAttackSeconds = 0.043f;

    // After a stall: the window filling with sound again, and an onset's lag and wait. Longer where the window is
    // (stall_): at 8 kHz it holds a quarter of a second.
    static constexpr float kStallSeconds = 0.085f;

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || in.size() != kInputs || !spectrumFits(format, in[kMag])) return false;
        if (!widthsAre(in, {in[kMag], slice::kWidth, flow::kWidth, kTuningWidth, 1, 1})) return false;
        const SpectrumSpec spec = spectrumOf(format, in[kMag]);
        onsets_.configure(spec);
        stall_ = std::max(kStallSeconds, static_cast<float>(spec.size) / spec.rate + DrumOnsets::kLagSeconds + DrumOnsets::kMeasureSeconds);
        recent_.assign(static_cast<size_t>(std::max(1L, std::lround(kAttackSeconds / spec.dt))), {});
        out[kHits] = drums::kWidth;
        out[kEnv] = kEnvWidth;
        out[kCounted] = kCountedWidth;
        reset();
        return true;
    }

    void reset() override {
        onsets_.reset();
        std::fill(recent_.begin(), recent_.end(), Attack{});
        state_ = {};
    }

    // Another song on the same stream: its level is its own, or a quiet song after a loud one would have no drums.
    void newSong() { onsets_.newSong(); }

    void step(const Hop& hop, In in, Out outputs) override {
        static constexpr float kAttack = policy::kDrumEnvelope.attack;
        const float dt = hop.seconds;
        const std::span<const float> drum = in[kTuning].subspan(GEODE_SOUND_TUNING_DRUM, 3);
        const std::span<const float> decay = in[kTuning].subspan(GEODE_SOUND_TUNING_DRUM_DECAY, 3);
        const bool silent = on(in[kFlow][flow::kSilent]);
        const std::span<float> counted = outputs[kCounted];
        State& s = state_;
        if (on(in[kSilence][0])) {
            s.kickCount = 0;
            s.snareCount = 0;
        }
        if (on(in[kFlow][flow::kNewSong])) newSong();
        // A stall's zeros and the sound's return are both edges no drum made: nothing fires until the hops an onset
        // is judged by are all of the sound again.
        s.sinceStall = on(in[kFlow][flow::kStarved]) ? 0.0f : std::min(DrumOnsets::kLongAgo, s.sinceStall + dt);
        std::array<float, 3> scale{};
        for (size_t d = 0; d < 3; d++) {
            // The root, as an onset's range is narrower than a punch's: at the setting's ends (0.1 and 3) in proportion,
            // no kick would be heard, or everything would be a snare.
            scale[d] = std::sqrt(std::max(0.1f, drum[d]) / tuning::slots()[GEODE_SOUND_TUNING_DRUM + d].def);
        }
        onsets_.setThresholdScale(scale);
        DrumOnsets::Out heard;
        onsets_.step(in[kMag].data(), silent, heard);

        recent_[s.at] = {heard.click, silent ? 0.0f : in[kPunch][slice::kKick]};
        s.at = (s.at + 1) % recent_.size();
        float click = 0.0f;
        float punch = 0.0f;
        for (const Attack& a : recent_) {
            click = std::max(click, a.click);
            punch = std::max(punch, a.punch);
        }
        std::array<float, 3> hit = heard.hit;
        if (click <= kClick && punch <= std::max(0.1f, drum[0])) hit[drums::kKick] = 0.0f;

        // Detection is relative (a rise over what is usual here); what a hit is worth is absolute: none in the
        // near-silence below kHitFloorLufs, and its strength scales with the drive of the music playing.
        const bool allowed = on(in[kFlow][flow::kAllowed]) && s.sinceStall > stall_;
        const float worth = hitWorth(in[kDrive][0]);
        for (size_t d = 0; d < 3; d++) {
            // The root keeps the order and lifts the middle, where the usual hit is: without it the drums would move
            // the picture much less than its reactions were tuned for.
            hit[d] = allowed ? std::sqrt(hit[d]) * worth : 0.0f;
            outputs[kHits][d] = hit[d];
            outputs[kEnv][d] = s.envelope[d].step(hit[d], kAttack, std::max(0.01f, decay[d]), dt);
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
    struct Attack {
        float click = 0.0f;
        float punch = 0.0f;
    };
    // Everything reset() clears.
    struct State {
        std::array<Envelope, 3> envelope;  // kick, snare, hat
        uint32_t kickCount = 0;
        uint32_t snareCount = 0;
        size_t at = 0;  // the oldest of recent_
        float sinceStall = DrumOnsets::kLongAgo;  // seconds
    };

    DrumOnsets onsets_;
    float stall_ = kStallSeconds;
    std::vector<Attack> recent_{Attack{}};  // the last kAttackSeconds of hops
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kDrumHitsType{
    "drumHits", DrumHits::kInputs, DrumHits::kInputs, "mag|punch|flow|tuning|drive|silence", "hits|envelopes|counted", {}, net::make<DrumHits>, nullptr, nullptr,
    "kick|snare|hat;kickEnv|snareEnv|hatEnv;kick2|kick4|kick8|kick16|snare2|snare4"};

}  // namespace geode::sound::ops
