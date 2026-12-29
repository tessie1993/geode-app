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

// Glide: a note that slides to another pitch instead of stepping there, a portamento, a bend, a riser. Read from the
// note set's pitches; a slide is one note whose pitch moves on in one direction, further than any wobble.
//
//   a note's pitch ─► where it last rested ─► away from there, and still going the same way? ─► a slide, until it rests
//
//   port         width      meaning
//   in  pitch, level, start, age, held    12 each   the note set (NoteSet.hpp); start and age are not read
//   in  flow     flow::     kSilent and kNewSong are read
//   out glide    7          Line: the loudest note that slides now
//   out speed    12         each note's slide in semitones a second, up positive; 0 while it does not slide
//
// A vibrato also moves the pitch, but turns back: two turns close together and a note is wobbling, not sliding.
// A slide is told once it has gone half a semitone, so one of a single semitone is told near its end. One faster than
// about 40 semitones a second is over within the spectrum's own window and reads as a step.
namespace geode::sound::ops {

class Glide final : public Operator {
public:
    enum Input { kPitch, kLevel, kStart, kAge, kHeld, kFlow, kInputs };
    static_assert(static_cast<int>(kFlow) == static_cast<int>(notes::kChannels));
    enum Output { kGlide, kSpeed, kOutputs };
    enum Line {
        kAmount,     // 0..1, eased in and out: something slides
        kBegin,      // the note's loudness, 0..1, on the one hop a slide is told
        kEnd,        // the same on the one hop it has arrived or stopped
        kDirection,  // -1 down, 1 up; the last one's between slides, 0 before the first
        kTravel,     // semitones gone since the slide began, signed; holds after the end until the next begins
        kVelocity,   // semitones a second, signed; 0 between slides
        kTarget,     // where the pitch is now, a MIDI note; holds after the end
        kLineWidth
    };

    enum Setting {
        kAway,     // semitones: gone this far from where it rested, a note slides
        kSlowest,  // semitones a second: slower than this it rests
        kSettings
    };

    // Resting this long, the slide is over.
    static constexpr float kStillSeconds = 0.06f;
    // Two turns within this long are a wobble.
    static constexpr float kWobbleSeconds = 0.5f;
    static constexpr float kTurn = 0.12f;
    static constexpr float kCreep = 2.0f;  // semitones a second
    static constexpr float kGoingSeconds = 0.055f;
    static constexpr float kSpeedSeconds = 0.025f;

    bool configure(const Format& format, std::span<const float> settings, std::span<const int> in, std::span<int> out) override {
        if (in.size() != kInputs || out.size() != kOutputs || settings.size() != kSettings) return false;
        away_ = settings[kAway];
        still_ = settings[kSlowest];
        if (!(std::isfinite(format.rate) && format.rate > 0.0f && format.hop > 0)) return false;
        constexpr int n = notes::kSlots;
        if (!widthsAre(in, {n, n, n, n, n, flow::kWidth})) return false;
        out[kGlide] = kLineWidth;
        out[kSpeed] = n;
        reset();
        return true;
    }

    void reset() override {
        notes_ = {};
        line_ = {};
        leader_ = -1;
        amount_ = 0.0f;
    }

    void step(const Hop& hop, In in, Out out) override {
        const float dt = hop.seconds;
        line_[kBegin] = 0.0f;
        line_[kEnd] = 0.0f;
        const bool silent = on(in[kFlow][flow::kSilent]);
        int loudest = -1;
        for (size_t i = 0; i < notes_.size(); i++) {
            Note& n = notes_[i];
            const float pitch = in[kPitch][i];
            if (silent || pitch <= 0.0f || !on(in[kHeld][i])) {
                n = {};
            } else {
                move(n, pitch, dt);
            }
            out[kSpeed][i] = n.sliding ? n.speed : 0.0f;
            if (n.sliding && (loudest < 0 || in[kLevel][i] > in[kLevel][static_cast<size_t>(loudest)])) loudest = static_cast<int>(i);
        }
        // The slide being shown keeps the line until it ends, or two in parallel (a chord sliding) would trade it.
        if (leader_ >= 0 && !notes_[static_cast<size_t>(leader_)].sliding) {
            line_[kEnd] = std::max(0.05f, led_);
            leader_ = -1;
        }
        if (leader_ < 0 && loudest >= 0 && notes_[static_cast<size_t>(loudest)].fresh) {
            leader_ = loudest;
            line_[kEnd] = 0.0f;
            line_[kBegin] = std::max(0.05f, in[kLevel][static_cast<size_t>(loudest)]);
        }
        for (Note& n : notes_) n.fresh = false;
        line_[kVelocity] = 0.0f;
        if (leader_ >= 0) {
            const Note& n = notes_[static_cast<size_t>(leader_)];
            led_ = in[kLevel][static_cast<size_t>(leader_)];
            line_[kDirection] = n.way > 0 ? 1.0f : -1.0f;
            line_[kTravel] = n.pitch - n.from;
            line_[kVelocity] = n.speed;
            line_[kTarget] = n.pitch;
        }
        amount_ = lag(amount_, leader_ >= 0 ? 1.0f : 0.0f, 0.03f, 0.15f, dt);
        line_[kAmount] = amount_;
        std::copy(line_.begin(), line_.end(), out[kGlide].begin());
    }

private:
    struct Note {
        bool seen = false;
        bool sliding = false;
        bool fresh = false;     // began to slide on this hop
        int way = 0;            // the direction it goes, -1 or 1
        float pitch = 0.0f;
        float speed = 0.0f;     // smoothed
        float from = 0.0f;      // where it last rested
        float extreme = 0.0f;   // the furthest it went the way it goes
        float sinceTurn = 9.0f; // seconds
        float beforeTurn = 9.0f;
        float still = 0.0f;
        float going = 0.0f;     // seconds it has moved on that way, hop by hop
    };

    void move(Note& n, float pitch, float dt) {
        if (!n.seen) {
            n.seen = true;
            n.pitch = n.from = n.extreme = pitch;
            return;
        }
        n.speed = follow(n.speed, (pitch - n.pitch) / dt, kSpeedSeconds, dt);
        // A tracker that loses its note's peak leaps to another in one hop: a slide moves on in every one.
        const float moved = (pitch - n.pitch) * static_cast<float>(n.way);
        n.going = moved > kCreep * dt ? n.going + dt : std::max(0.0f, n.going - 2.0f * dt);
        n.pitch = pitch;
        n.sinceTurn += dt;
        const float back = static_cast<float>(n.way) * (n.extreme - pitch);
        if (n.way == 0) {
            if (std::fabs(pitch - n.from) > kTurn) {
                n.way = pitch > n.from ? 1 : -1;
                n.extreme = pitch;
            }
        } else if (back < 0.0f) {
            n.extreme = pitch;
        } else if (back > kTurn) {
            // It goes the other way now: a slide back begins at the furthest point.
            n.beforeTurn = n.sinceTurn;
            n.sinceTurn = 0.0f;
            n.way = -n.way;
            n.from = n.extreme;
            n.extreme = pitch;
            n.sliding = false;
            n.going = 0.0f;
        }
        n.still = std::fabs(n.speed) < still_ ? n.still + dt : 0.0f;
        if (n.still > kStillSeconds) {
            n.sliding = false;
            n.from = follow(n.from, pitch, 0.05f, dt);
        }
        const bool wobbles = n.sinceTurn < kWobbleSeconds && n.beforeTurn < kWobbleSeconds;
        if (!n.sliding && !wobbles && n.still == 0.0f && n.going > kGoingSeconds && std::fabs(pitch - n.from) > away_ && n.speed * static_cast<float>(n.way) > still_) {
            n.sliding = true;
            n.fresh = true;
        }
    }

    std::array<Note, notes::kSlots> notes_{};
    std::array<float, kLineWidth> line_{};
    int leader_ = -1;
    float led_ = 0.0f;
    float amount_ = 0.0f;
    float away_ = 0.55f;
    float still_ = 2.5f;
};

inline constexpr net::SettingInfo kGlideSettings[] = {net::number("away", 0.55f, 0.3f, 24.0f, "semitones"), net::number("slowest", 2.5f, 1.0f, 60.0f, "semitones a second")};

inline constexpr net::OperatorType kGlideType{
    "glide", Glide::kInputs, Glide::kInputs, "pitch|level|start|age|held|flow", "glide|speed", kGlideSettings, net::make<Glide>, nullptr, nullptr,
    "amount|begin|end|direction|travel|velocity|target"};

}  // namespace geode::sound::ops
