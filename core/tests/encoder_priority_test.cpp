// Host test for core/output/EncoderPriority: a file render asks for a low-priority GPU context only where the
// display lists the extension; everything else gets a plain ES 3 context.
//   g++ -std=c++20 -O1 -Wall -Wextra -Werror -Icore core/tests/encoder_priority_test.cpp -o encoder_priority_test
#include <cstdio>

#include "output/EncoderPriority.hpp"

namespace output = geode::output;

namespace {
int failures = 0;
void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        failures++;
    }
}

bool low(bool asked, const char* extensions) {
    const auto attribs = output::encoderContextAttribs(asked, extensions);
    return attribs[2] == 0x3100 && attribs[3] == 0x3103 && attribs[4] == 0x3038;
}
}  // namespace

int main() {
    const char* listed = "EGL_KHR_create_context EGL_IMG_context_priority EGL_ANDROID_recordable";
    check(low(true, listed), "a render on a display that lists the extension is low priority");
    check(low(true, "EGL_IMG_context_priority"), "the only extension listed counts");
    check(!low(false, listed), "a cast keeps the default priority");
    check(!low(true, "EGL_IMG_context_priority_extra"), "a longer name is another extension");
    check(!low(true, nullptr) && !low(true, ""), "no list, no attribute");
    const auto plain = output::encoderContextAttribs(true, "");
    check(plain[0] == 0x3098 && plain[1] == 3 && plain[2] == 0x3038, "the plain context is ES 3 and ends there");
    if (failures == 0) std::printf("encoder_priority_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
