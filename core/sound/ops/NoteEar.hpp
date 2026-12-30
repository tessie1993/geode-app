#pragma once
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <span>
#include <vector>

#include "sound/ops/Spectrum.hpp"

// NoteEar: for each of 73 keys, how likely it sounds now, and how likely it was struck just now.
//
//   long and short spectrum ─► four maps on a pitch axis, a third of a semitone a cell ─► a small trained net, the same
//     one at every key ─► `sounding` and `struck`, 0..1 a key
//
// Why trained. A key's overtones lie on other keys: a lone C2 lights C3, G3, C4 and E4 too. Rules that add up overtones
// and take the best one away (Klapuri 2006) or fit overtone templates (NNLS) have to guess how loud each overtone of an
// unknown instrument should be. Frame by frame on three songs of real instruments with drums, those two got an F of 0.51
// and 0.59 of the keys, the net 0.77. On recordings it never saw: 0.75 on five songs, 0.88 on twenty guitar pieces,
// where Spotify's Basic Pitch, 0.1 s behind the sound, gets 0.59 and 0.84.
//
// The net sees no absolute pitch and no absolute level, and the keys follow the music's own tuning (findTuning): the same
// 77 cells around every key (its own overtones, the keys it could be an overtone of, a little of the past), each in dB
// under the loudest tone of the last seconds. So it cannot learn a favourite key, and volume does not change its answer.
//
// The weights (NoteEarWeights.inc) were trained for this app: on synthetic pieces of our own, pieces put together from
// single recorded notes (NSynth, SYN-SE1), guitar recordings (GuitarSet), songs (BabySlakh) and drum recordings (Groove),
// all CC BY 4.0 and named in THIRD_PARTY_NOTICES.
namespace geode::sound::ops {

class NoteEar {
public:
    static constexpr int kKeys = 73;     // E1 to E7
    static constexpr int kLowestKey = 28;  // as a MIDI note: 41 Hz, the lowest string of a bass

    struct Peak {
        float hz = 0.0f;
        float amp = 0.0f;   // a full-scale sine reads 1
        float tone = 0.0f;  // 0..1, how much its top looks like one steady tone
        float rise = 0.0f;  // how many times the floor around it
    };

    std::array<float, kKeys> sounding{};
    std::array<float, kKeys> struck{};

    void configure(const SpectrumSpec& longSpec, const SpectrumSpec& shortSpec) {
        long_ = longSpec;
        short_ = shortSpec;
        from_ = std::max(2, static_cast<int>(std::ceil(30.0f / long_.binHz())));
        to_ = std::min(long_.bins() - 4, static_cast<int>(std::min(10500.0f, 0.45f * long_.rate) / long_.binHz()));
        half_ = std::max(12, static_cast<int>(std::lround(150.0f / long_.binHz())));
        floor_.assign(static_cast<size_t>(long_.bins()), 0.0f);
        // The net was trained on hops of 11 ms, so its look back is counted in seconds.
        for (size_t i = 0; i < kLags.size(); i++) lagHops_[i] = std::max(1, static_cast<int>(std::lround(kLags[i] * kTrainedHop / long_.dt)));
        past_.assign(static_cast<size_t>(lagHops_[1] + 1), {});
        thought_.assign(static_cast<size_t>(lagHops_.back() + 1), {});
        forget_ = std::exp(-long_.dt / 4.0f);
        reset();
    }

    void reset() {
        std::fill(past_.begin(), past_.end(), Maps{});
        std::fill(thought_.begin(), thought_.end(), Thought{});
        at_ = 0;
        peakCount_ = 0;
        loudest_ = 0.0f;
        listenAnew();
        sounding = {};
        struck = {};
    }

    // Once a hop, both spectra scaled so that a full-scale sine reads 1.
    void step(const float* longMag, const float* shortMag) {
        if (to_ <= from_) return;
        at_++;
        draw(longMag, shortMag, past_[at_ % past_.size()]);
        think();
    }

    std::span<const Peak> peaks() const { return {peaks_.data(), static_cast<size_t>(peakCount_)}; }
    // The loudest tone of the last seconds, what every level is measured against.
    float loudest() const { return loudest_; }
    // The pitch of a key as this music is tuned, a MIDI note with its fraction.
    float pitchOf(int key) const { return static_cast<float>(kLowestKey + key) + detune_; }
    float detune() const { return detune_; }
    // A new song's level and tuning are its own.
    void newSong() {
        loudest_ = 0.0f;
        listenAnew();
    }

private:
    static constexpr int kPerKey = 3;
    static constexpr float kLowestCell = 16.0f;  // the maps go an octave under the lowest key ...
    static constexpr int kCells = (124 - 16) * kPerKey + 1;  // ... and two over the highest
    static constexpr int kPeaks = 96;
    static constexpr float kTrainedHop = 512.0f / 46000.0f;
    static constexpr std::array<int, 4> kLags = {2, 4, 8, 16};  // of the trained hop

    enum Map { kLong, kTone, kShort, kFloor, kMaps };

    // A map in three rows, one for each third of a semitone, so that one cell of every key lies side by side in memory.
    // Room on both sides reads as nothing there.
    static constexpr int kRoom = 48;
    static constexpr int kRow = kRoom + kCells / kPerKey + 1 + kRoom;
    struct Maps {
        std::array<std::array<std::array<float, kRow>, kPerKey>, kMaps> row{};
        void set(int map, int cell, float v) { row[static_cast<size_t>(map)][static_cast<size_t>(cell % kPerKey)][static_cast<size_t>(kRoom + cell / kPerKey)] = v; }
        // The cells `offset` from each key's own, for key 0 on.
        const float* keys(int map, int offset) const {
            const int cell = (kLowestKey - static_cast<int>(kLowestCell)) * kPerKey + offset + kRoom * kPerKey;
            return row[static_cast<size_t>(map)][static_cast<size_t>(cell % kPerKey)].data() + cell / kPerKey;
        }
    };

#include "sound/ops/NoteEarWeights.inc"

    // What the net's first half thinks of each key, kept for its look back and its look at other keys.
    static constexpr int kAround = 24;
    struct Thought {
        std::array<std::array<float, kAround + kKeys + kAround>, kHidden2> of{};
    };

    // Not all music is tuned to A = 440 Hz: old records, tapes at another speed, A = 432. The net knows the keys' own places
    // only, and 20 cents beside them it loses a third of the notes, 32 cents three quarters. So the keys move to where
    // the music's tones are: the mean of how far each clear tone lies from its nearest key, taken around the circle, since
    // half a key too high is half a key too low. Slides and noise point everywhere and leave it where it was.
    static constexpr float kTuneSeconds = 6.0f;   // it remembers so long
    static constexpr float kTuneAfter = 8.0f;     // clear tones heard, as loud as the loudest, before it is trusted
    static constexpr float kTuneAgree = 0.3f;     // 0..1 how much they must agree
    static constexpr float kTuneStep = 0.04f;     // semitones: a smaller difference moves nothing
    static constexpr float kTuneOver = 0.6f;      // past half a key it may go so far before the next key takes over

    void listenAnew() {
        east_ = north_ = heard_ = 0.0f;
        tuneTo(0.0f);
    }

    void tuneTo(float semitones) {
        detune_ = semitones;
        for (int i = 0; i < kCells; i++) hz_[static_cast<size_t>(i)] = 440.0f * std::exp2((kLowestCell + detune_ + static_cast<float>(i) / kPerKey - 69.0f) / 12.0f);
    }

    void findTuning() {
        const float keep = std::exp(-long_.dt / kTuneSeconds);
        east_ *= keep;
        north_ *= keep;
        heard_ *= keep;
        for (const Peak& p : peaks()) {
            // Lower, the bins are too wide to tell; higher, most tones are overtones that lie beside the keys.
            if (p.hz < 110.0f || p.hz > 2000.0f || p.tone < 0.7f || p.rise < 8.0f) continue;
            const float weight = level(p.amp) * level(p.amp);
            const float turn = 6.2831853f * 12.0f * std::log2(p.hz / 440.0f);
            east_ += weight * std::cos(turn);
            north_ += weight * std::sin(turn);
            heard_ += weight;
        }
        const float agree = std::sqrt(east_ * east_ + north_ * north_);
        if (!(heard_ > kTuneAfter) || agree < kTuneAgree * heard_) return;
        float to = std::atan2(north_, east_) / 6.2831853f;
        to += std::round(detune_ - to);
        if (std::fabs(to) > kTuneOver) to -= std::round(to);
        if (std::fabs(to - detune_) > kTuneStep) tuneTo(to);
    }

    static float lobe(float d) {
        d = std::fabs(d);
        if (d < 1e-3f) return 1.0f;
        if (std::fabs(d - 1.0f) < 1e-3f) return 0.5f;
        return std::fabs(std::sin(3.14159265f * d) / (3.14159265f * d * (1.0f - d * d)));
    }
    // log2 within 0.01, 0.06 dB.
    static float roughLog2(float x) {
        const uint32_t u = std::bit_cast<uint32_t>(x);
        const float m = std::bit_cast<float>((u & 0x7fffffu) | 0x3f800000u);
        return static_cast<float>(static_cast<int>(u >> 23) - 127) + (-0.33582878f * m + 2.0f) * m - 1.65871022f;
    }
    // 1 at the loudest tone, 0 at 60 dB under it.
    float level(float amp) const { return std::clamp(1.0f + (6.0206f / 60.0f) * roughLog2(std::max(amp, 1e-12f) / loudest_), 0.0f, 1.2f); }
    static size_t loudnessStep(float m) { return std::bit_cast<uint32_t>(m > 1e-10f ? std::min(m, 1e10f) : 1e-10f) >> 20; }

    // The floor between the tones, as in Partials: the 30th percentile of the bins around each.
    void findFloor(const float* mag) {
        counts_.fill(0);
        const int last = long_.bins() - 1;
        int lo = std::max(1, from_ - half_);
        int hi = lo - 1;
        size_t at = 0;
        int under = 0;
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
            floor_[static_cast<size_t>(k)] = std::bit_cast<float>((static_cast<uint32_t>(at) << 20) + (1u << 19));
        }
    }

    void findPeaks(const float* mag) {
        peakCount_ = 0;
        for (int k = from_; k <= to_ && peakCount_ < kPeaks; k++) {
            const float m = mag[k];
            if (!(m > 0.001f * loudest_) || !(m > mag[k - 1] && m >= mag[k + 1]) || m < 2.0f * floor_[static_cast<size_t>(k)]) continue;
            // The exact pitch from the bin beside (Grandke 1983, see Partials).
            const int way = mag[k + 1] > mag[k - 1] ? 1 : -1;
            const float a = mag[k + way] / m;
            const float off = static_cast<float>(way) * std::clamp((2.0f * a - 1.0f) / (a + 1.0f), 0.0f, 0.5f);
            const float amp = m / lobe(off);
            float wrong = 0.0f;
            float all = 0.0f;
            for (int d = -2; d <= 2; d++) {
                const float e = mag[k + d] - amp * lobe(static_cast<float>(d) - off);
                wrong += e * e;
                all += mag[k + d] * mag[k + d];
            }
            peaks_[static_cast<size_t>(peakCount_++)] = {(static_cast<float>(k) + off) * long_.binHz(), amp,
                                                         std::clamp(1.2f - 2.0f * std::sqrt(wrong / all), 0.0f, 1.0f),
                                                         m / floor_[static_cast<size_t>(k)]};
        }
    }

    static float between(const float* mag, float x, int bins) {
        const int k = std::min(static_cast<int>(x), bins - 2);
        return mag[k] + (x - static_cast<float>(k)) * (mag[k + 1] - mag[k]);
    }

    void draw(const float* l, const float* s, Maps& maps) {
        float top = 0.0f;
        for (int k = from_; k <= to_; k++) top = std::max(top, l[k]);
        if (!(top < 1e10f)) top = 0.0f;  // a broken spectrum must not stay as the reference
        loudest_ = std::max({top, loudest_ * forget_, 1e-5f});
        findFloor(l);
        findPeaks(l);
        findTuning();
        tone_.fill(0.0f);
        for (int i = 0; i < peakCount_; i++) {
            const Peak& p = peaks_[static_cast<size_t>(i)];
            const float v = level(p.amp) * p.tone;
            const float pos = (69.0f + 12.0f * std::log2(p.hz / 440.0f) - kLowestCell - detune_) * kPerKey;
            const int c = static_cast<int>(std::floor(pos));
            const float f = pos - static_cast<float>(c);
            if (c >= 0 && c < kCells) tone_[static_cast<size_t>(c)] = std::max(tone_[static_cast<size_t>(c)], v * (1.0f - f));
            if (c + 1 >= 0 && c + 1 < kCells) tone_[static_cast<size_t>(c + 1)] = std::max(tone_[static_cast<size_t>(c + 1)], v * f);
        }
        for (int i = 0; i < kCells; i++) {
            const float x = hz_[static_cast<size_t>(i)] / long_.binHz();
            const float y = hz_[static_cast<size_t>(i)] / short_.binHz();
            // High up a cell is wider than a bin: its loudest one.
            float a = between(l, x, long_.bins());
            const int hi = std::min(static_cast<int>(x * 1.00967f), long_.bins() - 1);
            for (int k = static_cast<int>(std::ceil(x * 0.99042f)); k <= hi; k++) a = std::max(a, l[k]);
            maps.set(kLong, i, level(a));
            maps.set(kTone, i, tone_[static_cast<size_t>(i)]);
            maps.set(kShort, i, level(between(s, y, short_.bins())));
            maps.set(kFloor, i, level(floor_[static_cast<size_t>(std::clamp(static_cast<int>(x), from_, to_))]));
        }
    }

    static void add(float* to, const float* x, float w, int n) {
        for (int i = 0; i < n; i++) to[i] += w * x[i];
    }

    void think() {
        const Maps& now = past_[at_ % past_.size()];
        std::array<std::array<float, kKeys>, kHidden1> first;
        for (size_t h = 0; h < kHidden1; h++) first[h].fill(kBias1[h]);
        for (size_t f = 0; f < kLooks.size(); f++) {
            const Look& look = kLooks[f];
            const size_t back = look.lag == 0 ? 0 : static_cast<size_t>(lagHops_[look.lag == kLags[0] ? 0 : 1]);
            const Maps& maps = back == 0 ? now : past_[(at_ - back) % past_.size()];
            const float* x = maps.keys(look.map, look.offset);
            for (size_t h = 0; h < kHidden1; h++) add(first[h].data(), x, kWeight1[h][f], kKeys);
        }
        for (auto& row : first) {
            for (float& v : row) v = std::max(v, 0.0f);
        }
        Thought& z = thought_[at_ % thought_.size()];
        for (size_t h = 0; h < kHidden2; h++) {
            float* row = z.of[h].data() + kAround;
            std::fill_n(row, kKeys, kBias2[h]);
            for (size_t j = 0; j < kHidden1; j++) add(row, first[j].data(), kWeight2[h][j], kKeys);
            for (int i = 0; i < kKeys; i++) row[i] = std::max(row[i], 0.0f);
        }
        std::array<std::array<float, kKeys>, kHidden3> third;
        for (size_t h = 0; h < kHidden3; h++) third[h].fill(kBias3[h]);
        size_t w = 0;
        for (const Near& near : kNear) {
            size_t back = 0;
            for (size_t i = 0; i < kLags.size(); i++) {
                if (near.lag == kLags[i]) back = static_cast<size_t>(lagHops_[i]);
            }
            const Thought& t = thought_[(at_ - back) % thought_.size()];
            for (size_t j = 0; j < kHidden2; j++, w++) {
                const float* x = t.of[j].data() + kAround + near.keys;
                for (size_t h = 0; h < kHidden3; h++) add(third[h].data(), x, kWeight3[h][w], kKeys);
            }
        }
        for (auto& row : third) {
            for (float& v : row) v = std::max(v, 0.0f);
        }
        for (int out = 0; out < 2; out++) {
            auto& y = out == 0 ? sounding : struck;
            y.fill(kBias4[static_cast<size_t>(out)]);
            for (size_t h = 0; h < kHidden3; h++) add(y.data(), third[h].data(), kWeight4[static_cast<size_t>(out)][h], kKeys);
            for (float& v : y) v = 1.0f / (1.0f + std::exp(-v));
        }
    }

    float detune_ = 0.0f;  // semitones the music lies over A = 440 Hz
    float east_ = 0.0f;
    float north_ = 0.0f;
    float heard_ = 0.0f;
    SpectrumSpec long_;
    SpectrumSpec short_;
    std::array<float, kCells> hz_{};
    std::array<float, kCells> tone_{};
    std::vector<float> floor_;
    std::array<int, 2048> counts_{};
    std::array<Peak, kPeaks> peaks_{};
    int peakCount_ = 0;
    int from_ = 0, to_ = 0, half_ = 0;
    std::array<int, kLags.size()> lagHops_{};
    std::vector<Maps> past_;
    std::vector<Thought> thought_;
    size_t at_ = 0;  // hops drawn, far under a wrap in any session
    float loudest_ = 0.0f;
    float forget_ = 1.0f;
};

}  // namespace geode::sound::ops
