// Host-side checks for how long a style change fades and what brought it (core/viz/director/TransitionChoice).
// No GL, no device.
//
// What is pinned:
// - a change by hand fades for its own length; Auto's for 2.7/1.7 of it, never shorter,
//   never past 5 s;
// - Auto's mark is read once per reader, only for its own key, only inside the window; a new mark of the
//   same key is read again.
#include <cstdint>
#include <cstdio>
#include <string>

#include "viz/director/TransitionChoice.hpp"

namespace tc = geode::viz::transition_choice;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

}  // namespace

int main() {
    check(tc::durationMs(1200, false) == 1200, "by hand: the length itself");
    check(tc::durationMs(1700, true) == 2700, "Auto: 2.7 s for a 1.7 s length");
    check(tc::durationMs(1200, true) > 1200, "Auto fades longer than a change by hand");
    check(tc::durationMs(4000, true) == tc::kMaxMs, "Auto's fade stops at 5 s");
    check(tc::durationMs(5000, true) == 5000, "Auto never fades shorter than by hand");
    check(tc::durationMs(0, false) == 1 && tc::durationMs(-5, true) >= 1, "a zero length never divides by zero");

    tc::Marks marks;
    uint64_t renderer = 0;
    uint64_t wallpaper = 0;
    marks.mark("neon_chrome_sea", 10.0);
    check(!marks.take("hex_hive", 10.5, renderer), "a mark is for its own style only");
    check(marks.take("neon_chrome_sea", 10.5, renderer), "the switch Auto marked is Auto's");
    check(!marks.take("neon_chrome_sea", 11.0, renderer), "a mark is read once per reader");
    check(marks.take("neon_chrome_sea", 11.0, wallpaper), "another reader reads it too");
    marks.mark("hex_hive", 20.0);
    check(!marks.take("hex_hive", 20.0 + tc::kMarkWindowS + 0.1, renderer), "a mark past its window is a change by hand");
    marks.mark("neon_chrome_sea", 30.0);
    check(marks.take("neon_chrome_sea", 30.2, renderer), "a new mark of the same style is read again");
    for (int i = 0; i < 20; ++i) marks.mark("style_" + std::to_string(i), 40.0);
    uint64_t fresh = 0;
    check(marks.take("style_19", 40.0, fresh), "the newest marks are kept");

    uint64_t live = 0;
    tc::markAuto("fluid_ink");
    check(tc::takeAuto("fluid_ink", live), "the process-wide mark reaches a reader");
    check(!tc::takeAuto("fluid_ink", live), "and only once");

    // What brought Auto's change, as the shell names it: every reader reads the same cause, process-wide.
    uint64_t screen = 0;
    uint64_t cast = 0;
    tc::markAuto("hex_hive", tc::kTick);
    check(tc::takeAutoCause("hex_hive", screen) == tc::kTick && tc::takeAutoCause("hex_hive", cast) == tc::kTick,
          "a timer's change is a tick to every renderer");
    tc::noteMoment(true);
    tc::markMoment("fluid_ink");
    check(tc::takeAutoCause("fluid_ink", screen) == tc::kDrop && tc::takeAutoCause("fluid_ink", cast) == tc::kDrop,
          "a moment's change after a drop's moment is a drop's");
    tc::noteMoment(false);
    tc::markMoment("neon_chrome_sea");
    check(tc::takeAutoCause("neon_chrome_sea", screen) == tc::kLook, "after any other moment, a look's");
    check(tc::takeAutoCause("neon_chrome_sea", screen) == tc::kNotAuto, "read once");
    uint64_t screenHands = 0;
    uint64_t castHands = 0;
    tc::takeHandPick(screenHands);
    tc::takeHandPick(castHands);
    tc::handPicked("hex_hive");
    check(tc::takeHandPick(screenHands) == "hex_hive" && tc::takeHandPick(castHands) == "hex_hive",
          "a pick by hand reaches every renderer with its style");
    check(tc::takeHandPick(screenHands).empty(), "once");

    // The event a change answers picks how it plays: a drop fast on its beat, a breakdown or an outro slow.
    using E = tc::Event;
    check(tc::eventOf(tc::kDrop, GEODE_SECTION_DROP) == E::Drop && tc::eventOf(tc::kLook, GEODE_SECTION_BREAKDOWN) == E::Ease &&
              tc::eventOf(tc::kTick, GEODE_SECTION_OUTRO) == E::Ease && tc::eventOf(tc::kLook, GEODE_SECTION_VERSE) == E::Plain &&
              tc::eventOf(tc::kLook, -1) == E::Plain,
          "a drop's change, an ease back, anything else");
    check(tc::eventOf(tc::kNotAuto, GEODE_SECTION_BREAKDOWN) == E::Plain, "a change by hand plays as itself");
    const float beat128 = 60.0f / 128.0f;
    check(tc::eventMs(1700, true, E::Drop, beat128) == 469, "a drop fades over one beat");
    check(tc::eventMs(1700, true, E::Drop, 60.0f / 60.0f) == tc::kDropMaxMs && tc::eventMs(1700, true, E::Drop, 60.0f / 200.0f) == 300,
          "held to half a second, a fast beat's own");
    check(tc::eventMs(1700, true, E::Drop, 0.05f) == 300 && tc::eventMs(1700, true, E::Drop, 60.0f / 300.0f) == 300,
          "never under 300 ms: no hard cut");
    check(tc::eventMs(400, true, E::Drop, beat128) == 400, "never longer than the length by hand");
    check(tc::eventMs(250, true, E::Drop, beat128) == 300, "nor under the shortest when the length handed in is shorter");
    check(tc::eventMs(1700, true, E::Drop, 0.0f) == tc::kDropNoBeatMs, "with no beat, a short fade");
    // Reduced Motion: a drop fades at the length by hand, never fast.
    check(tc::eventMs(1700, true, E::Drop, beat128, true) == 1700 && tc::eventMs(900, true, E::Drop, beat128, true) == 900,
          "Reduced Motion: a drop fades at the length by hand");
    check(tc::eventMs(1700, true, E::Ease, beat128, true) == tc::eventMs(1700, true, E::Ease, beat128),
          "an ease is already slow: the same under Reduced Motion");
    check(tc::eventMs(1700, true, E::Ease, beat128) == 4320 && tc::eventMs(4000, true, E::Ease, beat128) == tc::kMaxMs,
          "an ease back fades longer than Auto's, at most 5 s");
    check(tc::eventMs(1700, true, E::Plain, beat128) == tc::durationMs(1700, true), "anything else as before");

    if (failures == 0) std::printf("transition_choice_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
