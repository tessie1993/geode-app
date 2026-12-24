#pragma once
// The attributes an encoder's ES 3 context is made with. Plain integers, no EGL header, so the host test reads
// the same rule output/android/EncoderGl follows.

#include <array>
#include <string_view>

namespace geode::output {

// EGL_CONTEXT_CLIENT_VERSION, EGL_NONE, and EGL_IMG_context_priority's attribute and low level.
inline constexpr int kEglContextClientVersion = 0x3098;
inline constexpr int kEglNone = 0x3038;
inline constexpr int kEglContextPriorityLevel = 0x3100;
inline constexpr int kEglContextPriorityLow = 0x3103;

// Whether the space-separated `extensions` (null when the display gave none) names `name` whole.
inline bool listsExtension(const char* extensions, std::string_view name) {
    std::string_view rest = extensions ? std::string_view(extensions) : std::string_view();
    while (!rest.empty()) {
        const auto space = rest.find(' ');
        if (rest.substr(0, space) == name) return true;
        if (space == std::string_view::npos) break;
        rest.remove_prefix(space + 1);
    }
    return false;
}

// An ES 3 context, at low GPU priority when asked and the display knows the attribute: a file render can wait,
// the picture on screen cannot.
inline std::array<int, 5> encoderContextAttribs(bool lowPriority, const char* extensions) {
    if (lowPriority && listsExtension(extensions, "EGL_IMG_context_priority")) {
        return {kEglContextClientVersion, 3, kEglContextPriorityLevel, kEglContextPriorityLow, kEglNone};
    }
    return {kEglContextClientVersion, 3, kEglNone, kEglNone, kEglNone};
}

}  // namespace geode::output
