#pragma once
#include <algorithm>
#include <cmath>

#include "viz/params/Params.hpp"

// Flying particles (Customize › Effects): sparks in a deep box in front of any style. They come toward the viewer, rise
// or fall, are carried by a swirling wind, stretch with their own speed and take their colours from the picture. This is
// its pure maths; the GL side is FlyPass, the drawing flying_vert.glsl and flying_frag.glsl.
//
// The particles hold no state. Each one's place is a function of its number and four running sums (Clock), so nothing is
// kept on the GPU, a pause holds them exactly, and an export draws the frames the screen drew.
//
// What the music moves is not here: it is the sound graph app/src/main/assets/sound_nodes/flying_particles.json, whose
// outs name the params below, times the user's "Follow the music" (flyMusic).
namespace geode::viz::flying {

inline constexpr const char* kGraphAsset = "sound_nodes/flying_particles.json";

// Below this amount nothing is drawn or kept.
inline constexpr float kOn = 1.0f / 256.0f;
// How long the target outlives the effect going off, on the wall clock.
inline constexpr float kIdleSeconds = 2.0f;
// The particles at amount 1.
inline constexpr int kMost = 9000;

// What a control's 1 means, a second: box depths toward the viewer, box heights up, turns of the wind.
inline constexpr float kTravelRate = 0.42f;
inline constexpr float kRiseRate = 0.22f;
inline constexpr float kWindRate = 0.55f;
// The streak's shutter at Streaks 1.
inline constexpr float kShutterSeconds = 0.16f;
// How Burst follows its slider: about this long to get there, its speed eased over kPushEase, never faster than the last.
inline constexpr float kPushSeconds = 0.14f;
inline constexpr float kPushEase = 0.06f;
inline constexpr float kMaxPushRate = 4.0f;

struct Plan {
    int count = 0;
    float exact = 0.0f;  // the count before rounding: flying_vert fades the last ones by it
    float mix = 0.0f;
    float size = 0.0f;
    float travel = 0.0f;  // a second, in box depths
    float rise = 0.0f;    // a second, in box heights
    float swirl = 0.0f;
    float shutter = 0.0f;  // seconds
    float push = 0.0f;
    bool any() const { return count > 0; }
};

inline float held(float v, float lo, float hi) { return std::isfinite(v) ? std::clamp(v, lo, hi) : lo; }

// Extra effects off (Performance) is off.
inline Plan planFor(const SceneParams& p, bool extraEffects) {
    Plan plan;
    const float amount = held(p.flyAmount, 0.0f, 1.0f);
    if (!extraEffects || amount < kOn) return plan;
    // Few particles are dim ones as well, so the effect comes in from nothing.
    plan.exact = amount * static_cast<float>(kMost);
    plan.count = static_cast<int>(std::ceil(plan.exact));
    plan.mix = std::min(amount * 4.0f, 1.0f);
    plan.size = held(p.flySize, 0.0f, 1.0f);
    plan.travel = kTravelRate * (std::isfinite(p.flySpeed) ? std::clamp(p.flySpeed, -1.0f, 1.0f) : 0.0f);
    plan.rise = kRiseRate * (std::isfinite(p.flyRise) ? std::clamp(p.flyRise, -1.0f, 1.0f) : 0.0f);
    plan.swirl = held(p.flySwirl, 0.0f, 1.0f);
    plan.shutter = kShutterSeconds * held(p.flyStreak, 0.0f, 1.0f);
    plan.push = held(p.flyPush, 0.0f, 1.0f);
    return plan;
}

// The running sums, on the music's clock: a stopped clock moves none of them.
struct Clock {
    float travel = 0.0f;  // box depths, 0..1
    float rise = 0.0f;    // box heights, 0..1
    float wind = 0.0f;    // the wind's own turning, radians
    float push = 0.0f;
    float pushRate = 0.0f;

    void step(const Plan& plan, float dt) {
        if (!(dt > 0.0f)) {
            pushRate = 0.0f;
            return;
        }
        const auto turn = [](float v) { return v - std::floor(v); };
        travel = turn(travel + plan.travel * dt);
        rise = turn(rise + plan.rise * dt);
        // Whole turns of every sine in the shader (flying_vert multiplies it by hundredths), so the wrap shows nowhere.
        wind = std::fmod(wind + kWindRate * dt, 6.2831853f * 100.0f);
        // The burst gathers and lets go: its speed eases as well, so a hard hit neither jumps nor smears in one frame.
        const float wanted = (plan.push - push) / kPushSeconds;
        pushRate += (std::clamp(wanted, -kMaxPushRate, kMaxPushRate) - pushRate) * (1.0f - std::exp(-dt / kPushEase));
        push = std::clamp(push + pushRate * dt, 0.0f, 1.0f);
    }
};

}  // namespace geode::viz::flying
