#pragma once
// Private to core/api: the thread_local slot a text answer is handed out from, and the way back for a large one.
#include <cstddef>
#include <string>
#include <utility>

namespace geode::api {

// This thread's last answer worth giving back: a slot is as large as its last answer until the same function is
// called again on the thread, which for a pooled thread may be never.
struct LargeAnswer {
    void* slot = nullptr;
    void (*free)(void* slot) = nullptr;
};
inline thread_local LargeAnswer largeAnswer;

template <class Slot>
void noteLarge(Slot& slot) {
    // Swapped out, not assigned: a string keeps its capacity when it is assigned an empty one.
    largeAnswer = {&slot, [](void* p) {
                       Slot empty;
                       std::swap(*static_cast<Slot*>(p), empty);
                   }};
}

inline const char* hold(std::string& slot, std::string value) {
    constexpr size_t kLarge = 64 * 1024;
    slot = std::move(value);
    if (slot.capacity() > kLarge) noteLarge(slot);
    return slot.c_str();
}

}  // namespace geode::api
