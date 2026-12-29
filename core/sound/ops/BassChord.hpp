#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

#include "sound/Stages.hpp"
#include "sound/ops/Spectrum.hpp"

// The bass note and the chord, from the long (4096) spectrum.
//
// What is new beside sound/Harmony: that reads the key, the scale, and a hue and tension for the harmony, from a
// chroma that starts at 250 Hz, so it knows neither which note the bass plays nor what the chord is called. This
// names both, and leaves the key to Harmony. Its chroma is another one: from 60 Hz, corrected for tuning, overtones
// taken out by their expected level, and fast.
//
//   |X| ─► peaks, each at its exact frequency ─┬► tuning off A440
//                                              ├► fundamentals 29-255 Hz ─► the lowest strong one ─► held ─► bass note
//                                              └► overtones discounted ─► chroma ─► chord shapes ─► held ─► chord
//                                                                                       ▲ the bass note, a small bonus
//
// Exact frequency. A bin is 11.7 Hz (48 kHz), three semitones at 60 Hz. But a steady tone's three middle bins have
// the known shape of the Hann window's lobe, so their ratio gives its frequency far finer than a bin (Grandke
// 1983), and a bass note's overtones, whose errors in Hz are divided by their number, pin it further. The same shape
// says how much a peak is a tone at all: noise, a drum or two notes run together do not fit it.
//
// Kicks. A kick is a low tone too, but a dying one. A peak falling faster than a plucked string's counts less, and a
// note has to keep its pitch to be believed. What is left of a kick reaches a confidence of 0.3 to 0.5 and seldom
// more; a bass note passes 0.5. So 0.5 is where to gate. Tuned toms and a long 808 are tones by any measure, and are
// heard as notes.
//
// Measured on synthetic lines, 35 to 220 Hz: a steady note reads to well under a cent, and with drums as loud as the
// bass within 12 cents nine times in ten. A note shows about 0.1 s after it starts, half of that the window's own
// length; a chord about 0.25 s.
//
// Volume divides out: levels are compared with the hop's own loudest peak. The floor is kSilentPeak.
//
//   T. Grandke, "Interpolation algorithms for discrete Fourier transforms of weighted signals", IEEE Trans.
//   Instrumentation and Measurement 32(2), 1983.
//   A. Klapuri, "Multiple fundamental frequency estimation by summing harmonic amplitudes", ISMIR 2006.
//   T. Fujishima, "Realtime chord recognition of musical sound", ICMC 1999.
namespace geode::sound::ops {

class BassChord {
public:
    // Only what survives drums and a melody over the chord. Major and minor sevenths and the suspended fourth did
    // not (a fifth to nearly a half of those named were wrong), but leaving their shapes out cost the root: Am7
    // became C. So they are matched, and reported as the plainer chord they contain. kOpen: a root and fifth without
    // a third, a power chord or a suspended one.
    enum Quality { kNone = -1, kMajor, kMinor, kOpen, kDiminished, kDominant7 };

    struct Out {
        float bassMidi = 0.0f;         // the bass note as a MIDI pitch, 22 to 60, fractions of a semitone included and
                                       // relative to A440; 0 before any. Holds between notes and in silence
        float bassClass = -1.0f;       // its pitch class 0..11 (0 = C), in the music's own tuning; -1 before any
        float bassConfidence = 0.0f;   // 0..1: above 0.5 a note sounds; falls to 0 when it ends and in silence
        float chordRoot = -1.0f;       // 0..11; -1 before any. Holds until another chord takes over, and in silence
        float chordQuality = -1.0f;    // a Quality; -1 before any
        float chordConfidence = 0.0f;  // 0..1: above 0.5 the notes fit; falls to 0 in silence
        float changed = 0.0f;          // 1 for the one hop where the root or quality changed, else 0
        float tuning = 0.0f;           // semitones the music lies off A440, -0.5 to 0.5 (0.6 as it drifts past)
        std::array<float, 12> chroma{};  // 0..1 of the loudest: the notes the chord is read from, C first
    };

    void configure(const SpectrumSpec& spec) {
        dt_ = spec.dt;
        binHz_ = spec.binHz();
        last_ = std::clamp(static_cast<int>(kChordHighHz / binHz_) + 1, 2, spec.bins() - 2);
        lowBins_ = std::min(last_, static_cast<int>(kBassPartialsHz / binHz_) + 1) + 2;
        lag_ = std::max(1, static_cast<int>(std::lround(kFallLag / dt_)));
        peaks_.assign(static_cast<size_t>(last_ / 2 + 1), {});
        past_.assign(static_cast<size_t>(lag_ * lowBins_), 0.0f);
        reset();
    }

    void reset() {
        state_ = {};
        peakCount_ = 0;
        pastHead_ = 0;
        pastCount_ = 0;
    }

    void step(const float* mag, bool silent, Out& out) {
        if (peaks_.empty()) {  // not configured yet
            out = {};
            return;
        }
        out.changed = 0.0f;
        peakCount_ = 0;
        if (!silent) findPeaks(mag);
        if (peakCount_ > 0) {
            findTuning();
            findBass();
            findChord(out);
        } else {
            fadeEvidence();
            state_.bassConfidence = follow(state_.bassConfidence, 0.0f, kConfidenceFall, dt_);
            state_.chordConfidence = follow(state_.chordConfidence, 0.0f, kConfidenceFall, dt_);
        }
        // Silence forgets the spectra a fall is measured against: the first sound after it is new, not falling.
        if (silent) {
            pastCount_ = 0;
        } else {
            std::copy(mag, mag + lowBins_, past_.begin() + pastHead_ * lowBins_);
            pastHead_ = (pastHead_ + 1) % lag_;
            pastCount_ = std::min(lag_, pastCount_ + 1);
        }

        out.bassMidi = state_.pitch;
        out.bassClass = state_.note < 0 ? -1.0f : static_cast<float>(classOf(state_.pitch));
        out.bassConfidence = state_.bassConfidence;
        out.chordRoot = static_cast<float>(state_.root);
        out.chordQuality = state_.shape < 0 ? static_cast<float>(kNone) : static_cast<float>(kShapes[at(state_.shape)].quality);
        out.chordConfidence = state_.chordConfidence;
        out.tuning = state_.tuning;
        const float top = *std::max_element(state_.chroma.begin(), state_.chroma.end());
        for (size_t i = 0; i < 12; i++) out.chroma[i] = top > 1e-6f ? state_.chroma[i] / top : 0.0f;
    }

private:
    static constexpr float kSilentPeak = 1e-5f;  // -100 dBFS
    static constexpr float kConfidenceFall = 0.1f;  // seconds

    static constexpr float kBassLowHz = 29.0f;   // a five-string bass's low B is 30.9
    static constexpr float kBassHighHz = 255.0f;
    static constexpr float kBassPartialsHz = 800.0f;
    static constexpr float kFallLag = 0.06f;     // seconds a peak's fall is measured over
    static constexpr float kFallFree = 30.0f;    // dB a second a note may die by; a plucked bass takes 10 to 25
    static constexpr float kFallRange = 50.0f;   // and this much faster counts nothing
    static constexpr float kEvidence = 0.06f;    // seconds a pitch gathers belief over
    static constexpr float kBelieved = 0.4f;
    static constexpr int kLowNote = 22;          // MIDI: a semitone of evidence each up to 60
    static constexpr int kNotes = 39;

    static constexpr float kChordLowHz = 60.0f;
    static constexpr float kChordHighHz = 2000.0f;
    static constexpr float kChordSmooth = 0.12f;  // seconds
    static constexpr float kChordHold = 0.12f;    // seconds another chord must fit better before it is the chord
    static constexpr float kChordMargin = 0.05f;  // and by how much, as a cosine
    static constexpr float kChordFits = 0.8f;     // a cosine no chord is named under
    static constexpr float kBassBonus = 0.1f;     // enough to settle a tie (Am7 or C6), not to override the notes

    struct Peak {
        float hz = 0.0f;
        float amp = 0.0f;
        float tone = 0.0f;   // 0..1: how well it has a steady tone's shape
        float lasts = 1.0f;  // 0..1: 0 dying as a drum does. Only judged in the bass
    };
    struct Shape {
        int count;
        std::array<int, 4> notes;
        Quality quality;
        float handicap;  // a chord with more or rarer notes has to fit a little better
    };
    // Major, minor, power, diminished, suspended, dominant, minor and major seventh; see Quality.
    static constexpr std::array<Shape, 8> kShapes = {{
        {3, {0, 4, 7, 0}, kMajor, 0.0f},
        {3, {0, 3, 7, 0}, kMinor, 0.0f},
        {2, {0, 7, 0, 0}, kOpen, 0.0f},
        {3, {0, 3, 6, 0}, kDiminished, 0.0f},
        {3, {0, 5, 7, 0}, kOpen, 0.02f},
        {4, {0, 4, 7, 10}, kDominant7, 0.02f},
        {4, {0, 3, 7, 10}, kMinor, 0.02f},
        {4, {0, 4, 7, 11}, kMajor, 0.02f},
    }};

    // Everything reset() clears.
    struct State {
        std::array<float, kNotes> evidence{};
        int note = -1;  // the held bass note's place in `evidence`
        float pitch = 0.0f;
        float bassConfidence = 0.0f;
        std::array<float, 12> chroma{};
        int root = -1;
        int shape = -1;
        float against = 0.0f;  // seconds another chord has fitted better
        float chordConfidence = 0.0f;
        float tuneX = 0.0f;
        float tuneY = 0.0f;
        float tuning = 0.0f;
    };

    static size_t at(int i) { return static_cast<size_t>(i); }
    static float midiOf(float hz) { return 69.0f + 12.0f * std::log2(hz / 440.0f); }
    static int wrap12(int n) { return ((n % 12) + 12) % 12; }
    int classOf(float midi) const { return wrap12(static_cast<int>(std::lround(midi - state_.tuning))); }

    // A Hann window's lobe, `x` bins from a tone's true frequency: 1 at 0, a half at 1, none at 2.
    static float lobe(float x) {
        if (x < 1e-3f) return 1.0f;
        if (std::fabs(x - 1.0f) < 1e-3f) return 0.5f;
        const float px = 3.14159265f * x;
        return std::fabs(std::sin(px) / (px * (1.0f - x * x)));
    }

    void findPeaks(const float* mag) {
        top_ = 0.0f;
        lowTop_ = 0.0f;
        for (int k = 1; k <= last_; k++) top_ = std::max(top_, mag[k]);
        // Louder than any audio is a broken spectrum: its powers overflow, and a NaN taken into the chroma or the
        // tuning would never leave.
        if (!(top_ >= kSilentPeak && top_ < 1e10f)) return;
        const float* old = pastCount_ == lag_ ? &past_[at(pastHead_ * lowBins_)] : nullptr;
        for (int k = 2; k <= last_; k++) {
            const float m = mag[k];
            const float a = mag[k - 1];
            const float c = mag[k + 1];
            if (!(m >= 0.003f * top_ && m > a && m >= c)) continue;
            // The larger neighbour's ratio r to the middle bin gives the offset, (2r - 1) / (r + 1) of a bin.
            const float r = std::max(a, c) / m;
            const float x = std::clamp((2.0f * r - 1.0f) / (r + 1.0f), 0.0f, 0.5f);
            const float centre = lobe(x);
            const float misfit = std::fabs((a + c) / m - (lobe(1.0f - x) + lobe(1.0f + x)) / centre);
            Peak p;
            p.hz = (static_cast<float>(k) + (c > a ? x : -x)) * binHz_;
            p.amp = m / centre;
            p.tone = clamp01(1.3f - misfit / 0.4f);
            if (old && k + 1 < lowBins_) {
                const float was = std::max({old[k - 1], old[k], old[k + 1]});
                if (was > m) {
                    const float fall = 20.0f * std::log10(was / m) / (static_cast<float>(lag_) * dt_);
                    p.lasts = clamp01(1.0f - (fall - kFallFree) / kFallRange);
                }
            }
            if (p.hz < kBassPartialsHz) lowTop_ = std::max(lowTop_, p.amp);
            peaks_[at(peakCount_++)] = p;
        }
    }

    // How far the peaks lie off the nearest semitone, as an angle, so that a quarter tone up and one down meet.
    void findTuning() {
        float x = 0.0f;
        float y = 0.0f;
        for (int i = 0; i < peakCount_; i++) {
            const Peak& p = peaks_[at(i)];
            if (p.hz < 200.0f || p.hz > 1500.0f || p.amp < 0.03f * top_) continue;
            const float angle = 6.2831853f * midiOf(p.hz);
            const float w = p.tone * std::sqrt(p.amp / top_);
            x += w * std::cos(angle);
            y += w * std::sin(angle);
        }
        State& s = state_;
        s.tuneX = follow(s.tuneX, x, 3.0f, dt_);
        s.tuneY = follow(s.tuneY, y, 3.0f, dt_);
        if (s.tuneX * s.tuneX + s.tuneY * s.tuneY < 1e-8f) return;
        float t = std::atan2(s.tuneY, s.tuneX) / 6.2831853f;
        // Music a quarter tone off sits where the angle wraps. It keeps its side, or every note would change name
        // and back.
        if (t - s.tuning > 0.8f && t < 0.6f && t > 0.4f) t -= 1.0f;
        if (s.tuning - t > 0.8f && t > -0.6f && t < -0.4f) t += 1.0f;
        s.tuning = t;
    }

    void fadeEvidence() {
        const float keep = std::exp(-dt_ / kEvidence);
        for (float& e : state_.evidence) e *= keep;
    }

    const Peak* peakNear(float hz, float reach) const {
        const Peak* best = nullptr;
        for (int i = 0; i < peakCount_ && peaks_[at(i)].hz <= hz + reach; i++) {
            const float off = std::fabs(peaks_[at(i)].hz - hz);
            if (off < reach) {
                reach = off;
                best = &peaks_[at(i)];
            }
        }
        return best;
    }

    void findBass() {
        struct Candidate {
            float hz = 0.0f;
            float score = 0.0f;
        };
        std::array<Candidate, 48> found{};
        int count = 0;
        float best = 0.0f;
        for (int i = 0; i < peakCount_ && peaks_[at(i)].hz <= 2.0f * kBassHighHz; i++) {
            if (peaks_[at(i)].amp < 0.03f * lowTop_) continue;
            // Each peak may be a fundamental, or the second partial of one that is missing: a small speaker's mix
            // often leaves the lowest octave out, and the ear puts the note back.
            for (int h = 1; h <= 2 && count < static_cast<int>(found.size()); h++) {
                const float f = peaks_[at(i)].hz / static_cast<float>(h);
                if (f < kBassLowHz || f > kBassHighHz) continue;
                std::array<float, 7> level{};  // of partial 1..6, 0..1
                float num = 0.0f;
                float den = 0.0f;
                for (int j = 1; j <= 6; j++) {
                    const float n = static_cast<float>(j);
                    const Peak* p = peakNear(n * f, std::min(0.45f * f, std::max(0.03f * n * f, 0.35f * binHz_)));
                    if (!p) continue;
                    // 30 dB under the loudest low peak counts nothing.
                    level[at(j)] = clamp01(1.0f + 20.0f / 30.0f * std::log10(p->amp / lowTop_)) * std::min(1.0f, 0.3f + p->tone) * p->lasts;
                    if (j <= 4) {  // the frequency that fits the partials best, by least squares
                        num += level[at(j)] * n * p->hz;
                        den += level[at(j)] * n * n;
                    }
                }
                // The fundamental itself, or both the 2nd and 3rd partial in its place. One alone is a note an octave
                // or a twelfth up.
                const float base = std::max(level[1], 0.9f * std::min(level[2], level[3]));
                const float support = (level[2] + level[3] + 0.5f * (level[4] + level[5])) / 3.0f;
                const float score = base * (0.7f + 0.3f * support);
                found[at(count++)] = {den > 0.0f ? num / den : f, score};
                best = std::max(best, score);
            }
        }
        // The lowest of the strong ones: the chord above the bass may well be louder.
        Candidate pick;
        for (int i = 0; i < count; i++) {
            const Candidate& c = found[at(i)];
            if (c.score > 0.0f && c.score >= 0.4f * best && (pick.hz == 0.0f || c.hz < pick.hz)) pick = c;
        }

        State& s = state_;
        fadeEvidence();
        int heard = -1;
        float pitch = 0.0f;
        if (pick.hz > 0.0f) {
            pitch = midiOf(pick.hz);
            heard = std::clamp(static_cast<int>(std::lround(pitch - s.tuning)) - kLowNote, 0, kNotes - 1);
            s.evidence[at(heard)] += (1.0f - std::exp(-dt_ / kEvidence)) * pick.score;
            const float held = s.note >= 0 ? s.evidence[at(s.note)] : 0.0f;
            if (heard != s.note && s.evidence[at(heard)] > std::max(kBelieved, 1.3f * held)) {
                s.note = heard;
                s.pitch = pitch;
            } else if (heard == s.note) {
                s.pitch = follow(s.pitch, pitch, 0.03f, dt_);
            }
        }
        const float now = s.note >= 0 ? clamp01(s.evidence[at(s.note)] / 0.8f) : 0.0f;
        s.bassConfidence = follow(s.bassConfidence, now, now > s.bassConfidence ? 0.02f : kConfidenceFall, dt_);
    }

    void findChord(Out& out) {
        State& s = state_;
        std::array<float, 12> raw{};
        float tones = 0.0f;
        float all = 0.0f;
        for (int i = 0; i < peakCount_; i++) {
            const Peak& p = peaks_[at(i)];
            if (p.hz < kChordLowHz || p.amp < 0.01f * top_) continue;
            // An overtone is not a note. Every lower peak this could be the h-th partial of is expected to give it
            // 1/h of its own level, a bright tone's share; only what stands above that counts.
            float expected = 0.0f;
            for (int j = 0; j < i; j++) {
                const Peak& q = peaks_[at(j)];
                const float ratio = p.hz / q.hz;
                if (ratio < 1.8f) break;
                const float h = std::round(ratio);
                if (h > 12.0f || std::fabs(p.hz - h * q.hz) > std::min(0.02f * p.hz, 0.3f * h * binHz_) + 0.3f * binHz_) continue;
                expected = std::max(expected, q.amp / h);
            }
            const float own = clamp01(1.0f - expected * expected / (p.amp * p.amp));
            const float midi = midiOf(p.hz) - s.tuning;
            const float off = std::fabs(midi - std::round(midi));
            // Compressed, so a quiet third counts beside a loud root. A peak between two semitones is no note's.
            raw[at(wrap12(static_cast<int>(std::lround(midi))))] +=
                std::log1p(20.0f * p.amp / top_) / 3.0445f * own * p.tone * p.lasts * clamp01(1.0f - 2.5f * (off - 0.2f));
            tones += p.amp * p.amp * p.tone;
            all += p.amp * p.amp;
        }
        // One class in many octaves is still one note.
        float top = 0.0f;
        for (float& r : raw) {
            r = std::min(r, 1.5f);
            top = std::max(top, r);
        }
        if (top > 0.05f) {
            // A hop that is mostly drum says little about the chord, and moves it little.
            const float step = (1.0f - std::exp(-dt_ / kChordSmooth)) * tones / all;
            for (size_t i = 0; i < 12; i++) s.chroma[i] += step * (raw[i] / top - s.chroma[i]);
        }

        // The cosine between the chroma and each chord's notes, all of them equally loud.
        float power = 1e-9f;
        for (float c : s.chroma) power += c * c;
        const int bass = s.note < 0 ? -1 : classOf(s.pitch);
        int bestRoot = 0;
        int bestShape = 0;
        float best = -1.0f;
        float current = -1.0f;
        for (int i = 0; i < static_cast<int>(kShapes.size()); i++) {
            const Shape& shape = kShapes[at(i)];
            const float scale = 1.0f / std::sqrt(power * static_cast<float>(shape.count));
            for (int root = 0; root < 12; root++) {
                float dot = 0.0f;
                for (int n = 0; n < shape.count; n++) dot += s.chroma[at((root + shape.notes[at(n)]) % 12)];
                float fit = dot * scale - shape.handicap;
                if (root == bass) fit += kBassBonus * s.bassConfidence;
                if (fit > best) {
                    best = fit;
                    bestRoot = root;
                    bestShape = i;
                }
                if (root == s.root && i == s.shape) current = fit;
            }
        }
        // The time counts against the held chord, whichever other leads: two that share notes swap the lead.
        if (best > kChordFits && best > current + kChordMargin) {
            s.against += dt_;
            if (s.against >= kChordHold) {
                if (bestRoot != s.root || s.shape < 0 || kShapes[at(bestShape)].quality != kShapes[at(s.shape)].quality) out.changed = 1.0f;
                s.root = bestRoot;
                s.shape = bestShape;
                s.against = 0.0f;
                current = best;
            }
        } else {
            s.against = 0.0f;
        }
        s.chordConfidence = follow(s.chordConfidence, clamp01((current - 0.7f) / 0.28f), kConfidenceFall, dt_);
    }

    float dt_ = 512.0f / 48000.0f;
    float binHz_ = 48000.0f / 4096.0f;
    int last_ = 2;     // the highest bin a peak is looked for in
    int lowBins_ = 0;  // how many bins of the past are kept
    int lag_ = 1;      // hops
    std::vector<Peak> peaks_;
    int peakCount_ = 0;
    float top_ = 0.0f;
    float lowTop_ = 0.0f;
    std::vector<float> past_;  // the low bins of the last `lag_` hops, a ring
    int pastHead_ = 0;
    int pastCount_ = 0;
    State state_;
};

}  // namespace geode::sound::ops
