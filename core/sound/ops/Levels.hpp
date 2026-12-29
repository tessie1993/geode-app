#pragma once
#include <algorithm>
#include <array>
#include <cmath>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// The levels: how loud each band is against its own running mean, the shaped layer over the filter bank, the
// absolute loudness, and the Band EQ.
//
//   port         width       meaning
//   in  tilted   n/2 + 1     the tilted spectrum
//   in  mag      n/2 + 1     the untilted one
//   in  slices   slice::     the filter bank's level per band this hop
//   in  flow     flow::      the hop's state
//   in  tuning   kTuningWidth
//   in  rms      1           the window's RMS
//   out levels   Level       the relative levels, 1 = typical for this song
//   out shaped   Shaped      0..1 levels and presences, the band clocks (seconds), the absolute loudness
//   out eq       16          each EQ band as a relative level
//   out eqSum    16          and its summed magnitude, as it is
//   out rawVol   1           the mean of bass, mid and treble before the soft limit, unbounded: the hard cut's
class Levels final : public Operator {
public:
    enum Input { kTilted, kMag, kSlices, kFlow, kTuning, kRms, kInputs };
    enum Output { kLevels, kShaped, kEq, kEqSum, kRawVol, kOutputs };
    enum Level {
        kBass, kMid, kTreble, kVol, kBassAtt, kMidAtt, kTrebleAtt, kVolAtt, kSub, kSubAtt, kMidHigh, kMidHighAtt,
        kLevelWidth
    };
    enum Shaped {
        kLow, kMiddle, kHigh, kBassPresence, kMidPresence, kTreblePresence, kBassTime, kMidTime, kTrebleTime,
        kCurvedTime, kLoudness, kLevel, kShapedWidth
    };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kTilted];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, width, slice::kWidth, flow::kWidth, kTuningWidth, 1})) return false;
        out[kLevels] = kLevelWidth;
        out[kShaped] = kShapedWidth;
        out[kEq] = GEODE_SOUND_EQ_BANDS;
        out[kEqSum] = GEODE_SOUND_EQ_BANDS;
        out[kRawVol] = 1;
        const SpectrumSpec spec = spectrumOf(format, width);
        bandBins_ = {bins(spec, 20, 250), bins(spec, 250, 4000), bins(spec, 4000, 16000), bins(spec, 20, 60), bins(spec, 2000, 6000)};
        for (int i = 0; i < GEODE_SOUND_EQ_BANDS; i++) {
            const float lo = i == 0 ? 20.0f : std::sqrt(kEqCentres[i - 1] * kEqCentres[i]);
            const float hi = i == GEODE_SOUND_EQ_BANDS - 1 ? 0.5f * spec.rate : std::sqrt(kEqCentres[i] * kEqCentres[i + 1]);
            eqBins_[i] = bins(spec, lo, hi);
        }
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outs) override {
        const float dt = hop.seconds;
        const bool warm = on(in[kFlow][flow::kWarm]);
        const bool silent = on(in[kFlow][flow::kSilent]);
        State& s = state_;
        const std::span<float> out = outs[kLevels];
        // The core: summed bands, each against its own running mean.
        for (int b = 0; b < kBands; b++) s.band[b].step(sum(in[kTilted], bandBins_[b]), dt, warm, silent);
        out[kBass] = s.band[kBassBand].ratio();
        out[kMid] = s.band[kMidBand].ratio();
        out[kTreble] = s.band[kTrebleBand].ratio();
        out[kVol] = (out[kBass] + out[kMid] + out[kTreble]) / 3.0f;
        out[kBassAtt] = s.band[kBassBand].attRatio();
        out[kMidAtt] = s.band[kMidBand].attRatio();
        out[kTrebleAtt] = s.band[kTrebleBand].attRatio();
        out[kVolAtt] = (out[kBassAtt] + out[kMidAtt] + out[kTrebleAtt]) / 3.0f;
        out[kSub] = s.band[kSubBand].ratio();
        out[kSubAtt] = s.band[kSubBand].attRatio();
        out[kMidHigh] = s.band[kMidHighBand].ratio();
        out[kMidHighAtt] = s.band[kMidHighBand].attRatio();
        // The hard cut reads the unbounded ratios (Σ imm_rel > 3·T): `vol` is soft-limited below 4.
        outs[kRawVol][0] = (s.band[kBassBand].rawRatio() + s.band[kMidBand].rawRatio() + s.band[kTrebleBand].rawRatio()) / 3.0f;

        // The shaped layer: the filter bank's slice levels, made relative the same way, then Lag
        // (attack/release), threshold, gain and offset into 0..1. Halving first puts "typical" (1.0) at 0.5
        // and a strong hit (2.0) at full scale.
        const std::span<const float> t = in[kTuning];
        const std::span<float> shaped = outs[kShaped];
        const float reactivity = t[GEODE_SOUND_TUNING_REACTIVITY];
        const float speed = t[GEODE_SOUND_TUNING_SPEED];
        const float bandFloor = kBandFloorAbs;
        for (int b = 0; b < 3; b++) {
            s.slice[b].step(in[kSlices][slice::kLow + b], dt, warm, silent, bandFloor);
            s.shaped[b] = lag(s.shaped[b], s.slice[b].ratio(), t[GEODE_SOUND_TUNING_ATTACK + b], t[GEODE_SOUND_TUNING_RELEASE + b], dt);
            const float att = s.band[b].attRatio();
            shaped[kLow + b] = clamp01(reactivity * t[GEODE_SOUND_TUNING_GAIN + b] * (0.5f * s.shaped[b] - t[GEODE_SOUND_TUNING_THRESHOLD + b]) +
                                       t[GEODE_SOUND_TUNING_OFFSET + b]);
            // Presence: the same band over ~3 s, deaf to single hits.
            s.presence[b] = follow(s.presence[b], att, 3.0f, dt);
            shaped[kBassPresence + b] = clamp01(0.5f * s.presence[b]);
            s.bandTime[b] = std::fmod(s.bandTime[b] + speed * dt * att, static_cast<double>(kTimeWrap));
            shaped[kBassTime + b] = static_cast<float>(s.bandTime[b]);
        }
        s.curvedTime = std::fmod(s.curvedTime + speed * dt * std::pow(out[kVolAtt], 2.5f), static_cast<double>(kTimeWrap));
        shaped[kCurvedTime] = static_cast<float>(s.curvedTime);

        // level: the whole mix's RMS in dBFS, -60 dB = 0 ... 0 dB = 1. Absolute: a pad at -30 dBFS reads 0.5
        // however long it plays, it is never stretched to fill 0..1 against its own peak.
        shaped[kLoudness] = clamp01(1.0f + 20.0f * std::log10(std::max(in[kRms][0], 1e-6f)) / 60.0f);
        shaped[kLevel] = shaped[kLoudness];

        for (int i = 0; i < GEODE_SOUND_EQ_BANDS; i++) {
            const float eqSum = sum(in[kMag], eqBins_[i]);
            outs[kEqSum][i] = eqSum;
            s.eq[i].step(eqSum, dt, warm, silent, bandFloor);
            outs[kEq][i] = s.eq[i].ratio();
        }
    }

private:
    // Bands that run through RelativeLevel, all on the tilted spectrum.
    enum Band { kBassBand, kMidBand, kTrebleBand, kSubBand, kMidHighBand, kBands };

    // A band quieter than this holds nothing worth measuring. Absolute (about -74 dBFS), like everything that
    // says how loud the music is: a floor that followed the track's own peak made a quiet ambient master as
    // "loud" as a mastered one to every detector below it.
    static constexpr float kBandFloorAbs = 2e-4f;
    static constexpr float kTimeWrap = 3600.0f;
    // The Band EQ's centres: sixteen bands from 25 Hz to 22 kHz.
    static constexpr std::array<float, GEODE_SOUND_EQ_BANDS> kEqCentres = {
        25, 40, 60, 90, 150, 240, 370, 590, 930, 1500, 2300, 3600, 5600, 8900, 14000, 22000};

    struct State {
        std::array<RelativeLevel, kBands> band;
        std::array<float, 3> shaped{};
        std::array<float, 3> presence{};
        std::array<double, 3> bandTime{};  // double: a float clock stalls at a slow rate late in a session
        double curvedTime = 0.0;
        std::array<RelativeLevel, 3> slice;  // low, middle, high
        std::array<RelativeLevel, GEODE_SOUND_EQ_BANDS> eq;
    };

    std::array<BinRange, kBands> bandBins_{};
    std::array<BinRange, GEODE_SOUND_EQ_BANDS> eqBins_{};
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kLevelsType{
    "levels", Levels::kInputs, Levels::kInputs, "tilted|mag|slices|flow|tuning|rms", "levels|shaped|eq|eqSum|rawVol", {}, net::make<Levels>, nullptr, nullptr,
    "bass|mid|treble|vol|bassAtt|midAtt|trebleAtt|volAtt|sub|subAtt|midHigh|midHighAtt;"
    "low|middle|high|bassPresence|midPresence|treblePresence|bassTime|midTime|trebleTime|curvedTime|loudness|level;;;rawVol"};

}  // namespace geode::sound::ops
