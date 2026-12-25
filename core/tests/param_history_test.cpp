// Host-side checks for the look's undo (core/viz/panel/ParamHistory, geode_param_history_*). No GL, no device.
//
// What is pinned:
// - edits within 700 ms fold into one entry, a gap starts a new one, a discrete write is always its own and the
//   next edit after it checkpoints again;
// - the first edit after an undo is always a new entry;
// - undo puts back the look before and stops at an empty stack;
// - an entry brings back the style it was made on;
// - 64 entries at most, the oldest dropped.
#include <cstdio>
#include <string>
#include <vector>

#include "api/geode_api.h"
#include "viz/panel/ParamHistory.hpp"

namespace history = geode::viz::param_history;

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

history::Look look(float v, const char* style = "") { return history::Look{{v, v + 1.0f}, style}; }

float valueOf(const std::optional<history::Look>& l) { return l ? l->frame[0] : -1.0f; }

void foldsADrag() {
    history::History h;
    h.record(look(1), 10'000, false);
    h.record(look(2), 10'300, false);
    h.record(look(3), 10'900, false);
    check(h.state() == history::kCanUndo, "a drag is one undo entry");
    check(valueOf(h.step()) == 1.0f, "undo brings back the look before the drag");
    check(!h.step(), "and nothing older");
    check(h.state() == 0, "nothing is left to undo");
}

void gapStartsAnEntry() {
    history::History h;
    h.record(look(1), 5'000, false);
    h.record(look(2), 5'701, false);
    auto a = h.step();
    auto b = h.step();
    check(valueOf(a) == 2.0f && valueOf(b) == 1.0f, "a pause longer than 700 ms starts a new entry");
}

void exactlyTheGapFolds() {
    history::History h;
    h.record(look(1), 5'000, false);
    h.record(look(2), 5'700, false);
    h.step();
    check(h.state() == 0, "exactly 700 ms still folds");
}

void discreteIsItsOwn() {
    history::History h;
    h.record(look(1), 1'000, false);
    h.record(look(2), 1'100, true);
    h.record(look(3), 1'200, false);
    auto a = h.step();
    auto b = h.step();
    auto c = h.step();
    check(valueOf(a) == 3.0f && valueOf(b) == 2.0f && valueOf(c) == 1.0f,
          "a discrete write is its own entry and the edit after it checkpoints");
}

void anUndoEndsTheDrag() {
    history::History h;
    h.record(look(1), 50'000, false);
    h.record(look(2), 50'000, true);
    h.record(look(3), 50'050, false);
    h.step();
    h.record(look(4), 50'100, false);
    check(valueOf(h.step()) == 4.0f, "after an undo the next edit checkpoints, however close to the last");
}

void depth() {
    history::History h;
    for (int i = 0; i < 77; ++i) h.record(look(static_cast<float>(i)), i, true);
    int steps = 0;
    float last = -1.0f;
    std::optional<history::Look> back;
    while ((back = h.step())) {
        last = back->frame[0];
        ++steps;
    }
    check(steps == 64, "64 entries at most");
    check(last == 13.0f, "the oldest are dropped");
}

void api() {
    const float a[3] = {0.25f, 0.5f, 0.75f};
    float out[3] = {9.0f, 9.0f, 9.0f};
    check(geode_param_history_step(3, out) == nullptr && out[0] == 9.0f, "nothing to undo at start, the frame untouched");
    check(geode_param_history_record(a, 3, "julia", 93'000, 1) == GEODE_PARAM_HISTORY_UNDO, "record reports the bits");
    const char* style = geode_param_history_step(3, out);
    check(style && std::string(style) == "julia" && out[0] == 0.25f && out[2] == 0.75f, "the style and its frame come back");
    check(geode_param_history_state() == 0, "state after the undo");
    geode_param_history_record(a, 3, nullptr, 94'000, 1);
    style = geode_param_history_step(3, out);
    check(style && style[0] == '\0', "a NULL style was \"\"");
}

// A look goes up with the style it was made on, whichever style is up now.
void undoBringsTheStyleBack() {
    history::History h;
    h.record(look(1, "zoom"), 0, true);
    h.record(look(2, "spin"), 0, true);
    const auto last = h.step();
    const auto first = h.step();
    check(valueOf(last) == 2.0f && last->styleId == "spin", "undo puts up the last look on its style");
    check(valueOf(first) == 1.0f && first->styleId == "zoom", "and then the one before, on its own");
}

}  // namespace

int main() {
    undoBringsTheStyleBack();
    foldsADrag();
    gapStartsAnEntry();
    exactlyTheGapFolds();
    discreteIsItsOwn();
    anUndoEndsTheDrag();
    depth();
    api();
    if (failures == 0) std::printf("param_history_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
