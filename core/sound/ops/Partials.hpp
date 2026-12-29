#pragma once
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <vector>

#include "sound/Stages.hpp"
#include "sound/ops/Spectrum.hpp"

// Partials: the single tones a sound is made of (a note's fundamental and its overtones), found in the long
// spectrum and followed from hop to hop, each in a slot of its own, so a visual can tie one object to one tone.
//
//   |X| 50 Hz–5 kHz ─► local peaks over the local floor ─► exact pitch and loudness ─► is it shaped like a tone?
//     ─► joined to last hop's tracks by pitch ─► born after three hops, faded out when gone ─► 16 fixed slots
//
// Exact pitch. A 4096 spectrum's bins are ~11 Hz apart, a whole tone at 100 Hz, but a steady tone under a Hann
// window always lights its bins in the same proportions: if the bin beside the peak holds `a` times the peak, the
// tone sits (2a - 1) / (a + 1) bins toward it (Grandke 1983). That is exact, where the usual parabola through
// three bins is off by up to 3 cents at 110 Hz, and it needs no phase, so the engine's magnitudes are enough.
// Either side bin gives the same answer for a lone tone. The larger is the better one in noise, but beside a close
// neighbour (two notes a semitone apart) the neighbour's own lobe spills into the bin between them, so there the
// bin on the FAR side is used: 0.7 cents of error instead of 7 for a semitone at 440 Hz. The loudness is then the
// peak bin over what the window leaves of a tone that far off its centre, so it does not wobble as a pitch slides.
//
// Is it a tone? Noise and drums have peaks too. A tone stands far over the floor around it, and the five bins at
// its top have the window's own shape. Both are asked strictly before a track is born and loosely to carry one on,
// since a vibrato smears a tone that is certainly there.
//
// Following (McAulay & Quatieri 1986, with slots). A track expects its tone where its slide is taking it and takes
// the peak nearest in pitch, loudness deciding between two at much the same distance; the best fits are settled
// first. When two tones cross they are one peak for a moment: one track keeps it, the other coasts on its slide and
// finds its own tone on the far side, so they do not trade slots. A slot is never handed on until it has faded to
// nothing, and nothing but its own tone moves a track.
//
// What it cannot do. Two tones closer than about two bins (~23 Hz at 48 kHz) are one peak in this spectrum, so a
// semitone below about 440 Hz reads as one tone between the two, and a step to a note that near reads as a slide of
// one tone. Tones that cross so slowly that they are one peak for longer than the hold (under about 5 semitones a
// second) lose one track, and it is born again on the far side. The window's centre is ~45 ms old, so is every pitch.
//
//   T. Grandke, "Interpolation algorithms for discrete Fourier transforms of weighted signals", IEEE TIM, 1983.
//   R. J. McAulay, T. F. Quatieri, "Speech analysis/synthesis based on a sinusoidal representation", IEEE TASSP, 1986.
namespace geode::sound::ops {

class Partials {
public:
    static constexpr int kSlots = 16;

    static constexpr float kLowHz = 50.0f;
    static constexpr float kHighHz = 5000.0f;
    // Quieter than this is no tone, whatever the music: -80 dBFS, under the engine's own silence.
    static constexpr float kFloorAmp = 1e-4f;
    // ... nor is anything this far (-40 dB) under the loudest tone of the last seconds. Half of either still
    // carries a track on.
    static constexpr float kFloorShare = 0.01f;
    // How many times the floor around it a peak must be: to be born, to keep a track beyond doubt, and to carry one
    // on for the moment. White noise reaches the second about once a second in the whole band, the first never, the
    // third all the time.
    static constexpr float kBirthRise = 10.0f;
    static constexpr float kLikelyRise = 5.0f;
    static constexpr float kHoldRise = 2.5f;
    // This far over the floor (26 dB) no noise ever is, so the shape is not asked: a wide vibrato's overtones sweep
    // several bins within one window, and two tones too close to part beat, and neither has a lone tone's shape.
    static constexpr float kSureRise = 20.0f;
    // How far a peak's bins may be from the window's shape to be born, and to be beyond doubt: the rms
    // of the difference over their own.
    static constexpr float kBirthMisfit = 0.05f;
    static constexpr float kLikelyMisfit = 0.15f;
    // Seen this long before it is born: three hops at 44.1 and 48 kHz, two at 22.05.
    static constexpr float kConfirmSeconds = 0.02f;
    // Beside a tone already followed, wait longer: two close tones beat, and their one peak splits for a moment.
    static constexpr float kCrowdedConfirmSeconds = 0.1f;
    static constexpr float kCrowdedBins = 3.0f;
    static constexpr float kCrowdedSemitones = 0.7f;
    // A tone that is gone fades over this long, and may be picked up again meanwhile.
    static constexpr float kHoldSeconds = 0.12f;
    static constexpr float kRiseSeconds = 0.03f;
    // Carried on by loose peaks alone for this long, it is no tone any more: it fades. A vibrato's tone is sharp
    // again at each turn of its pitch, every ~80 ms, and so are two that beat; a peak of noise is not.
    static constexpr float kDoubtSeconds = 0.2f;
    // How far a tone may land from where it was expected: half a semitone in a 512-sample hop at 48 kHz, scaled to
    // the hop, never enough to reach the next note; and a fifth of a bin, for the pitch's own error down low.
    static constexpr float kReachPerSecond = 0.5f / (512.0f / 48000.0f);
    static constexpr float kReachMost = 0.6f;
    static constexpr float kReachBins = 0.2f;
    // The steepest slide a track is carried on along, semitones a second: a 6 Hz vibrato half a semitone deep.
    static constexpr float kSlideMost = 20.0f;
    // How far a peak shared with a close tone moves where its track expects to be, each hop.
    static constexpr float kBeatPull = 0.1f;
    // A new tone twice as loud as the faintest track takes a slot from it when all are in use.
    static constexpr float kEvict = 2.0f;
    // The loudest tone is forgotten over this long.
    static constexpr float kLoudestSeconds = 4.0f;

    // Every array is by slot. A slot belongs to one tone from its birth until it has faded to nothing.
    struct Out {
        std::array<float, kSlots> hz{};      // the tone's frequency, 50..5000; the last one heard while it fades; 0 when empty
        std::array<float, kSlots> pitch{};   // the same as a MIDI note, 31.3..111.1 (69 = 440 Hz); 0 when empty
        // Loudness 0..1 against the loudest tone of the last seconds, as heard: every 10 dB under it halves the
        // level. Rises over ~30 ms from a birth and falls to 0 over the 0.12 s fade, so a slot never pops.
        std::array<float, kSlots> level{};
        std::array<float, kSlots> age{};     // seconds since its birth, 0 on the birth's own hop and when empty
        std::array<bool, kSlots> active{};   // the slot holds a tone, sounding or fading
        std::array<bool, kSlots> birth{};    // true for the one hop a tone takes the slot
        int count = 0;                       // tones sounding now, 0..16 (a fading one is not counted)
        float tonalness = 0.0f;              // 0..1: the share of the band's power on the tones followed
    };

    void configure(const SpectrumSpec& spec) {
        spec_ = spec;
        binHz_ = spec.binHz();
        // Two bins either side of a peak are read.
        from_ = std::max(2, static_cast<int>(std::ceil(kLowHz / binHz_)));
        to_ = std::min(spec.bins() - 3, static_cast<int>(kHighHz / binHz_));
        // The floor's neighbourhood: wide enough that a tone's own four bins are a small part of it.
        half_ = std::max(12, static_cast<int>(std::lround(150.0f / binHz_)));
        floor_.assign(static_cast<size_t>(std::max(0, to_ - from_) + 1), 0.0f);
        reach_ = std::min(kReachMost, kReachPerSecond * spec.dt);
        ampStep_ = 1.0f - std::exp(-spec.dt / 0.015f);
        slideStep_ = 1.0f - std::exp(-spec.dt / 0.03f);
        toneStep_ = 1.0f - std::exp(-spec.dt / 0.05f);
        forget_ = std::exp(-spec.dt / kLoudestSeconds);
        reset();
    }

    void reset() {
        tracks_ = {};
        waitingCount_ = 0;
        peakCount_ = 0;
        loudest_ = 0.0f;
        tonalness_ = 0.0f;
    }

    // Another song on the same stream. A tone still in its slot plays on or fades as it would, but loudness is measured
    // against the loudest of those from here on, so a quieter song is not held against the last one's.
    void newSong() {
        loudest_ = 0.0f;
        for (const Track& t : tracks_) loudest_ = std::max(loudest_, t.amp);
    }

    // A silent hop fades every tone out (none is born) and holds the loudness reference.
    void step(const float* mag, bool silent, Out& out) {
        const float dt = spec_.dt;
        peakCount_ = 0;
        float share = 0.0f;
        for (Track& t : tracks_) {
            t.born = false;
            t.resting = false;
            t.peak = -1;
        }
        if (silent || to_ <= from_) {
            waitingCount_ = 0;
        } else {
            findPeaks(mag);
            match();
        }
        for (Track& t : tracks_) {
            if (t.used) advance(t, dt);
        }
        if (!silent && to_ > from_) {
            births(dt);
            share = trackedShare(mag);
        }
        // A broken spectrum (an Inf, a NaN) has no share, and one taken in would never leave the smoothing.
        if (std::isfinite(share)) tonalness_ += (share - tonalness_) * toneStep_;
        write(silent, out);
    }

private:
    static constexpr int kPeaks = 48;  // the loudest peaks of a hop, 16 to follow and room for those that fail

    struct Peak {
        int bin = 0;
        float hz = 0.0f;
        float pitch = 0.0f;
        float amp = 0.0f;
        bool tone = false;    // strict enough to be born
        bool likely = false;  // ... to keep a track beyond doubt
        bool taken = false;
    };
    struct Track {
        bool used = false;
        bool resting = false;  // emptied on this hop: shown empty once before it is given away
        bool leaving = false;  // in doubt too long, or its slot is wanted: fades and follows nothing
        bool born = false;
        int peak = -1;  // this hop's, -1 when it was not found
        float hz = 0.0f;
        float pitch = 0.0f;
        float expected = 0.0f;  // the pitch, carried on along the slide while it is not found
        float slide = 0.0f;     // semitones a second, smoothed
        float amp = 0.0f;
        float age = 0.0f;
        float doubt = 0.0f;  // seconds since its peak last had a tone's shape
        float missing = 0.0f;
        float presence = 0.0f;  // 0..1, the fade in and out
    };
    // A peak on its way to being born.
    struct Waiting {
        float pitch = 0.0f;
        float seen = 0.0f;
        int peak = -1;       // this hop's peak
        bool done = false;   // born, or joined to a newer peak
        bool asked = false;  // no slot was free for it this hop
    };

    static constexpr float kPi = 3.14159265f;

    // What a Hann window leaves of a tone `d` bins from a bin's centre, for |d| < 1: 1 at 0.
    static float lobe(float d) {
        if (std::fabs(d) < 1e-3f) return 1.0f;
        return std::sin(kPi * d) / (kPi * d * (1.0f - d * d));
    }

    // The floor between the tones: the 30th percentile of the bins around each bin. Low in the order, because a
    // chord's lobes can fill half the bins; under noise it is a fixed share of the noise's level. The bins are
    // counted by loudness in eighths of an octave (a float's exponent and its first three fraction bits), and the
    // count slides along with its percentile (Huang's running median), several times cheaper than sorting each one.
    void findFloor(const float* mag) {
        counts_.fill(0);
        const int last = spec_.bins() - 1;
        int lo = std::max(1, from_ - half_);
        int hi = lo - 1;
        size_t at = 0;
        int under = 0;  // counted below `at`
        for (int k = from_; k <= to_; k++) {
            for (; hi < std::min(last, k + half_); hi++) {
                const size_t step = loudnessStep(mag[hi + 1]);
                counts_[step]++;
                if (step < at) under++;
            }
            for (; lo < k - half_; lo++) {
                const size_t step = loudnessStep(mag[lo]);
                counts_[step]--;
                if (step < at) under--;
            }
            const int rank = (hi - lo + 1) * 3 / 10;
            while (under > rank) under -= counts_[--at];
            while (under + counts_[at] <= rank) under += counts_[at++];
            floor_[static_cast<size_t>(k - from_)] = std::bit_cast<float>((static_cast<uint32_t>(at) << 20) + (1u << 19));
        }
    }
    // Never past the table: a magnitude is held between -200 dBFS, where nothing is a tone, and far over full scale.
    static size_t loudnessStep(float m) { return std::bit_cast<uint32_t>(m > 1e-10f ? std::min(m, 1e10f) : 1e-10f) >> 20; }
    float floorAt(int k) const { return floor_[static_cast<size_t>(k - from_)]; }

    // How strongly peaks two to four bins away on one side (`way` -1 or 1) spill toward bin k. A Hann lobe falls
    // with the cube of the distance.
    static float spill(const float* mag, int k, int way, int bins) {
        float sum = 0.0f;
        for (int d = 2; d <= 4; d++) {
            const int j = k + way * d;
            if (j < 1 || j > bins - 2) break;
            if (mag[j] > mag[j - 1] && mag[j] >= mag[j + 1]) sum += mag[j] / static_cast<float>(d * d * d);
        }
        return sum;
    }

    void findPeaks(const float* mag) {
        findFloor(mag);
        const float least = std::max(0.5f * kFloorAmp, 0.5f * kFloorShare * loudest_);
        for (int k = from_; k <= to_; k++) {
            const float m = mag[k];
            if (!(m >= least && m < 1e10f) || !(m > mag[k - 1] && m >= mag[k + 1])) continue;
            const float rise = m / floorAt(k);
            if (rise < kHoldRise) continue;
            const float below = spill(mag, k, -1, spec_.bins());
            const float above = spill(mag, k, 1, spec_.bins());
            // The side bin to read the pitch from: the larger, or the far one from a neighbour that matters.
            int way = mag[k + 1] > mag[k - 1] ? 1 : -1;
            const bool close = std::max(below, above) > 0.005f * m;
            if (close) way = below > above ? 1 : -1;
            const float a = mag[k + way] / m;
            const float off = std::clamp(static_cast<float>(way) * (2.0f * a - 1.0f) / (a + 1.0f), -0.6f, 0.6f);
            Peak p;
            p.bin = k;
            p.amp = m / lobe(off);
            p.hz = (static_cast<float>(k) + off) * binHz_;
            if (!(p.hz >= kLowHz && p.hz <= kHighHz)) continue;
            const float wrong = rise >= kSureRise ? 0.0f : rise < kLikelyRise ? 1.0f : misfit(mag, k, off, p.amp, close ? way : 0);
            p.likely = rise >= kLikelyRise && wrong <= kLikelyMisfit;
            p.tone = p.amp >= 2.0f * least && rise >= kBirthRise && wrong <= kBirthMisfit;
            keep(p);
        }
        for (int i = 0; i < peakCount_; i++) peaks_[i].pitch = 69.0f + 12.0f * std::log2(peaks_[i].hz / 440.0f);
    }

    // How far a peak's top is from the window's shape, 0 a perfect tone. `side` leaves out the bins toward a
    // close neighbour, which are partly its.
    static float misfit(const float* mag, int k, float off, float amp, int side) {
        // The window's shape (lobe) at five points a bin apart: their sines are one sine, up to the sign.
        std::array<float, 5> shape = {0.0f, 0.5f, 1.0f, 0.5f, 0.0f};
        if (std::fabs(off) > 1e-3f) {
            const float s = std::sin(kPi * off) / kPi;
            for (int d = -2; d <= 2; d++) {
                const float x = static_cast<float>(d) - off;
                shape[static_cast<size_t>(d + 2)] = std::fabs(s / (x * (1.0f - x * x)));
            }
        }
        float wrong = 0.0f;
        float all = 0.0f;
        for (int d = -2; d <= 2; d++) {
            if (d * side < 0) continue;
            const float e = mag[k + d] - amp * shape[static_cast<size_t>(d + 2)];
            wrong += e * e;
            all += mag[k + d] * mag[k + d];
        }
        return std::sqrt(wrong / std::max(all, 1e-20f));
    }

    // Keeps the loudest kPeaks, in order of frequency; of two equally loud the lower stays.
    void keep(const Peak& p) {
        if (peakCount_ == kPeaks) {
            int weakest = 0;
            for (int i = 1; i < kPeaks; i++) {
                if (peaks_[i].amp <= peaks_[weakest].amp) weakest = i;
            }
            if (p.amp <= peaks_[weakest].amp) return;
            std::copy(peaks_.begin() + weakest + 1, peaks_.end(), peaks_.begin() + weakest);
            peakCount_--;
        }
        peaks_[peakCount_++] = p;
    }

    float reachAt(float hz) const {
        // A bin at this frequency, in semitones: 12 / ln 2 of its share of it.
        return reach_ + kReachBins * 17.31f * binHz_ / std::max(hz, kLowHz);
    }

    // Tracks to peaks, the closest fits first, so neither the order of slots nor of peaks decides.
    void match() {
        struct Pair {
            float cost;
            int slot;
            int peak;
        };
        std::array<Pair, kSlots * kPeaks> pairs;
        int count = 0;
        for (int s = 0; s < kSlots; s++) {
            const Track& t = tracks_[s];
            if (!t.used || t.leaving) continue;
            const float reach = reachAt(t.hz);
            for (int i = 0; i < peakCount_; i++) {
                const Peak& p = peaks_[i];
                if (p.pitch < t.expected - reach) continue;
                if (p.pitch > t.expected + reach) break;
                // A factor of four in loudness weighs as much as the whole reach: it only decides near ties.
                const float ratio = p.amp > t.amp ? p.amp / t.amp : t.amp / p.amp;
                pairs[count++] = {std::fabs(p.pitch - t.expected) / reach + std::min(1.0f, (ratio - 1.0f) / 3.0f), s, i};
            }
        }
        std::sort(pairs.begin(), pairs.begin() + count, [&](const Pair& a, const Pair& b) {
            if (a.cost != b.cost) return a.cost < b.cost;
            const Track& x = tracks_[a.slot];
            const Track& y = tracks_[b.slot];
            if (x.amp != y.amp) return x.amp > y.amp;
            if (x.hz != y.hz) return x.hz < y.hz;
            return a.peak != b.peak ? a.peak < b.peak : a.slot < b.slot;
        });
        for (int i = 0; i < count; i++) {
            Track& t = tracks_[pairs[i].slot];
            Peak& p = peaks_[pairs[i].peak];
            if (t.peak >= 0 || p.taken) continue;
            t.peak = pairs[i].peak;
            p.taken = true;
        }
    }

    void advance(Track& t, float dt) {
        t.age += dt;
        if (t.peak >= 0) {
            const Peak& p = peaks_[t.peak];
            t.doubt = p.likely ? 0.0f : t.doubt + dt;
            if (t.doubt > kDoubtSeconds) t.leaving = true;
            // While another track's tone is this close the two beat, and the peak's own moves say nothing: the slide
            // from before is kept, and the peak only leans on where the track expects to be.
            if (beating(t)) {
                t.expected += t.slide * dt + (p.pitch - t.expected) * kBeatPull;
            } else {
                if (t.missing == 0.0f) t.slide += (std::clamp((p.pitch - t.pitch) / dt, -kSlideMost, kSlideMost) - t.slide) * slideStep_;
                t.expected = p.pitch + t.slide * dt;
            }
            t.hz = p.hz;
            t.pitch = p.pitch;
            t.amp += (p.amp - t.amp) * ampStep_;
            t.missing = 0.0f;
            t.presence = std::min(1.0f, t.presence + dt / kRiseSeconds);
            return;
        }
        t.missing += dt;
        t.expected += t.slide * dt;
        t.presence = std::min(t.presence, 1.0f - t.missing / kHoldSeconds);
        if (t.presence <= 1e-3f) {
            t = Track{};
            t.resting = true;
        }
    }

    bool beating(const Track& me) const {
        return std::any_of(tracks_.begin(), tracks_.end(), [&](const Track& t) {
            return &t != &me && t.used && !t.leaving && std::fabs(t.hz - me.hz) < kCrowdedBins * binHz_;
        });
    }

    bool crowded(const Peak& p) const {
        return std::any_of(tracks_.begin(), tracks_.end(), [&](const Track& t) {
            return t.used && (std::fabs(t.hz - p.hz) < kCrowdedBins * binHz_ || std::fabs(t.pitch - p.pitch) < kCrowdedSemitones);
        });
    }

    void births(float dt) {
        // Peaks no track took, joined to the ones already waiting; one that misses a hop starts again.
        std::array<Waiting, kPeaks> now;
        int count = 0;
        for (int i = 0; i < peakCount_; i++) {
            const Peak& p = peaks_[i];
            if (p.taken) continue;
            Waiting w;
            w.pitch = p.pitch;
            w.peak = i;
            const float reach = reachAt(p.hz);
            int nearest = -1;
            float off = reach;
            for (int j = 0; j < waitingCount_; j++) {
                const float d = std::fabs(waiting_[j].pitch - p.pitch);
                if (!waiting_[j].done && d < off) {
                    off = d;
                    nearest = j;
                }
            }
            if (nearest >= 0) {
                w.seen = waiting_[nearest].seen + (p.tone ? dt : 0.0f);
                waiting_[nearest].done = true;
            }
            now[count++] = w;
        }
        // The loudest first; peaks lie in order of frequency, so of two equally loud the lower.
        int refused = 0;
        for (;;) {
            int best = -1;
            for (int i = 0; i < count; i++) {
                const Waiting& w = now[i];
                if (w.done || w.asked || !peaks_[w.peak].tone) continue;
                if (w.seen < (crowded(peaks_[w.peak]) ? kCrowdedConfirmSeconds : kConfirmSeconds)) continue;
                if (best < 0 || peaks_[w.peak].amp > peaks_[now[best].peak].amp) best = i;
            }
            if (best < 0) break;
            const auto slot = std::find_if(tracks_.begin(), tracks_.end(), [](const Track& t) { return !t.used && !t.resting; });
            if (slot == tracks_.end()) {
                makeRoom(peaks_[now[best].peak].amp, refused++);
                now[best].asked = true;
                continue;
            }
            const Peak& p = peaks_[now[best].peak];
            *slot = Track{};
            slot->used = true;
            slot->born = true;
            slot->peak = now[best].peak;
            slot->hz = p.hz;
            slot->pitch = p.pitch;
            slot->expected = p.pitch;
            slot->amp = p.amp;
            slot->presence = std::min(1.0f, dt / kRiseSeconds);
            now[best].done = true;
        }
        waitingCount_ = 0;
        for (int i = 0; i < count; i++) {
            if (now[i].done) continue;
            now[i].asked = false;
            waiting_[waitingCount_++] = now[i];
        }
    }

    // All slots in use and a louder tone waits: the faintest track starts to leave, unless enough already are.
    void makeRoom(float amp, int refused) {
        int leaving = 0;
        Track* faintest = nullptr;
        for (Track& t : tracks_) {
            if (t.leaving || t.missing > 0.0f) {
                leaving++;
            } else if (!faintest || t.amp < faintest->amp || (t.amp == faintest->amp && t.pitch > faintest->pitch)) {
                faintest = &t;
            }
        }
        if (leaving <= refused && faintest && amp > kEvict * faintest->amp) faintest->leaving = true;
    }

    // The power in the five bins at every sounding track's peak, each bin once, over the band's. NaN when the band's
    // is not finite.
    float trackedShare(const float* mag) {
        float all = 0.0f;
        for (int k = from_ - 2; k <= to_ + 2; k++) all += mag[k] * mag[k];
        std::array<int, kSlots> at;
        int n = 0;
        for (const Track& t : tracks_) {
            if (t.used && t.peak >= 0) at[n++] = peaks_[t.peak].bin;
        }
        std::sort(at.begin(), at.begin() + n);
        float on = 0.0f;
        int next = 0;
        for (int i = 0; i < n; i++) {
            for (int k = std::max(next, at[i] - 2); k <= at[i] + 2; k++) on += mag[k] * mag[k];
            next = at[i] + 3;
        }
        return all <= 1e-12f ? 0.0f : clamp01(on / all);
    }

    void write(bool silent, Out& out) {
        float top = 0.0f;
        for (const Track& t : tracks_) {
            if (t.used && t.peak >= 0) top = std::max(top, t.amp);
        }
        if (!silent) loudest_ = std::max(top, loudest_ * forget_);
        out.count = 0;
        for (int s = 0; s < kSlots; s++) {
            const Track& t = tracks_[s];
            out.hz[s] = t.hz;
            out.pitch[s] = t.pitch;
            // Ten dB for a halving is loudness as heard (Stevens): the amplitude to the power 0.6.
            out.level[s] = t.used && loudest_ > 0.0f ? clamp01(std::pow(t.amp / loudest_, 0.6f) * t.presence) : 0.0f;
            out.age[s] = t.age;
            out.active[s] = t.used;
            out.birth[s] = t.born;
            if (t.used && t.peak >= 0) out.count++;
        }
        out.tonalness = tonalness_;
    }

    SpectrumSpec spec_;
    float binHz_ = 11.7f;
    int from_ = 0;
    int to_ = 0;
    int half_ = 12;
    float reach_ = 0.5f;
    float ampStep_ = 1.0f;
    float slideStep_ = 1.0f;
    float toneStep_ = 1.0f;
    float forget_ = 1.0f;

    std::vector<float> floor_;  // from from_ to to_
    std::array<int, 2048> counts_{};
    std::array<Peak, kPeaks> peaks_{};
    int peakCount_ = 0;
    std::array<Track, kSlots> tracks_{};
    std::array<Waiting, kPeaks> waiting_{};
    int waitingCount_ = 0;
    float loudest_ = 0.0f;
    float tonalness_ = 0.0f;
};

}  // namespace geode::sound::ops
