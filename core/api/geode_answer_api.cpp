#include "api/geode_api.h"
#include "api/held_answer.hpp"

extern "C" void geode_answer_release(void) {
    const auto last = std::exchange(geode::api::largeAnswer, {});
    if (last.free) last.free(last.slot);
}
