#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <span>
#include <vector>

#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/NoteEar.hpp"
#include "sound/ops/NoteSet.hpp"
#include "sound/ops/Ports.hpp"

// Notes: what is played now, bass, chords and melody together, each note in a slot of its own from its start until it has
// faded. The musical twin of the drum detector, and what Arp and Glide read. It never reads a drum hit.
//
//   long and short spectrum ─► NoteEar: how likely each key sounds, and was just struck
//     ─► a note is born, held and let go with hysteresis ─► its exact pitch from its own overtones ─► 12 slots
//
//   port          width       meaning
//   in  longMag   n + 1       the long spectrum as the FFT leaves it, unscaled. Not read while the gate is closed
//   in  mag       n / 2 + 1   the short spectrum, a full-scale sine reading 1. Not read then either
//   in  flow      flow::      kSilent and kNewSong are read
//   out pitch, level, start, age, held    12 each     the note set, see NoteSet.hpp
//   out roll      73          how likely each key sounds, 0..1, the lowest E1 (MIDI 28): a live piano roll
//   out summary   4           Summary: how many notes are held; the lowest and the highest of them as MIDI notes, 0 with
//                             none; the strongest start of this hop
//
// How late: a note's start is told about 40 ms after it, once the long window holds enough of it; a bass note struck
// together with a chord up to 0.17 s after.
//
// How well, on recordings neither the net nor the thresholds below were made with: note starts get an F of 0.8 on a
// guitar or a synth alone, 0.7 with drums, 0.6 with drums, a pad and a bass, and only 0.33 in a dense song. Which keys
// sound, hop by hop, gets 0.84 to 0.91, and 0.72 in songs.
//
// What it cannot do. Two notes of the same key at once are one. A quiet note an octave or a twelfth over a loud one can
// be taken for its overtone, and a rich overtone for a note.
namespace geode::sound::ops {

class Notes final : public Operator {
public:
    enum Input { kLongMag, kMag, kFlow, kInputs };
    enum Output { kPitch, kLevel, kStart, kAge, kHeld, kRoll, kSummary, kOutputs };
    static_assert(static_cast<int>(kRoll) == static_cast<int>(notes::kChannels));
    enum Setting {
        kStartsAt,     // a key this likely is a note, 0..1: lower hears more notes, and more that are not there
        kStaysAbove,   // ... and it stays one down to this
        kSettings
    };
    enum Summary { kCount, kLowest, kHighest, kStrongest, kSummaryWidth };
    static constexpr int kSlots = notes::kSlots;
    static constexpr int kKeys = NoteEar::kKeys;

    // One this likely struck as well is born a little sooner, by so much.
    static constexpr float kStruck = 0.6f;
    static constexpr float kSooner = 0.05f;
    // A held note is struck again when its key was likely struck and it did get louder, by this much over the time the
    // long window takes to fill: a drum or another note's attack alone does not start it over.
    static constexpr float kAgain = 0.6f;
    static constexpr float kLouder = 1.25f;
    static constexpr float kAgainSeconds = 0.08f;
    // A held key that drops out for less than this is the same note.
    static constexpr float kGapSeconds = 0.05f;
    static constexpr float kFadeSeconds = 0.12f;
    static constexpr float kRiseSeconds = 0.02f;
    // One of its overtones must stand this far over the floor: white noise gets there about never.
    static constexpr float kClear = 8.0f;
    static constexpr float kNear = 1.6f;
    // Two notes this near in pitch for this long are one: the younger ends.
    static constexpr float kSame = 0.35f;
    static constexpr float kSameSeconds = 0.04f;
    // How far a note's pitch may move from one hop to the next: 30 semitones a second, and what a bin blurs.
    static constexpr float kReachPerSecond = 30.0f;

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || settings.size() != kSettings) return false;
        born_ = settings[kStartsAt];
        kept_ = settings[kStaysAbove];
        if (!spectrumFits(format, in[kLongMag]) || !spectrumFits(format, in[kMag]) || in[kFlow] != flow::kWidth) return false;
        const SpectrumSpec spec = spectrumOf(format, in[kLongMag]);
        ear_.configure(spec, spectrumOf(format, in[kMag]));
        scale_ = 4.0f / static_cast<float>(spec.size);
        binHz_ = spec.binHz();
        long_.assign(static_cast<size_t>(in[kLongMag]), 0.0f);
        std::fill(out.begin(), out.begin() + notes::kChannels, kSlots);
        out[kRoll] = kKeys;
        out[kSummary] = kSummaryWidth;
        reset();
        return true;
    }

    void reset() override {
        ear_.reset();
        slots_ = {};
        loudest_ = 0.0f;
    }

    void step(const Hop& hop, In in, Out out) override {
        const float dt = hop.seconds;
        const bool silent = on(in[kFlow][flow::kSilent]);
        if (on(in[kFlow][flow::kNewSong])) {
            ear_.newSong();
            loudest_ = 0.0f;
        }
        for (Slot& s : slots_) {
            s.start = 0.0f;
            if (s.state == Slot::kResting) s = {};
        }
        if (!silent) {
            std::transform(in[kLongMag].begin(), in[kLongMag].end(), long_.begin(), [this](float m) { return m * scale_; });
            ear_.step(long_.data(), in[kMag].data());
        }
        for (Slot& s : slots_) {
            if (s.state != Slot::kEmpty) carryOn(s, silent, dt);
        }
        if (!silent) {
            merge(dt);
            births();
        }
        write(silent, out, dt);
    }

private:
    static constexpr size_t kMemory = 6;
    struct Slot {
        enum State { kEmpty, kSounding, kFading, kResting };  // resting: shown empty once before it is given away
        State state = kEmpty;
        int key = 0;          // whose likelihood carries it
        float pitch = 0.0f;
        float amp = 0.0f;
        float shown = 0.0f;   // 0..1, the fade in and out
        float age = 0.0f;
        float same = 0.0f;    // seconds as near an older note as one and the same
        float gap = 0.0f;     // seconds since its key was last likely
        float start = 0.0f;
        std::array<float, kMemory> amps{};  // the last hops' loudness, the oldest at `at`
        size_t at = 0;
        float quietest() const { return *std::min_element(amps.begin(), amps.end()); }
    };

    float likely(int key) const { return key >= 0 && key < kKeys ? ear_.sounding[static_cast<size_t>(key)] : 0.0f; }
    static float hzOf(float pitch) { return 440.0f * std::exp2((pitch - 69.0f) / 12.0f); }
    static float pitchOf(float hz) { return 69.0f + 12.0f * std::log2(hz / 440.0f); }

    // The note's pitch and loudness now, from the peaks where its first overtones should be. A low note's own peak is
    // blurred (a bin is a whole tone wide at 100 Hz), its fourth overtone's four times less.
    struct Heard {
        float pitch = 0.0f;
        float amp = 0.0f;
        float rise = 0.0f;  // the clearest one's, over the floor around it
        bool found = false;
    };
    Heard hear(float pitch, float reach) const {
        const std::span<const NoteEar::Peak> peaks = ear_.peaks();
        const float hz = hzOf(pitch);
        Heard h;
        float weight = 0.0f;
        float sum = 0.0f;
        float power = 0.0f;
        size_t from = 0;
        for (int n = 1; n <= 6; n++) {
            const float want = hz * static_cast<float>(n);
            const float span = want * 0.0578f * reach + 0.35f * binHz_ / static_cast<float>(n);
            while (from < peaks.size() && peaks[from].hz < want - span) from++;
            const NoteEar::Peak* best = nullptr;
            for (size_t i = from; i < peaks.size() && peaks[i].hz <= want + span; i++) {
                if (best == nullptr || std::fabs(peaks[i].hz - want) < std::fabs(best->hz - want)) best = &peaks[i];
            }
            if (best == nullptr) continue;
            power += best->amp * best->amp;
            h.rise = std::max(h.rise, best->rise);
            // An error of a share of a bin is so many semitones the less the higher the overtone.
            const float w = best->amp * (0.1f + best->tone) * static_cast<float>(n);
            sum += w * pitchOf(best->hz / static_cast<float>(n));
            weight += w;
        }
        if (weight > 0.0f) h = {sum / weight, std::sqrt(power), h.rise, true};
        return h;
    }

    void carryOn(Slot& s, bool silent, float dt) {
        s.age += dt;
        if (!silent && s.state == Slot::kSounding) {
            const Heard h = hear(s.pitch, kReachPerSecond * dt);
            if (h.found) {
                s.pitch = h.pitch;
                s.amp = follow(s.amp, h.amp, h.amp > s.amp ? 0.01f : 0.05f, dt);
            }
            s.amps[s.at] = h.found ? h.amp : 0.0f;
            s.at = (s.at + 1) % kMemory;
            // A slide takes the note to the next key: from there on that key carries it.
            const int key = static_cast<int>(std::lround(s.pitch)) - NoteEar::kLowestKey;
            if (key != s.key && key >= 0 && key < kKeys && !taken(key, &s) && likely(key) > likely(s.key)) s.key = key;
        }
        const float p = silent ? 0.0f : likely(s.key);
        s.gap = p > kept_ ? 0.0f : s.gap + dt;
        if (s.state == Slot::kSounding && s.gap > kGapSeconds) s.state = Slot::kFading;
        if (s.state == Slot::kSounding) {
            s.shown = std::min(1.0f, s.shown + dt / kRiseSeconds);
        } else {
            s.shown -= dt / kFadeSeconds;
            if (s.shown <= 0.0f) {
                s = {};
                s.state = Slot::kResting;
            }
        }
    }

    bool taken(int key, const Slot* but) const {
        const float pitch = static_cast<float>(key + NoteEar::kLowestKey);
        return std::any_of(slots_.begin(), slots_.end(), [&](const Slot& s) {
            return &s != but && s.state == Slot::kSounding && (s.key == key || std::fabs(s.pitch - pitch) < 0.6f);
        });
    }

    void merge(float dt) {
        for (Slot& s : slots_) {
            if (s.state != Slot::kSounding) continue;
            const bool same = std::any_of(slots_.begin(), slots_.end(), [&](const Slot& o) {
                return &o != &s && o.state == Slot::kSounding && std::fabs(o.pitch - s.pitch) < kSame &&
                       (o.age > s.age || (o.age == s.age && &o < &s));
            });
            s.same = same ? s.same + dt : 0.0f;
            if (s.same > kSameSeconds) s.state = Slot::kFading;
        }
    }

    // A note that slides or wobbles smears over its neighbours' keys within one window: a neighbour this near is a note
    // of its own only when it was struck and has a peak of its own.
    bool wobbled(int key, float struck) const {
        const float pitch = static_cast<float>(key + NoteEar::kLowestKey);
        for (const Slot& s : slots_) {
            if (s.state != Slot::kSounding || std::fabs(s.pitch - pitch) > kNear) continue;
            if (struck < kStruck) return true;
            const Heard h = hear(pitch, 0.5f);
            if (!h.found || std::fabs(h.pitch - s.pitch) < 0.5f) return true;
        }
        return false;
    }

    void births() {
        for (int key = 0; key < kKeys; key++) {
            const float p = likely(key);
            const float struck = ear_.struck[static_cast<size_t>(key)];
            if (p < born_ - kSooner) continue;
            Slot* mine = nullptr;
            for (Slot& s : slots_) {
                if ((s.state == Slot::kSounding || s.state == Slot::kFading) && s.key == key) mine = &s;
            }
            if (mine != nullptr && mine->state == Slot::kSounding) {
                const size_t newest = (mine->at + kMemory - 1) % kMemory;
                if (struck > kAgain && mine->age > kAgainSeconds && mine->amps[newest] > kLouder * mine->quietest()) begin(*mine, key, true);
                continue;
            }
            if (p < born_ && !(struck > kStruck)) continue;
            if (mine == nullptr && taken(key, nullptr)) continue;
            if (wobbled(key, struck)) continue;
            if (hear(static_cast<float>(key + NoteEar::kLowestKey), 0.7f).rise < kClear) continue;
            // Its slot is free only once the note before has faded: the same key again may take it back.
            Slot* room = mine;
            for (Slot& s : slots_) {
                if (room == nullptr && s.state == Slot::kEmpty) room = &s;
            }
            if (room != nullptr) begin(*room, key, room == mine);
        }
    }

    void begin(Slot& s, int key, bool again) {
        const float shown = again ? s.shown : 0.0f;
        const Heard h = hear(static_cast<float>(key + NoteEar::kLowestKey), 0.7f);
        s = {};
        s.state = Slot::kSounding;
        s.key = key;
        s.pitch = h.found && std::fabs(h.pitch - static_cast<float>(key + NoteEar::kLowestKey)) < 0.8f ? h.pitch : static_cast<float>(key + NoteEar::kLowestKey);
        s.amp = h.amp;
        s.amps.fill(h.amp);
        s.shown = std::max(shown, 0.3f);
        s.start = 1.0f;  // made worth its loudness in write()
    }

    void write(bool silent, Out out, float dt) {
        if (!silent) loudest_ *= std::exp(-dt / 4.0f);
        for (const Slot& s : slots_) loudest_ = std::max(loudest_, s.amp);
        float count = 0.0f;
        float low = 0.0f;
        float high = 0.0f;
        float strongest = 0.0f;
        for (size_t i = 0; i < slots_.size(); i++) {
            const Slot& s = slots_[i];
            // As heard: every 10 dB under the loudest halves it.
            const float heard = s.amp > 0.0f && loudest_ > 0.0f ? std::pow(s.amp / loudest_, 0.6f) : 0.0f;
            const bool there = s.state == Slot::kSounding || s.state == Slot::kFading;
            const bool held = s.state == Slot::kSounding;
            out[kPitch][i] = there ? s.pitch : 0.0f;
            out[kLevel][i] = there ? clamp01(heard * s.shown) : 0.0f;
            out[kStart][i] = s.start > 0.0f ? std::clamp(heard, 0.05f, 1.0f) : 0.0f;
            out[kAge][i] = there ? s.age : 0.0f;
            out[kHeld][i] = held ? 1.0f : 0.0f;
            strongest = std::max(strongest, out[kStart][i]);
            if (!held) continue;
            count += 1.0f;
            low = low == 0.0f ? s.pitch : std::min(low, s.pitch);
            high = std::max(high, s.pitch);
        }
        for (size_t k = 0; k < static_cast<size_t>(kKeys); k++) out[kRoll][k] = silent ? 0.0f : ear_.sounding[k];
        out[kSummary][kCount] = count;
        out[kSummary][kLowest] = low;
        out[kSummary][kHighest] = high;
        out[kSummary][kStrongest] = strongest;
    }

    NoteEar ear_;
    std::array<Slot, kSlots> slots_{};
    std::vector<float> long_;
    float scale_ = 1.0f;
    float binHz_ = 1.0f;
    float loudest_ = 0.0f;
    float born_ = 0.85f;
    float kept_ = 0.3f;
};

inline constexpr net::SettingInfo kNotesSettings[] = {net::number("startsAt", 0.85f, 0.5f, 0.99f), net::number("staysAbove", 0.3f, 0.05f, 0.9f)};
inline const char* notesWrong(std::span<const float> s) { return s[Notes::kStaysAbove] < s[Notes::kStartsAt] ? nullptr : "staysAbove must be below startsAt"; }

inline constexpr net::OperatorType kNotesType{
    "notes", 3, 3, "longMag|mag|flow", "pitch|level|start|age|held|roll|summary", kNotesSettings, net::make<Notes>, nullptr, notesWrong,
    ";;;;;;count|lowest|highest|strongest"};

}  // namespace geode::sound::ops
