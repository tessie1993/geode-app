#pragma once
#include <algorithm>
#include <cmath>
#include <cstddef>

#include "sound/SoundFrame.h"

namespace geode::viz {

// The weight of the picture: what the styles are shown of the sound frame has mass, a spring and a damper.
//
// The engine's envelopes land in one frame (a kick is 0, then 0.7), which is right for a trigger and wrong for a
// body: a shape that reads one directly teleports on every hit. Here each value a style moves shapes with is the
// position of a damped spring that the engine's value pulls on, so a hit pushes the shape, it swings a little past
// and settles, and a flow gathers speed and coasts instead of changing speed in one frame.
//
//   x'' = w^2 (target - x) - 2 z w x'      w how stiff (radians a second), z the damping: 1 never swings past
//
// The musical clocks (beats, bars, phrases) are shown as they are for as long as they run evenly. When the tracker
// corrects itself, though, a bar can jump by half its length in one frame, and with it every shape that sways on the
// bars. The jump is taken off the clock again and handed back over about half a second (Clock below).
//
// Only the copy a shader is given (SoundUniforms) goes through this: triggers, the held events and everything the
// reaction routes, the director and the export read stay the engine's own. The onset envelope, the hit and note clocks
// and the toggles are left alone too: styles pair them with a count that steps on the same frame.
//
// Pure and stepped once a frame from the frame alone, so live and export show the same motion. No allocation.
namespace body {

struct Spring {
    float x = 0.0f;
    float v = 0.0f;

    // The exact solution over dt for a target held that long, so any frame rate settles the same way and no
    // stiffness or stall can make it blow up.
    void step(float target, float w, float z, float dt) {
        const float y = x - target;
        if (z >= 1.0f) {
            const float e = std::exp(-w * dt);
            const float c = v + w * y;
            x = target + (y + c * dt) * e;
            v = (v - w * c * dt) * e;
            return;
        }
        const float wd = w * std::sqrt(1.0f - z * z);
        const float e = std::exp(-z * w * dt);
        const float s = std::sin(wd * dt), k = std::cos(wd * dt);
        const float c = (v + z * w * y) / wd;
        x = target + e * (y * k + c * s);
        v = e * (v * k - (z * w * c + wd * y) * s);
    }
    void rest(float at) { x = at; v = 0.0f; }
};

/** A musical clock, count plus phase, without the tracker's corrections: those come in over several frames. */
struct Clock {
    Spring off{};       // how far what is shown is from the engine's
    float last = 0.0f;  // the engine's, a frame ago
    float rate = 0.0f;  // and how fast it has been running, a second

    float step(float now, bool land, float dt) {
        const float d = now - last;
        last = now;
        if (land || !std::isfinite(now) || !std::isfinite(off.x) || std::fabs(d) > 1.5f) {  // a new song, or it wrapped
            off.rest(0.0f);
            return now;
        }
        if (dt <= 0.0f) return now + off.x;
        const float due = rate * dt;
        off.step(0.0f, 8.0f, 1.0f, dt);
        if (std::fabs(d - due) > 0.02f + 0.6f * due) off.x -= d - due;
        rate += (std::clamp(d / dt, 0.0f, 8.0f) - rate) * (1.0f - std::exp(-6.0f * dt));
        if (std::fabs(off.x) < 1.0e-4f && std::fabs(off.v) < 1.0e-3f) off.rest(0.0f);
        return std::max(now + off.x, 0.0f);
    }
};

/** How one kind of value moves: its stiffness (radians a second) and damping. */
struct Feel {
    float w;
    float z;
};

inline constexpr Feel kKick{70.0f, 0.5f};    // heavy: there in ~50 ms, a clear swing past
inline constexpr Feel kSnare{80.0f, 0.55f};  // a little lighter
inline constexpr Feel kHat{110.0f, 0.7f};    // light and quick
inline constexpr Feel kBand{42.0f, 0.8f};    // bass, mid and treble levels: soft, hardly any swing
inline constexpr Feel kBins{36.0f, 1.0f};    // spectrum and EQ bars: they glide, never swing
inline constexpr Feel kSection{4.0f, 1.0f};  // the section number: a new part of the song blends in over about a second
inline constexpr Feel kPart{7.0f, 1.0f};     // the weight of a build and of a drop: in and out within about half a second
inline constexpr Feel kClimb{30.0f, 1.0f};   // the bars of a build, close behind the count
inline constexpr Feel kRelease{5.5f, 1.0f};  // and all of them unwinding when it is over
inline constexpr Feel kFlow{7.0f, 1.0f};     // the band clocks: a flywheel of about a third of a second

inline constexpr Feel kEvent{22.0f, 1.0f};    // a held event (a drop, a cut): it lands over about a tenth of a second

/** A step longer than this is a stall, a seek or a new scene: everything lands at once. */
inline constexpr float kLongestStep = 0.25f;
/** A clock further from its source than this many seconds has wrapped or restarted: it moves with it. */
inline constexpr float kClockJump = 2.0f;

}  // namespace body

class SoundBody {
public:
    // The frame a shader is shown for the engine's `in`. Call once per update.
    GeodeSoundFrame step(const GeodeSoundFrame& in, float dt) {
        GeodeSoundFrame out = in;
        const bool land = !primed_ || !(dt <= body::kLongestStep);
        const float h = std::isfinite(dt) ? std::max(dt, 0.0f) : 0.0f;
        primed_ = true;
        std::size_t n = 0;
        auto move = [&](float GeodeSoundFrame::* field, body::Feel feel) {
            body::Spring& s = levels_[n++];
            const float target = std::isfinite(in.*field) ? in.*field : 0.0f;
            if (land) s.rest(target);
            else s.step(target, feel.w, feel.z, h);
            out.*field = std::max(s.x, 0.0f);
        };
        move(&GeodeSoundFrame::kickEnv, body::kKick);
        move(&GeodeSoundFrame::snareEnv, body::kSnare);
        move(&GeodeSoundFrame::hatEnv, body::kHat);
        for (auto field : {&GeodeSoundFrame::bass, &GeodeSoundFrame::mid, &GeodeSoundFrame::treble, &GeodeSoundFrame::vol,
                           &GeodeSoundFrame::bassAtt, &GeodeSoundFrame::midAtt, &GeodeSoundFrame::trebleAtt, &GeodeSoundFrame::volAtt,
                           &GeodeSoundFrame::sub, &GeodeSoundFrame::subAtt, &GeodeSoundFrame::midHigh, &GeodeSoundFrame::midHighAtt,
                           &GeodeSoundFrame::low, &GeodeSoundFrame::middle, &GeodeSoundFrame::high}) {
            move(field, body::kBand);
        }
        auto flow = [&](float GeodeSoundFrame::* field) {
            body::Spring& s = levels_[n++];
            const float target = in.*field;
            if (land) s.rest(target);
            else if (std::fabs(target - s.x) > body::kClockJump) s.x = target;  // wrapped or restarted: its speed carries on
            else s.step(target, body::kFlow.w, body::kFlow.z, h);
            out.*field = std::max(s.x, 0.0f);
        };
        flow(&GeodeSoundFrame::bassTime);
        flow(&GeodeSoundFrame::midTime);
        flow(&GeodeSoundFrame::trebleTime);
        flow(&GeodeSoundFrame::curvedTime);
        move(&GeodeSoundFrame::level, body::kBand);
        move(&GeodeSoundFrame::loudness, body::kBand);
        move(&GeodeSoundFrame::loudnessM, body::kBand);
        move(&GeodeSoundFrame::buildUp, body::kPart);
        // A clock standing still or running evenly is passed on bit for bit.
        const auto tell = [&](body::Clock& c, float GeodeSoundFrame::* count, float GeodeSoundFrame::* part) {
            const float shown = c.step(in.*count + in.*part, land, h);
            if (c.off.x == 0.0f) return 0.0f;
            out.*count = std::floor(shown);
            out.*part = shown - out.*count;
            return out.*count - in.*count;
        };
        tell(beat_, &GeodeSoundFrame::beatCount, &GeodeSoundFrame::beatPhase);
        tell(phrase_, &GeodeSoundFrame::phraseIndex, &GeodeSoundFrame::phrasePhase);
        out.sectionBars = std::max(in.sectionBars + tell(bar_, &GeodeSoundFrame::barCount, &GeodeSoundFrame::barPhase), 0.0f);
        const int state = static_cast<int>(std::lround(in.sectionState));
        const bool builds = state == GEODE_SECTION_BUILD;
        const float phase = std::clamp(out.barPhase, 0.0f, 1.0f);
        const float climbed = builds ? out.sectionBars + ramp(phase / 0.42f) : 0.0f;
        const float drops = state == GEODE_SECTION_DROP ? 1.0f - ramp((out.sectionBars + phase - 14.0f) / 4.0f) : 0.0f;
        settle(section_, in.sectionId, body::kSection, land, h);
        settle(build_, builds ? 1.0f : 0.0f, body::kPart, land, h);
        settle(drop_, drops, body::kPart, land, h);
        settle(climb_, climbed, builds ? body::kClimb : body::kRelease, land, h);
        bars(in.spectrum, out.spectrum, GEODE_SOUND_SPECTRUM_POINTS, spectrum_, land, h);
        bars(in.eq, out.eq, GEODE_SOUND_EQ_BANDS, eq_, land, h);
        return out;
    }

    /** A held event's value (ReactSignals), 0 then 1 on one frame, as a shader is shown it: `which` is its place, 0..3. */
    float event(int which, float value, float dt) {
        body::Spring& s = events_[which];
        settle(s, value, body::kEvent, !(dt <= body::kLongestStep), std::isfinite(dt) ? std::max(dt, 0.0f) : 0.0f);
        return std::max(s.x, 0.0f);
    }

    // Where the song is, without steps (lib_sound uSoundForm).
    /** The section number on its way from the last section's to this one's. */
    float section() const { return section_.x; }
    /** 0..1: how much of the picture is a build's, and a drop's (which tires over its fifteenth to eighteenth bar). */
    float building() const { return build_.x; }
    float dropped() const { return drop_.x; }
    /** Bars into the build, each one landing early in its bar; when the build ends they unwind to 0, however many they were. */
    float climb() const { return climb_.x; }

private:
    static float ramp(float x) {
        const float t = std::clamp(x, 0.0f, 1.0f);
        return t * t * (3.0f - 2.0f * t);
    }
    static void settle(body::Spring& s, float target, body::Feel feel, bool land, float h) {
        if (land || !std::isfinite(s.x)) s.rest(target);
        else s.step(target, feel.w, feel.z, h);
    }
    static void bars(const float* in, float* out, int count, body::Spring* springs, bool land, float h) {
        for (int i = 0; i < count; ++i) {
            const float target = std::isfinite(in[i]) ? in[i] : 0.0f;
            if (land) springs[i].rest(target);
            else springs[i].step(target, body::kBins.w, body::kBins.z, h);
            out[i] = std::max(springs[i].x, 0.0f);
        }
    }

    bool primed_ = false;
    body::Spring levels_[26];
    body::Spring events_[4];
    body::Clock beat_{}, bar_{}, phrase_{};
    body::Spring section_{}, build_{}, drop_{}, climb_{};
    body::Spring spectrum_[GEODE_SOUND_SPECTRUM_POINTS];
    body::Spring eq_[GEODE_SOUND_EQ_BANDS];
};

}  // namespace geode::viz
