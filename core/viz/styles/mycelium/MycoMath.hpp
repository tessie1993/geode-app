#pragma once

namespace geode::viz::myco {

/** The colony's simulation tick: the agent, deposit and blur passes step at this rate, whatever the display runs at. */
constexpr float kTick = 1.0f / 60.0f;

/** At most this many ticks a frame; a longer frame drops the rest, so a slow phone does not fall further behind. */
constexpr int kMaxTicksPerFrame = 2;

/** The agents' step per tick, trail texels: the style's step times Speed, swelling up to half again with the bass. */
inline float stepPerTick(float styleStep, float speed, float envBass, float drive) {
    return styleStep * speed * (1.0f + 0.5f * envBass * drive);
}

/** A frame within this of a whole tick counts as one, so a live 60 Hz display's jittering frames run one tick each. */
constexpr float kTickSlack = 0.25f * kTick;

/** Counts the ticks each frame owes: a fixed-step accumulator, capped per frame, the excess dropped. */
struct TickClock {
    float carry = 0.0f;

    /** The ticks to run for a frame of `dt` seconds: none for no time (or not a number), at most kMaxTicksPerFrame. */
    int advance(float dt) {
        if (!(dt > 0.0f)) return 0;
        carry += dt;
        int n = 0;
        while (n < kMaxTicksPerFrame && carry + kTickSlack >= kTick) {
            carry -= kTick;
            ++n;
        }
        if (n == kMaxTicksPerFrame && carry > 0.0f) carry = 0.0f;
        return n;
    }
};

}  // namespace geode::viz::myco
