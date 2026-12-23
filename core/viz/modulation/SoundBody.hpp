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
// Only the copy a shader is given (SoundUniforms) goes through this: triggers, counts, phases, the held events and
// everything the reaction routes, the director and the export read stay the engine's own. The onset envelope, the hit
// and note clocks and the toggles are left alone too: styles pair them with a count that steps on the same frame.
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
inline constexpr Feel kFlow{7.0f, 1.0f};     // the band clocks: a flywheel of about a third of a second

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
        if (land) section_.rest(in.sectionId);
        else section_.step(in.sectionId, body::kSection.w, body::kSection.z, h);
        bars(in.spectrum, out.spectrum, GEODE_SOUND_SPECTRUM_POINTS, spectrum_, land, h);
        bars(in.eq, out.eq, GEODE_SOUND_EQ_BANDS, eq_, land, h);
        return out;
    }

    /** The section number on its way from the last section's to this one's (lib_sound SND_SECTION_GLIDE). */
    float section() const { return section_.x; }

private:
    static void bars(const float* in, float* out, int count, body::Spring* springs, bool land, float h) {
        for (int i = 0; i < count; ++i) {
            const float target = std::isfinite(in[i]) ? in[i] : 0.0f;
            if (land) springs[i].rest(target);
            else springs[i].step(target, body::kBins.w, body::kBins.z, h);
            out[i] = std::max(springs[i].x, 0.0f);
        }
    }

    bool primed_ = false;
    body::Spring levels_[22];
    body::Spring section_{};
    body::Spring spectrum_[GEODE_SOUND_SPECTRUM_POINTS];
    body::Spring eq_[GEODE_SOUND_EQ_BANDS];
};

}  // namespace geode::viz
