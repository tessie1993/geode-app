#pragma once
#include <algorithm>
#include <vector>

#include "sound/network/Registry.hpp"
#include "sound/ops/BassChord.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Ports.hpp"

namespace geode::sound::ops {

// BassChord as an operator: the note the bass plays and the chord over it.
//
//   port          width       meaning
//   in  longMag   n + 1       the long spectrum as the FFT leaves it, |X| of 2n Hann-windowed samples, unscaled. Stale
//                             while the gate is closed, so not read then
//   in  flow      flow::      kSilent and kNewSong are read
//   out bass      3           Bass: the note as a MIDI pitch (0 before any), its class 0..11 (-1 before any), and how
//                             sure, 0..1; the note holds, the confidence falls to 0 when it ends
//   out chord     4           Chord: root 0..11 and BassChord::Quality (-1 before any), how sure, and 1 on the hop a
//                             chord takes over
//   out tuning    1           semitones the music lies off A440
//   out chroma    12          0..1 of the loudest: the notes the chord is read from, C first
//
// A new song: everything starts over, tuning too. Its first chord is a change, whatever the last song ended on.
class BassChordOp final : public Operator {
public:
    enum Input { kLongMag, kFlow, kInputs };
    enum Output { kBass, kChord, kTuning, kChroma, kOutputs };
    enum Bass { kBassMidi, kBassClass, kBassConfidence, kBassWidth };
    enum Chord { kChordRoot, kChordQuality, kChordConfidence, kChanged, kChordWidth };
    static constexpr int kPitchClasses = 12;

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        const int width = in[kLongMag];
        if (!spectrumFits(format, width) || !widthsAre(in, {width, flow::kWidth})) return false;
        if (width < 5) return false;  // no bin with two neighbours to read a pitch from
        const SpectrumSpec spec = spectrumOf(format, width);
        bassChord_.configure(spec);
        scale_ = 4.0f / static_cast<float>(spec.size);
        mag_.assign(static_cast<size_t>(width), 0.0f);
        out[kBass] = kBassWidth;
        out[kChord] = kChordWidth;
        out[kTuning] = 1;
        out[kChroma] = kPitchClasses;
        return true;
    }

    void reset() override { bassChord_.reset(); }
    // For a boundary between two hops; on one, flow::kNewSong says it.
    void newSong() { bassChord_.reset(); }

    void step(const Hop&, In in, Out outs) override {
        const bool silent = on(in[kFlow][flow::kSilent]);
        if (on(in[kFlow][flow::kNewSong])) newSong();
        if (!silent) std::transform(in[kLongMag].begin(), in[kLongMag].end(), mag_.begin(), [this](float m) { return m * scale_; });
        BassChord::Out now;
        bassChord_.step(mag_.data(), silent, now);
        outs[kBass][kBassMidi] = now.bassMidi;
        outs[kBass][kBassClass] = now.bassClass;
        outs[kBass][kBassConfidence] = now.bassConfidence;
        outs[kChord][kChordRoot] = now.chordRoot;
        outs[kChord][kChordQuality] = now.chordQuality;
        outs[kChord][kChordConfidence] = now.chordConfidence;
        outs[kChord][kChanged] = now.changed;
        outs[kTuning][0] = now.tuning;
        std::copy(now.chroma.begin(), now.chroma.end(), outs[kChroma].begin());
    }

private:
    BassChord bassChord_;
    std::vector<float> mag_;  // the long spectrum, a full-scale sine reading 1
    float scale_ = 1.0f;
};

inline constexpr net::OperatorType kBassChordType{"bassChord", 2, 2, "longMag|flow", "bass|chord|tuning|chroma", {}, net::make<BassChordOp>};

}  // namespace geode::sound::ops
