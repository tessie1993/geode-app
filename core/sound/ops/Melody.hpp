#pragma once
#include <algorithm>
#include <cmath>

#include "sound/OutputPolicy.hpp"
#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/Drums.hpp"
#include "sound/ops/Ports.hpp"

// The melody: the pitch of the line that stands out, the note it holds, and how the line moves between notes.
//
//   input    width                what
//   longMag  n + 1                the long spectrum's magnitudes, its FFT 2n samples long, as the FFT leaves them
//                                 (unscaled, untilted). Read only on a hop with rms over the silence level or the gate
//                                 open, the hops the front end makes it on; on any other it may be stale
//   rms      1                    the window's RMS, linear
//   punch    slice::kWidth        each band's highest punch this hop; only the whole mix's (kAll) is read
//   hits     Drums::kHitWidth     this hop's kick and snare; the hat is not read
//   flow     flow::kWidth         the hop's state (Ports.hpp); only kSilent is read
//   tuning   kTuningWidth         pitchThreshold, noteHold and silenceDb are read
//
//   output   width                what
//   melody   12 (Line)            the frame's fields of the same names. pitch is 0 on a hop without one; noteChange,
//                                 legato and reattack are one-hop triggers; the rest hold or fade
namespace geode::sound::ops {

class Melody final : public Operator {
public:
    enum Input { kLongMag, kRms, kPunch, kHits, kFlow, kTuning, kInputs };
    enum Output { kMelody, kOutputs };
    enum Line {
        kPitch,
        kPitchConfidence,
        kPitchClass,
        kPitchHeight,
        kNoteChange,
        kInterval,
        kGlide,
        kLegato,
        kReattack,
        kVibrato,
        kEvenness,
        kRunDensity,
        kLineWidth
    };

    bool configure(const Format& format, std::span<const float>, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs) return false;
        if (!widthsAre(in.subspan(kRms), {1, slice::kWidth, Drums::kHitWidth, flow::kWidth, kTuningWidth})) return false;
        if (!spectrumFits(format, in[kLongMag])) return false;
        const int n = in[kLongMag] - 1;
        binHz_ = format.rate / static_cast<float>(2 * n);
        top_ = n - 1;  // last index `near` may read around
        kMin_ = std::max(2, static_cast<int>(std::ceil(80.0f / binHz_)));
        kMax_ = std::min(static_cast<int>(1500.0f / binHz_), top_ / kHarmonics - 1);
        if (kMax_ < kMin_) return false;  // too few bins to hold a harmonic series
        out[kMelody] = kLineWidth;
        reset();
        return true;
    }

    void reset() override { state_ = {}; }

    void step(const Hop& hop, In in, Out outputs) override {
        const float dt = hop.seconds;
        const std::span<const float> t = in[kTuning];
        const float rms = in[kRms][0];
        const std::span<float> out = outputs[kMelody];
        State& s = state_;
        std::fill(out.begin(), out.end(), 0.0f);

        const float silenceOn = std::pow(10.0f, t[GEODE_SOUND_TUNING_SILENCE_DB] / 20.0f);
        // An attack is a drum hit or a sudden jump in level (the whole mix's punch, measured per sample in
        // the filter bank); a note change without one is legato.
        const bool levelJump = rms > 2.0f * silenceOn && in[kPunch][slice::kAll] > 0.25f;
        s.sinceAttack += dt;
        s.sinceReattack += dt;
        if (in[kHits][Drums::kKick] > 0.0f || in[kHits][Drums::kSnare] > 0.0f || levelJump) s.sinceAttack = 0.0f;

        float midi = 0.0f;
        float confidence = 0.0f;
        float evenness = 0.0f;
        // The 4096-point pitch FFT is skipped while nothing can use it: below the silence level the note is never
        // taken, and with the meter's gate closed Harmony (the other reader of its spectrum) holds still too.
        if (rms > silenceOn || !on(in[kFlow][flow::kSilent])) {
            estimatePitch(in[kLongMag].data(), s.note >= 0 ? static_cast<float>(s.note) : -1.0f, midi, confidence, evenness);
        }
        out[kPitchConfidence] = confidence;
        s.runRate *= std::exp(-dt / kRunTau);
        if (confidence >= t[GEODE_SOUND_TUNING_PITCH_THRESHOLD] && rms > silenceOn) {
            // Octave errors: a reading an octave off the held note is that note, until it has held for
            // kOctaveHold (a real leap). Pitch trackers on a full mix slip octaves far more often than
            // melodies leap them, and every slip would be a note change.
            static constexpr float kOctaveHold = 0.25f;
            const float off = s.note >= 0 ? midi - static_cast<float>(s.note) : 0.0f;
            const float fold = std::fabs(off - 12.0f) < 0.75f ? -12.0f : std::fabs(off + 12.0f) < 0.75f ? 12.0f : 0.0f;
            s.octaveSeconds = fold != 0.0f ? s.octaveSeconds + dt : 0.0f;
            if (s.octaveSeconds < kOctaveHold) midi += fold;
            out[kPitch] = midi;
            s.pitchClass = std::fmod(std::fmod(midi, 12.0f) + 12.0f, 12.0f) / 12.0f;
            s.pitchHeight = follow(s.pitchHeight, clamp01((midi - 36.0f) / 48.0f), 0.08f, dt);
            s.evenness = follow(s.evenness, evenness, 0.1f, dt);
            // Glide: how fast the pitch moves, as the lag of a 60 ms follower behind it (a ramp of r semitones
            // a second trails by r·τ), which reads the same at any frame rate; a frame-to-frame difference
            // over dt would read twice the jitter at 60 fps as at 30. A jump of more than two semitones is a
            // new note, not a slide: the follower snaps to it.
            static constexpr float kSlopeTau = 0.06f;
            if (s.lostSeconds > 0.0f || std::fabs(midi - s.lastMidi) > 2.0f) s.lastMidi = midi;
            s.lastMidi = follow(s.lastMidi, midi, kSlopeTau, dt);
            s.glide = follow(s.glide, std::fabs(midi - s.lastMidi) / kSlopeTau, 0.1f, dt);
            s.lostSeconds = 0.0f;
            // Within three quarters of a semitone of the current note is still that note (vibrato, a bend in
            // progress), so rounding cannot flip it back and forth across the half-semitone line.
            const int note = s.note >= 0 && std::fabs(midi - static_cast<float>(s.note)) < 0.75f
                                 ? s.note
                                 : static_cast<int>(std::lround(midi));
            if (note != s.candidateNote) {
                s.candidateNote = note;
                s.candidateSeconds = dt;  // this frame already heard dt of it
            } else {
                s.candidateSeconds += dt;
            }
            // A leap must hold longer than a step (3× at an octave): melodies mostly move by steps, and a
            // brief leap is far more often the tracker catching another instrument for a moment.
            const float leap = s.note >= 0 ? std::fabs(static_cast<float>(note - s.note)) : 0.0f;
            const float hold = t[GEODE_SOUND_TUNING_NOTE_HOLD] * (1.0f + std::max(0.0f, leap - 2.0f) / 5.0f);
            if (s.candidateSeconds >= hold && note != s.note) {
                const bool first = s.note < 0;
                if (!first) s.interval = std::clamp(static_cast<float>(note - s.note) / 12.0f, -1.0f, 1.0f);
                s.note = note;
                s.meanMidi = midi;
                // Always over 0, which is how Clocks knows to draw the note's random number.
                out[kNoteChange] = std::clamp(confidence, 0.05f, 1.0f);
                if (!first && s.sinceAttack > 0.12f) out[kLegato] = out[kNoteChange];
                s.runRate += 1.0f / kRunTau;
            } else if (note == s.note && levelJump && s.sinceReattack > 0.1f) {
                out[kReattack] = std::clamp(confidence, 0.05f, 1.0f);  // same note, struck again
                s.sinceReattack = 0.0f;
            }
            // Vibrato: the wobble around the held note's own centre (150 ms), half a semitone reads 1.
            if (note == s.note) {
                s.meanMidi = follow(s.meanMidi, midi, 0.15f, dt);
                s.vibrato = follow(s.vibrato, std::fabs(midi - s.meanMidi) / 0.5f, 0.15f, dt);
            }
        } else {
            s.lostSeconds += dt;
            s.glide = follow(s.glide, 0.0f, 0.1f, dt);
            s.vibrato = follow(s.vibrato, 0.0f, 0.15f, dt);
            if (s.lostSeconds > 0.15f) {
                s.note = -1;
                s.candidateNote = -1;
            }
        }
        out[kPitchClass] = s.pitchClass;
        out[kPitchHeight] = s.pitchHeight;
        out[kInterval] = s.interval;
        out[kGlide] = clamp01(s.glide / 24.0f);
        out[kVibrato] = clamp01(s.vibrato);
        out[kEvenness] = s.evenness;
        out[kRunDensity] = clamp01(s.runRate / 12.0f);
    }

private:
    static constexpr int kHarmonics = 5;  // partials in the pitch estimator's harmonic sum
    static constexpr float kRunTau = policy::kRunRate.decay;

    void estimatePitch(const float* pitchMag, float held, float& midi, float& confidence, float& evenness) const {
        auto near = [&](int k) {
            if (k >= top_) return 0.0f;
            return std::max({pitchMag[k - 1], pitchMag[k], pitchMag[k + 1]});
        };
        // A harmonic sum: the fundamental plus its next four partials, each weighted 1/h. It prefers the
        // series' root over its loudest partial, which is what a listener calls the note; with only two
        // partials a strong second harmonic still won and the note flipped up an octave.
        //
        // Continuity: on a full mix the bass line, the voice and a lead all form harmonic series, and the
        // loudest flips between them from frame to frame. While a note is held (`held`, MIDI, or < 0), a
        // candidate further than a whole tone from it is weighed down, by a third at an octave, so the
        // tracker stays on one line unless another clearly takes over. Confidence uses the unweighted score.
        int best = kMin_;
        float bestScore = 0.0f;
        float bestWeighted = 0.0f;
        double total = 0.0;
        for (int k = kMin_; k <= kMax_; k++) {
            float score = pitchMag[k];
            for (int h = 2; h <= kHarmonics; h++) score += near(h * k) / static_cast<float>(h);
            total += score;
            float weighted = score;
            if (held >= 0.0f) {
                const float distance = std::fabs(69.0f + 12.0f * std::log2(static_cast<float>(k) * binHz_ / 440.0f) - held);
                weighted /= 1.0f + std::max(0.0f, distance - 2.0f) / 24.0f;
            }
            if (weighted > bestWeighted) {
                bestWeighted = weighted;
                bestScore = score;
                best = k;
            }
        }
        const float mean = static_cast<float>(total / std::max(1, kMax_ - kMin_ + 1));
        confidence = mean > 0.0f ? clamp01((bestScore / mean - 3.0f) / 7.0f) : 0.0f;
        const float a = pitchMag[best - 1];
        const float b = pitchMag[best];
        const float c = pitchMag[best + 1];
        const float curve = a - 2.0f * b + c;
        const float delta = curve < 0.0f ? std::clamp(0.5f * (a - c) / curve, -0.5f, 0.5f) : 0.0f;
        const float k0 = static_cast<float>(best) + delta;
        midi = 69.0f + 12.0f * std::log2(k0 * binHz_ / 440.0f);
        // Evenness: the even harmonics' share of the first six. Square-ish, hollow
        // tones (clarinet, square lead) read low; saw-like and vocal tones near half.
        float even = 0.0f;
        float all = 0.0f;
        for (int h = 1; h <= 6; h++) {
            const float amp = near(static_cast<int>(std::lround(k0 * h)));
            all += amp;
            if (h % 2 == 0) even += amp;
        }
        evenness = all > 0.0f ? even / all : 0.0f;
    }

    // Everything reset() clears.
    struct State {
        float sinceAttack = 1e9f;
        float sinceReattack = 1e9f;
        int candidateNote = -1;
        float candidateSeconds = 0.0f;
        int note = -1;
        float lostSeconds = 0.0f;
        float octaveSeconds = 0.0f;
        float lastMidi = 0.0f;
        float meanMidi = 0.0f;
        float pitchClass = 0.0f;
        float pitchHeight = 0.0f;
        float interval = 0.0f;
        float glide = 0.0f;
        float vibrato = 0.0f;
        float evenness = 0.0f;
        float runRate = 0.0f;
    };

    float binHz_ = 0.0f;
    int top_ = 0;
    int kMin_ = 0;  // the lowest and highest bin a fundamental is looked for in: 80 Hz to 1500 Hz
    int kMax_ = 0;
    State state_;
};

// In a network file (docs/analysis-network.md).
inline constexpr net::OperatorType kMelodyType{
    "melody", Melody::kInputs, Melody::kInputs, "longMag|rms|punch|hits|flow|tuning", "melody", {}, net::make<Melody>, nullptr, nullptr,
    "pitch|pitchConfidence|pitchClass|pitchHeight|noteChange|interval|"
    "glide|legato|reattack|vibrato|evenness|runDensity"};

}  // namespace geode::sound::ops
