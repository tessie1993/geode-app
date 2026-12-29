#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>

#include "sound/Form.hpp"
#include "sound/Harmony.hpp"
#include "sound/Rhythm.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Drums.hpp"
#include "sound/ops/Ports.hpp"
#include "sound/ops/Tone.hpp"

// The song: its beat, bar and phrase, its key, chord colour and scale, and its sections. One operator and not three,
// because they steer each other inside a hop: a chord change says where a bar may start, a section restarts the
// phrase count and a drop moves the downbeat.
//
//   input     width              what
//   power     Rhythm::kBands     the filter bank's mean power per band this hop, 0 while nothing may be heard
//   slices    slice::kWidth      the filter bank's level per band
//   longMag   n + 1              the long spectrum
//   eqSum     eq bands           each EQ band's summed magnitude (Levels)
//   tone      Tone::kWidth       centroid and flatness are read
//   rms       1                  the window's RMS
//   onset     1                  this hop's onset (0 none)
//   hits      Drums::kHitWidth   this hop's snare and hat (0 none)
//   hitTime   1                  the hit clock, which the phases run on until a beat is found
//   flow      flow::kWidth       the hop's state (Ports.hpp)
//
//   output    width              what, by the frame's own names
//   beat      BeatChannel        the phases are the hop's own; a reader moves them on with rhythm()'s clock
//   key       KeyChannel
//   chroma, chromaFast, chromaSlow   12 each
//   form      FormChannel
//   bandFlux  3                  fluxLow, fluxMid, fluxHigh
namespace geode::sound::ops {

class Song final : public Operator {
public:
    enum Input { kPower, kSlices, kLongMag, kEqSum, kTone, kRms, kOnset, kHits, kHitTime, kFlow, kInputs };
    enum Output { kBeat, kKey, kChroma, kChromaFast, kChromaSlow, kForm, kBandFlux, kOutputs };
    enum BeatChannel {
        kBpm, kBeatPhase, kBeatConf, kBeatHit, kBeatCount, kDownbeat, kBarPhase, kBarCount, kPhrase, kPhraseIndex,
        kPhrasePhase, kBeatWidth
    };
    enum KeyChannel {
        kKeyHue, kKeyRoot, kKeyMajor, kKeyClarity, kChordHue, kTension, kHarmonicChange, kScale, kScaleRoot,
        kScaleBrightness, kScaleTension, kScaleFit, kKeyWidth
    };
    enum FormChannel { kNovelty, kSectionChange, kSectionId, kSectionState, kSectionBars, kBuildUp, kDrop, kFormWidth };
    static constexpr int kPitchClasses = 12;

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (out.size() != kOutputs || in.size() != kInputs || !spectrumFits(format, in[kLongMag])) return false;
        if (!widthsAre(in, {Rhythm::kBands, slice::kWidth, in[kLongMag], GEODE_SOUND_EQ_BANDS, Tone::kWidth, 1, 1,
                            Drums::kHitWidth, 1, flow::kWidth})) {
            return false;
        }
        rhythm_.configure(static_cast<int>(std::lround(format.rate)), format.hop);
        harmony_.configure(spectrumOf(format, in[kLongMag]).binHz(), in[kLongMag]);
        out[kBeat] = kBeatWidth;
        out[kKey] = kKeyWidth;
        out[kChroma] = out[kChromaFast] = out[kChromaSlow] = kPitchClasses;
        out[kForm] = kFormWidth;
        out[kBandFlux] = static_cast<int>(bandFlux_.size());
        reset();
        return true;
    }

    void reset() override {
        newSong();
        bandFlux_ = {};
    }

    // Another song on the same stream: its tempo, key and sections are its own, the sound is not.
    void newSong() {
        rhythm_.reset();
        harmony_.reset();
        form_.reset();
    }

    // The beat tracker: its clock moves the phases on between hops, and the automatic gain asks how sure it is.
    Rhythm& rhythm() { return rhythm_; }
    const Rhythm& rhythm() const { return rhythm_; }

    void step(const Hop& hop, In in, Out outputs) override {
        const float dt = hop.seconds;
        const std::span<const float> flow = in[kFlow];
        const bool silent = on(flow[flow::kSilent]);
        const bool warm = on(flow[flow::kWarm]);
        // A pause or a stall holds the song: the zeros a starved engine is fed are not music, so the beat,
        // bar and phrase counters and the tempo ring wait for the audio to come back.
        if (!on(flow[flow::kStarved])) {
            std::array<float, Rhythm::kBands> power{};
            std::copy(in[kPower].begin(), in[kPower].end(), power.begin());
            rhythm_.hop(power);
        }
        if (on(flow[flow::kNewSong])) newSong();

        // The three write into the frame they fill; this one is theirs alone.
        GeodeSoundFrame f{};
        // Onset kinds: the rhythm's per-band change, as relative levels like flux.
        const std::array<float, 3> bandFlux = rhythm_.takeBandFlux();
        for (size_t b = 0; b < bandFlux_.size(); b++) {
            bandFlux_[b].step(bandFlux[b], dt, warm, silent);
            outputs[kBandFlux][b] = bandFlux_[b].ratio();
        }

        harmony_.step(in[kLongMag].data(), dt, silent, f);
        // A chord change says where the bar starts only when there are chords: on drums alone the chroma
        // reads spill, and its "changes" would push the downbeat around.
        if (f.harmonicChange > 0.0f) rhythm_.harmonyAccent(f.harmonicChange * harmony_.tonality());

        Form::Input now{};
        for (size_t i = 0; i < GEODE_SOUND_EQ_BANDS; i++) {
            const float db = 20.0f * std::log10(std::max(in[kEqSum][i], 1e-9f) / kEqReference);
            now.eq[i] = clamp01((db + 60.0f) / 60.0f);
        }
        now.centroid = in[kTone][Tone::kCentroid];
        now.flatness = in[kTone][Tone::kFlatness];
        now.chroma = f.chroma;
        now.loudnessDb = 20.0f * std::log10(std::max(in[kRms][0], 1e-6f));
        const float all = in[kSlices][slice::kAll];
        const float low = in[kSlices][slice::kLow];
        now.bassShare = all > 1e-9f ? clamp01(low * low / (all * all)) : 0.0f;
        now.events = (in[kOnset][0] > 0.0f ? 1.0f : 0.0f) + (in[kHits][Drums::kSnare] > 0.0f ? 1.0f : 0.0f) +
                     (in[kHits][Drums::kHat] > 0.0f ? 1.0f : 0.0f);
        now.silent = silent;
        const Rhythm::Tick* ticks = nullptr;
        const int count = rhythm_.ticks(ticks);
        form_.step(now, ticks, count, dt, rhythm_, f);
        rhythm_.read(0, in[kHitTime][0], f);  // the hop's own instant
        rhythm_.clearFrame();

        write(f, outputs);
    }

private:
    // The level the Form's EQ features are read against: a typical master's RMS.
    static constexpr float kEqReference = 0.2f;

    static void write(const GeodeSoundFrame& f, Out out) {
        const std::array<float, kBeatWidth> beat = {f.bpm,      f.beatPhase, f.beatConf, f.beat,        f.beatCount,  f.downbeat,
                                                    f.barPhase, f.barCount,  f.phrase,   f.phraseIndex, f.phrasePhase};
        const std::array<float, kKeyWidth> key = {f.keyHue,         f.keyRoot, f.keyMajor,  f.keyClarity,      f.chordHue,     f.tension,
                                                  f.harmonicChange, f.scale,   f.scaleRoot, f.scaleBrightness, f.scaleTension, f.scaleFit};
        const std::array<float, kFormWidth> form = {f.novelty,     f.sectionChange, f.sectionId, f.sectionState,
                                                    f.sectionBars, f.buildUp,       f.drop};
        std::copy(beat.begin(), beat.end(), out[kBeat].begin());
        std::copy(key.begin(), key.end(), out[kKey].begin());
        std::copy(form.begin(), form.end(), out[kForm].begin());
        std::copy_n(f.chroma, kPitchClasses, out[kChroma].begin());
        std::copy_n(f.chromaFast, kPitchClasses, out[kChromaFast].begin());
        std::copy_n(f.chromaSlow, kPitchClasses, out[kChromaSlow].begin());
    }

    Rhythm rhythm_;
    Harmony harmony_;
    Form form_;
    std::array<RelativeLevel, 3> bandFlux_;  // low, mid, high
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kSongType{
    "song", Song::kInputs, Song::kInputs, "power|slices|longMag|eqSum|tone|rms|onset|hits|hitTime|flow",
    "beat|key|chroma|chromaFast|chromaSlow|form|bandFlux", {}, net::make<Song>, nullptr, nullptr,
    "bpm|beatPhase|beatConf|beat|beatCount|downbeat|barPhase|barCount|phrase|phraseIndex|phrasePhase;"
    "keyHue|keyRoot|keyMajor|keyClarity|chordHue|tension|harmonicChange|scale|scaleRoot|scaleBrightness|scaleTension|scaleFit;;;;"
    "novelty|sectionChange|sectionId|sectionState|sectionBars|buildUp|drop;"
    "fluxLow|fluxMid|fluxHigh"};

}  // namespace geode::sound::ops
