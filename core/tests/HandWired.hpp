#pragma once
#include <algorithm>
#include <array>
#include <cassert>
#include <cstddef>
#include <iterator>
#include <span>
#include <vector>

#include "sound/SoundFrame.h"
#include "sound/ops/Attacks.hpp"
#include "sound/ops/Clocks.hpp"
#include "sound/ops/Drive.hpp"
#include "sound/ops/DrumHits.hpp"
#include "sound/ops/Energy.hpp"
#include "sound/ops/Events.hpp"
#include "sound/ops/Flux.hpp"
#include "sound/ops/Levels.hpp"
#include "sound/ops/Melody.hpp"
#include "sound/ops/Passage.hpp"
#include "sound/ops/Ports.hpp"
#include "sound/ops/Song.hpp"
#include "sound/ops/SpectrumRow.hpp"
#include "sound/ops/Stereo.hpp"
#include "sound/ops/Tone.hpp"

namespace geode::sound::ops {

// One operator with its wires on: where each input is read from, and the channels it writes, which hold until its next
// step. So a wire from an operator that runs later in the hop carries the hop before's value.
template <class Op>
class Wired {
public:
    using Sources = std::array<std::span<const float>, Op::kInputs>;

    // Makes the outputs, so another operator can be wired to them. The widths of the inputs say how wide they are, so
    // an operator that feeds this one on the same hop is made first; one that feeds it a hop later may be wired after.
    // Its settings are at their defaults.
    void make(const Format& format, const std::array<int, Op::kInputs>& widths, std::span<const net::SettingInfo> settings = {}) {
        std::array<int, Op::kOutputs> made{};
        std::vector<float> set;
        for (const net::SettingInfo& s : settings) set.push_back(s.fallback);
        [[maybe_unused]] const bool fits = op_.configure(format, set, widths, made);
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

// The default analysis wired in C++, for default_analysis_test alone: what default-network.json says, said a second way, so a
// wire that moves in one and not in the other shows. An operator that fills a frame field is wired in both.
//
//   tilted, mag ─► Levels ─► SpectrumRow, Tone, Flux, Energy, Stereo
//   mag, punch ─► DrumHits ──┬► Melody ─► Clocks ─► Song ─► Drive ─┐
//   attack ─► Attacks       └► Events (after Flux, Energy) ───────┤
//      ▲          ▲                                               │
//      └──────────┴── the hop before: Drive's eased, Events' silence
//
// Wired by hand, one hop per step, nothing allocated after the constructor.
class HandWired {
public:
    HandWired(const Format& format, const Sources& s) {
        const auto w = [](std::span<const float> wire) { return static_cast<int>(wire.size()); };
        constexpr int kTuned = kTuningWidth;
        levels_.make(format, {w(s.tilted), w(s.mag), slice::kWidth, flow::kWidth, kTuned, 1});
        row_.make(format, {w(s.tilted), flow::kWidth});
        tone_.make(format, {w(s.mag), flow::kWidth});
        flux_.make(format, {w(s.mag), flow::kWidth});
        energy_.make(format, {1});
        stereo_.make(format, {w(s.left), w(s.right), flow::kWidth});
        drums_.make(format, {w(s.mag), slice::kWidth, flow::kWidth, kTuned, 1, 1});
        attacks_.make(format, {Attacks::kReportWidth, flow::kWidth, 1});
        events_.make(format, {1, 1, 1, Events::kEnergyWidth, flow::kWidth, kTuned});
        melody_.make(format, {w(s.longMag), 1, slice::kWidth, drums::kWidth, flow::kWidth, kTuned});
        clocks_.make(format, {drums::kWidth, 1, kTuned});
        passage_.make(format, {w(s.longMag), flow::kWidth}, kPassageSettings);
        song_.make(format, {Rhythm::kBands, slice::kWidth, w(s.longMag), GEODE_SOUND_EQ_BANDS, Tone::kWidth, 1, 1,
                            Passage::kWidth, flow::kWidth});
        drive_.make(format, {Drive::kMeterWidth, drums::kWidth, 1, 1, flow::kWidth});

        const std::span<const float> hits = drums_.out(DrumHits::kHits);
        const std::span<const float> onset = events_.out(Events::kEvents, Events::kOnset);
        const std::span<const float> driveBefore = drive_.out(Drive::kEased);  // Drive runs last: the hop before's
        const std::span<const float> silenceBefore = events_.out(Events::kEvents, Events::kSilence);
        levels_.wire({s.tilted, s.mag, s.slices, s.flow, s.tuning, s.rms});
        row_.wire({s.tilted, s.flow});
        tone_.wire({s.mag, s.flow});
        flux_.wire({s.mag, s.flow});
        energy_.wire({s.rms});
        stereo_.wire({s.left, s.right, s.flow});
        drums_.wire({s.mag, s.punch, s.flow, s.tuning, driveBefore, silenceBefore});
        attacks_.wire({s.attack, s.flow, driveBefore});
        events_.wire({levels_.out(Levels::kRawVol), flux_.out(Flux::kFlux), s.rms,
                      energy_.out(Energy::kEnergy, Energy::kEnergyShort, Events::kEnergyWidth), s.flow, s.tuning});
        melody_.wire({s.longMag, s.rms, s.punch, hits, s.flow, s.tuning});
        clocks_.wire({hits, melody_.out(Melody::kMelody, Melody::kNoteChange), s.tuning});
        passage_.wire({s.longMag, s.flow});
        song_.wire({s.power, s.slices, s.longMag, levels_.out(Levels::kEqSum), tone_.out(Tone::kTone), s.rms,
                    clocks_.out(Clocks::kClocks, Clocks::kHitTime), passage_.out(Passage::kPassage), s.flow});
        drive_.wire({s.meter, hits, onset, song_.out(Song::kBeat, Song::kBeatConf), s.flow});
    }
    // The wires point into the operators.
    HandWired(const HandWired&) = delete;
    HandWired& operator=(const HandWired&) = delete;

    void step(const Hop& hop) {
        levels_.step(hop);
        row_.step(hop);
        tone_.step(hop);
        flux_.step(hop);
        energy_.step(hop);
        stereo_.step(hop);
        drums_.step(hop);
        attacks_.step(hop);
        events_.step(hop);
        melody_.step(hop);
        clocks_.step(hop);
        passage_.step(hop);
        song_.step(hop);
        drive_.step(hop);
    }

    void reset() {
        levels_.reset();
        row_.reset();
        tone_.reset();
        flux_.reset();
        energy_.reset();
        stereo_.reset();
        drums_.reset();
        attacks_.reset();
        events_.reset();
        melody_.reset();
        clocks_.reset();
        passage_.reset();
        song_.reset();
        drive_.reset();
    }

    // Every field an operator fills. The rest of the frame (rms, the waveform, fadeGain) is the engine's.
    void read(GeodeSoundFrame& f) const {
        using F = GeodeSoundFrame;
        static constexpr float F::* kLevels[] = {
            &F::bass, &F::mid, &F::treble, &F::vol, &F::bassAtt, &F::midAtt, &F::trebleAtt, &F::volAtt,
            &F::sub, &F::subAtt, &F::midHigh, &F::midHighAtt};
        static constexpr float F::* kShaped[] = {
            &F::low, &F::middle, &F::high, &F::bassPresence, &F::midPresence, &F::treblePresence,
            &F::bassTime, &F::midTime, &F::trebleTime, &F::curvedTime, &F::loudness, &F::level};
        static constexpr float F::* kTone[] = {
            &F::centroid, &F::rolloff, &F::peakFreq, &F::peakMag, &F::flatness, &F::densityFast, &F::densitySlow};
        static constexpr float F::* kStereo[] = {&F::stereoWidth, &F::stereoPan};
        static constexpr float F::* kHits[] = {&F::kick, &F::snare, &F::hat};
        static constexpr float F::* kEnv[] = {&F::kickEnv, &F::snareEnv, &F::hatEnv};
        static constexpr float F::* kCounted[] = {&F::kick2, &F::kick4, &F::kick8, &F::kick16, &F::snare2, &F::snare4};
        static constexpr float F::* kAttack[] = {&F::transient, &F::transientSharpness, &F::transientEnv};
        static constexpr float F::* kEvents[] = {
            &F::hardCut, &F::onset, &F::onsetEnv, &F::silence, &F::returned, &F::surge, &F::presence};
        static constexpr float F::* kMelody[] = {
            &F::pitch, &F::pitchConfidence, &F::pitchClass, &F::pitchHeight, &F::noteChange, &F::interval,
            &F::glide, &F::legato, &F::reattack, &F::vibrato, &F::evenness, &F::runDensity};
        static constexpr float F::* kClocks[] = {
            &F::hitTime, &F::noteTime, &F::kickToggle, &F::snareToggle, &F::kickRandom, &F::noteRandom};
        static constexpr float F::* kBeat[] = {
            &F::bpm, &F::beatPhase, &F::beatConf, &F::beat, &F::beatCount, &F::downbeat, &F::barPhase, &F::barCount,
            &F::phrase, &F::phraseIndex, &F::phrasePhase};
        static constexpr float F::* kKey[] = {
            &F::keyHue, &F::keyRoot, &F::keyMajor, &F::keyClarity, &F::chordHue, &F::tension, &F::harmonicChange,
            &F::scale, &F::scaleRoot, &F::scaleBrightness, &F::scaleTension, &F::scaleFit};
        static constexpr float F::* kForm[] = {
            &F::novelty, &F::sectionChange, &F::sectionId, &F::sectionState, &F::sectionBars, &F::buildUp, &F::drop};
        static constexpr float F::* kBandFlux[] = {&F::fluxLow, &F::fluxMid, &F::fluxHigh};
        static constexpr float F::* kLoudness[] = {&F::loudnessM, &F::loudnessS, &F::busy, &F::drive, &F::intensity};

        put(f, levels_.out(Levels::kLevels), kLevels);
        put(f, levels_.out(Levels::kShaped), kShaped);
        put(f, tone_.out(Tone::kTone), kTone);
        put(f, stereo_.out(Stereo::kStereo), kStereo);
        put(f, drums_.out(DrumHits::kHits), kHits);
        put(f, drums_.out(DrumHits::kEnv), kEnv);
        put(f, drums_.out(DrumHits::kCounted), kCounted);
        put(f, attacks_.out(Attacks::kAttack), kAttack);
        put(f, events_.out(Events::kEvents), kEvents);
        put(f, melody_.out(Melody::kMelody), kMelody);
        put(f, clocks_.out(Clocks::kClocks), kClocks);
        put(f, song_.out(Song::kBeat), kBeat);
        put(f, song_.out(Song::kKey), kKey);
        put(f, song_.out(Song::kForm), kForm);
        put(f, song_.out(Song::kBandFlux), kBandFlux);
        put(f, drive_.out(Drive::kLoudness), kLoudness);
        f.flux = flux_.out(Flux::kFlux)[0];
        f.hfc = flux_.out(Flux::kHfc)[0];
        f.energyTrend = energy_.out(Energy::kEnergy)[Energy::kEnergyTrend];
        put(f.eq, levels_.out(Levels::kEq));
        put(f.spectrum, row_.out(SpectrumRow::kRow));
        put(f.chroma, song_.out(Song::kChroma));
        put(f.chromaFast, song_.out(Song::kChromaFast));
        put(f.chromaSlow, song_.out(Song::kChromaSlow));
    }

    // Another song on the same stream, between two hops (flow::kNewSong says it on one).
    void newSong() {
        song_.op().newSong();
        drums_.op().newSong();
    }
    Song& song() { return song_.op(); }
    const Song& song() const { return song_.op(); }
    // What the frame's spectrum is measured against.
    float spectrumPeak() const { return row_.out(SpectrumRow::kPeak)[0]; }
    // The silence rule fired and still holds.
    bool silent() const { return on(events_.out(Events::kHeld)[0]); }

private:
    template <size_t N>
    static void put(GeodeSoundFrame& f, std::span<const float> wire, float GeodeSoundFrame::* const (&fields)[N]) {
        assert(wire.size() == N);
        for (size_t i = 0; i < N; i++) f.*fields[i] = wire[i];
    }
    template <size_t N>
    static void put(float (&array)[N], std::span<const float> wire) {
        assert(wire.size() == N);
        std::copy(wire.begin(), wire.end(), std::begin(array));
    }

    Wired<Levels> levels_;
    Wired<SpectrumRow> row_;
    Wired<Tone> tone_;
    Wired<Flux> flux_;
    Wired<Energy> energy_;
    Wired<Stereo> stereo_;
    Wired<DrumHits> drums_;
    Wired<Attacks> attacks_;
    Wired<Events> events_;
    Wired<Melody> melody_;
    Wired<Clocks> clocks_;
    Wired<Passage> passage_;
    Wired<Song> song_;
    Wired<Drive> drive_;
};

}  // namespace geode::sound::ops
