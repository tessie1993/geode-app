#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <span>

#include "sound/Stages.hpp"
#include "sound/network/Registry.hpp"
#include "sound/ops/Common.hpp"
#include "sound/ops/NoteSet.hpp"
#include "sound/ops/Ports.hpp"

// Runs: notes that follow one another as one line, a melody, a scale, a riff, an arp. It gives the line a place and a
// path, so a visual can move through space with it: up and down with the pitch, on with every note, along its trail.
// Arp asks for more (an even pace, the same notes again); a run only has to go somewhere.
//
//   note starts ─► each joins the line it continues best, nearest in pitch and soon enough ─► four notes that move,
//     and not in step with a chord ─► a run, until the next note stays away
//
//   port         width     meaning
//   in  pitch, level, start, age, held    12 each   the note set (NoteSet.hpp); age and held are not read
//   in  flow     flow::    kSilent and kNewSong are read
//   out run      Channel   see below
//   out trail    kTrail    the run's last notes as MIDI notes, the newest first; 0 where there is none. Holds after the
//                          run until the next one
//
// How well, on held-out pieces: a run is told 0.97 to 1.00 of the time an arp or a scale plays alone or with drums, 0.87
// in a full mix, and 0.73 of the time of a melody. Chords struck in a row are taken for one 0.05 to 0.16 of the time. In a
// full mix it follows the loudest line there is, often the bass and not the tune: 0.66 of an arp's notes are its steps.
//
// It reads no drum hits, and knows no tempo: how soon the next note must come is told by the run's own pace.
namespace geode::sound::ops {

class Runs final : public Operator {
public:
    enum Input { kPitch, kLevel, kStart, kAge, kHeld, kFlow, kInputs };
    static_assert(static_cast<int>(kFlow) == static_cast<int>(notes::kChannels));
    enum Output { kRun, kTrailOut, kOutputs };
    enum Channel {
        kActive,     // 0..1, eased in and out: a run plays
        kStep,       // the note's loudness, 0..1, on the one hop each of its notes starts
        kHeight,     // 0..1 how high it is on the 73 keys heard, gliding from note to note; holds after the run
        kMove,       // semitones from the note before to this one, signed; holds until the next note
        kDirection,  // -1..1 falling or rising over its last few notes; 0 when it goes back and forth
        kTravel,     // semitones from its first note to this one, signed; holds after the run
        kDistance,   // notes gone in all runs since the song began, eased: a way that only goes on
        kPace,       // notes a second; 0 between runs
        kLength,     // notes in this run so far; 0 between runs
        kWidth
    };
    enum Setting {
        kFewest,    // notes before it is a run
        kLongest,   // seconds from note to note, at most
        kFarthest,  // semitones from note to note, at most. The default lets an arp of two octaves start over
        kSettings
    };
    static constexpr int kTrail = 8;

    static constexpr float kTogether = 0.045f;  // seconds: starts this close are struck together

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || settings.size() != kSettings) return false;
        fewest_ = static_cast<int>(settings[kFewest]);
        longest_ = settings[kLongest];
        farthest_ = settings[kFarthest];
        if (!(std::isfinite(format.rate) && format.rate > 0.0f && format.hop > 0)) return false;
        constexpr int n = notes::kSlots;
        if (!widthsAre(in, {n, n, n, n, n, flow::kWidth})) return false;
        out[kRun] = kWidth;
        out[kTrailOut] = kTrail;
        reset();
        return true;
    }

    void reset() override {
        lines_ = {};
        out_ = {};
        trail_ = {};
        leader_ = -1;
        steps_ = 0.0f;
        height_ = 0.0f;
    }

    void step(const Hop& hop, In in, Out out) override {
        const float dt = hop.seconds;
        if (on(in[kFlow][flow::kNewSong])) reset();
        for (Line& l : lines_) {
            l.since += dt;
            if (l.count > 0 && l.since > patience(l)) l = {};
        }
        if (!on(in[kFlow][flow::kSilent])) join(in);
        lead();
        show(dt);
        std::copy(out_.begin(), out_.end(), out[kRun].begin());
        std::copy(trail_.begin(), trail_.end(), out[kTrailOut].begin());
    }

private:
    static constexpr int kLines = 8;

    struct Line {
        int count = 0;
        float since = 0.0f;   // seconds since its last note
        float gap = 0.0f;     // seconds from note to note, running mean
        float moves = 0.0f;   // 0..1 share of its notes that went to another pitch
        float chord = 0.0f;   // 0..1 share of them struck together with others
        bool alone = true;    // the last one was not, so far
        float way = 0.0f;     // -1..1 up or down, running mean
        float first = 0.0f;
        float level = 0.0f;
        bool stepped = false;  // on this hop
        std::array<float, kTrail> trail{};
    };

    // How long it waits for its next note.
    float patience(const Line& l) const { return l.count < 2 ? longest_ : std::min(std::max(2.4f * l.gap, 0.35f), longest_); }

    bool isRun(const Line& l, bool already) const {
        return l.count >= fewest_ && l.moves > (already ? 0.4f : 0.6f) && l.chord < (already ? 0.75f : 0.5f);
    }

    void join(In in) {
        std::array<bool, notes::kSlots> fresh{};
        int starts = 0;
        for (size_t i = 0; i < fresh.size(); i++) {
            fresh[i] = in[kStart][i] > 0.0f && in[kPitch][i] > 0.0f;
            starts += fresh[i];
        }
        if (starts == 0) return;
        // Struck together with a note of a moment ago, or with another of this hop.
        bool beside = starts > 1;
        for (Line& l : lines_) {
            if (l.count == 0 || l.since > kTogether) continue;
            beside = true;
            if (l.alone) {
                l.alone = false;
                l.chord += kNewest;
            }
        }
        // The closest pairs of note and line first, one note to a line.
        for (int left = starts; left > 0; left--) {
            float best = farthest_;
            size_t note = fresh.size();
            size_t line = 0;
            for (size_t i = 0; i < fresh.size(); i++) {
                if (!fresh[i]) continue;
                for (size_t k = 0; k < lines_.size(); k++) {
                    const Line& l = lines_[k];
                    if (l.count == 0 || l.since <= kTogether) continue;
                    // A line that is on its way is worth a longer leap than one that has only begun.
                    const float cost = std::fabs(in[kPitch][i] - l.trail[0]) - 0.8f * static_cast<float>(std::min(l.count, 6));
                    if (cost >= best) continue;
                    best = cost;
                    note = i;
                    line = k;
                }
            }
            if (note == fresh.size()) break;
            fresh[note] = false;
            carryOn(lines_[line], in[kPitch][note], in[kLevel][note], beside);
        }
        for (size_t i = 0; i < fresh.size(); i++) {
            if (fresh[i]) begin(in[kPitch][i], in[kLevel][i], beside);
        }
    }

    void carryOn(Line& l, float pitch, float level, bool beside) {
        const float move = pitch - l.trail[0];
        const bool moved = std::fabs(move) > 0.6f;
        l.gap = l.count < 2 ? l.since : l.gap + 0.4f * (l.since - l.gap);
        l.count++;
        l.moves += kNewest * ((moved ? 1.0f : 0.0f) - l.moves);
        l.chord += kNewest * ((beside ? 1.0f : 0.0f) - l.chord);
        l.way += kNewest * ((moved ? (move > 0.0f ? 1.0f : -1.0f) : 0.0f) - l.way);
        l.alone = !beside;
        l.since = 0.0f;
        l.level = level;
        l.stepped = true;
        std::copy_backward(l.trail.begin(), l.trail.end() - 1, l.trail.end());
        l.trail[0] = pitch;
    }

    void begin(float pitch, float level, bool beside) {
        // The one that has the least to lose makes room, but never the run being shown.
        size_t room = lines_.size();
        for (size_t k = 0; k < lines_.size(); k++) {
            if (static_cast<int>(k) == leader_) continue;
            if (room == lines_.size() || lines_[k].count < lines_[room].count) room = k;
        }
        Line& l = lines_[room];
        l = {};
        l.count = 1;
        l.first = pitch;
        l.trail[0] = pitch;
        l.level = level;
        l.moves = 0.5f;
        l.chord = beside ? 0.6f : 0.3f;
        l.alone = !beside;
    }

    // The run being shown stays until it ends, or two at once would trade places.
    void lead() {
        if (leader_ >= 0 && isRun(lines_[static_cast<size_t>(leader_)], true)) return;
        leader_ = -1;
        for (size_t k = 0; k < lines_.size(); k++) {
            const Line& l = lines_[k];
            if (!isRun(l, false)) continue;
            if (leader_ < 0 || l.level > lines_[static_cast<size_t>(leader_)].level) leader_ = static_cast<int>(k);
        }
    }

    void show(float dt) {
        out_[kStep] = 0.0f;
        out_[kPace] = 0.0f;
        out_[kLength] = 0.0f;
        if (leader_ >= 0) {
            const Line& l = lines_[static_cast<size_t>(leader_)];
            trail_ = l.trail;
            out_[kMove] = l.trail[0] - l.trail[1];
            out_[kTravel] = l.trail[0] - l.first;
            out_[kPace] = 1.0f / std::max(l.gap, kTogether);
            out_[kLength] = static_cast<float>(l.count);
            if (l.stepped) {
                out_[kStep] = std::clamp(l.level, 0.05f, 1.0f);
                steps_ += 1.0f;
            }
            height_ = clamp01((l.trail[0] - kLowest) / kRange);
            // Told only now, it is already there: no sweep from where the last one ended.
            if (out_[kActive] < 0.02f) out_[kHeight] = height_;
        }
        for (Line& l : lines_) l.stepped = false;
        out_[kHeight] = follow(out_[kHeight], height_, 0.03f, dt);
        out_[kDistance] = follow(out_[kDistance], steps_, 0.08f, dt);
        out_[kDirection] = follow(out_[kDirection], leader_ >= 0 ? lines_[static_cast<size_t>(leader_)].way : 0.0f, 0.05f, dt);
        out_[kActive] = lag(out_[kActive], leader_ >= 0 ? 1.0f : 0.0f, 0.03f, 0.2f, dt);
    }

    static constexpr float kNewest = 0.3f;  // the newest note's weight in the running means
    static constexpr float kLowest = 28.0f;
    static constexpr float kRange = 72.0f;

    std::array<Line, kLines> lines_{};
    std::array<float, kWidth> out_{};
    std::array<float, kTrail> trail_{};
    int leader_ = -1;
    float steps_ = 0.0f;
    float height_ = 0.0f;
    int fewest_ = 4;
    float longest_ = 1.0f;
    float farthest_ = 26.0f;
};

inline constexpr net::SettingInfo kRunsSettings[] = {
    net::whole("fewest", 4, 2, 16, "notes"), net::number("longest", 1.0f, 0.1f, 4.0f, "s"), net::number("farthest", 26.0f, 2.0f, 72.0f, "semitones")};

inline constexpr net::OperatorType kRunsType{
    "runs", Runs::kInputs, Runs::kInputs, "pitch|level|start|age|held|flow", "run|trail", kRunsSettings, net::make<Runs>, nullptr, nullptr,
    "active|step|height|move|direction|travel|distance|pace|length"};

}  // namespace geode::sound::ops
