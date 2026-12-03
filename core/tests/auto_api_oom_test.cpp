// Host-side checks that the Auto C ABI entries that take a style id (core/api/geode_auto_api.cpp) return when
// memory runs out, instead of letting std::bad_alloc through to JNI. Built and run by tools/host-tests.sh with the
// system compiler; no device.
#include <cstdio>
#include <string>

#include "api/geode_api.h"
#include "throwing_new.hpp"

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

const std::string kStyle = "a_style_id_long_enough_to_need_the_heap_frag";

void marksReturn() {
    int moment = 0;
    int tick = 0;
    {
        const oom::Armed armed;
        geode_auto_mark_change(kStyle.c_str(), GEODE_AUTO_CHANGE_MOMENT);
        moment = oom::thrown;
        geode_auto_mark_change(kStyle.c_str(), GEODE_AUTO_CHANGE_TICK);
        tick = oom::thrown - moment;
    }
    check(moment > 0 && tick > 0, "both marks asked for memory and were refused it");
}

void handPickReturns() {
    int thrown = 0;
    {
        const oom::Armed armed;
        geode_auto_hand_pick(1000, kStyle.c_str());
        thrown = oom::thrown;
    }
    check(thrown > 0, "the hand pick asked for memory and was refused it");
}

}  // namespace

int main() {
    marksReturn();
    handPickReturns();
    if (failures == 0) std::printf("auto_api_oom_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
