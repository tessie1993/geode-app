#pragma once

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <mutex>
#include <string>
#include <vector>

#include "sound/SoundFrame.h"

// How long a change of style fades, and what brought it. A shorter fade for a change by hand than for an automatic one
// is much of what feels alive: an automatic change (Auto's timer, the visual playlist, a director moment) fades for a
// ratio of the length by hand (auto = length × 2.7 / 1.7), at most kMaxMs; a change by hand fades for the length
// itself. No tempo enters either.
// Auto marks its changes here (geode_auto_mark_change) before it makes them; each renderer reads the mark
// for the style as it is asked for (its switch then waits for the music: viz/director/ChangeGate). Host-tested in
// core/tests/transition_choice_test.cpp.
namespace geode::viz::transition_choice {

inline constexpr int64_t kMaxMs = 5000;
// The two fades: by hand, and automatic.
inline constexpr double kManualSeconds = 1.7;
inline constexpr double kAutoSeconds = 2.7;

// The fade of an automatic change, from the length by hand (ms).
inline int64_t autoMs(int64_t manualMs) {
    const int64_t m = std::max<int64_t>(manualMs, 1);
    const auto scaled = static_cast<int64_t>(static_cast<double>(m) * (kAutoSeconds / kManualSeconds) + 0.5);
    return std::max(m, std::min(scaled, kMaxMs));
}

inline int64_t durationMs(int64_t manualMs, bool automatic) {
    return automatic ? autoMs(manualMs) : std::max<int64_t>(manualMs, 1);
}

// Auto's marks: which style or preset its next change brings, what brought it, and when. A mark is good for
// kMarkWindowS (the shell asks for the style a moment after marking it) and is read once by each reader. What
// brought it decides where it lands (viz/director/ChangeGate): Auto's timer or playlist (a tick), a director moment
// (a look), or a director moment at a drop.
inline constexpr double kMarkWindowS = 5.0;
inline constexpr size_t kMaxMarks = 8;
inline constexpr int kNotAuto = -1;
inline constexpr int kTick = 0;
inline constexpr int kLook = 1;
inline constexpr int kDrop = 2;

// What an automatic change answers, for how it plays (owner: "build/drop show"): a drop comes in fast, on its beat; a
// breakdown or an outro eases back slowly; anything else as above. No change is a hard cut, so a drop's is the fastest
// fade: one beat, held to kDropMinMs..kDropMaxMs and never longer than the length by hand. Under Reduced Motion a drop
// fades for the length by hand. An ease is the automatic fade times kEaseRatio, at most kMaxMs.
enum class Event { Plain, Drop, Ease };
inline constexpr int64_t kDropMinMs = 300;
inline constexpr int64_t kDropMaxMs = 500;
inline constexpr int64_t kDropNoBeatMs = 300;
inline constexpr double kEaseRatio = 1.6;
static_assert(kDropMinMs <= kDropNoBeatMs && kDropNoBeatMs <= kDropMaxMs);

// The event of a change on its landing frame: `cause` what Auto's mark said (kDrop a drop), `sectionState` Form's
// (GEODE_SECTION_*, -1 none: no tempo, no Form). A change by hand is Plain.
inline Event eventOf(int cause, int sectionState) {
    if (cause == kNotAuto) return Event::Plain;
    if (cause == kDrop) return Event::Drop;
    if (sectionState == GEODE_SECTION_BREAKDOWN || sectionState == GEODE_SECTION_OUTRO) return Event::Ease;
    return Event::Plain;
}

// The fade for `event`, from the length by hand; `beatSeconds` 0 for no beat.
inline int64_t eventMs(int64_t manualMs, bool automatic, Event event, float beatSeconds, bool reducedMotion = false) {
    const int64_t plain = durationMs(manualMs, automatic);
    switch (event) {
        case Event::Drop: {
            if (reducedMotion) return std::max<int64_t>(manualMs, 1);
            const int64_t beat = beatSeconds > 0.0f && beatSeconds < 10.0f ? static_cast<int64_t>(beatSeconds * 1000.0f + 0.5f) : kDropNoBeatMs;
            return std::min(std::clamp(beat, kDropMinMs, kDropMaxMs), std::max(kDropMinMs, manualMs));
        }
        case Event::Ease: return std::min(kMaxMs, std::max(plain, static_cast<int64_t>(static_cast<double>(plain) * kEaseRatio + 0.5)));
        case Event::Plain: break;
    }
    return plain;
}

class Marks {
public:
    struct Mark {
        std::string key;
        uint64_t seq = 0;
        double atS = 0.0;
        int cause = kTick;
    };

    void mark(const std::string& key, double nowS, int cause = kTick) {
        if (key.empty()) return;
        marks_.erase(std::remove_if(marks_.begin(), marks_.end(), [&](const Mark& m) { return m.key == key || nowS - m.atS > kMarkWindowS; }),
                     marks_.end());
        if (marks_.size() >= kMaxMarks) marks_.erase(marks_.begin());
        marks_.push_back(Mark{key, ++seq_, nowS, cause});
    }

    // What brought the mark of `key` within the window and after `seenSeq`, the last mark this reader took;
    // kNotAuto for none.
    int takeCause(const std::string& key, double nowS, uint64_t& seenSeq) const {
        for (const Mark& m : marks_) {
            if (m.key != key || m.seq <= seenSeq || nowS - m.atS > kMarkWindowS || nowS < m.atS) continue;
            seenSeq = m.seq;
            return m.cause;
        }
        return kNotAuto;
    }

    // Whether `key` was marked within the window and after `seenSeq`.
    bool take(const std::string& key, double nowS, uint64_t& seenSeq) const { return takeCause(key, nowS, seenSeq) != kNotAuto; }

private:
    std::vector<Mark> marks_;
    uint64_t seq_ = 0;
};

namespace detail {

struct Shared {
    std::mutex lock;
    Marks marks;
    // Whether the director moment the shell last took was a drop's (Renderer::takeDirectorStyleMoments).
    bool momentDrop = false;
    // Picks by hand so far (geode_auto_hand_pick) and the style the last one chose.
    uint64_t handPicks = 0;
    std::string handPick;
};

inline Shared& shared() {
    static Shared s;
    return s;
}

inline double nowSeconds() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

}  // namespace detail

// Auto is about to bring `key` (a style id) on, for `cause`. Any thread.
inline void markAuto(const std::string& key, int cause = kTick) {
    auto& s = detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    s.marks.mark(key, detail::nowSeconds(), cause);
}

// The shell took a director moment's style change (the last moment's drop or not decides which).
inline void noteMoment(bool drop) {
    auto& s = detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    s.momentDrop = drop;
}

// Auto is about to bring `key` on for the director moment the shell last took.
inline void markMoment(const std::string& key) {
    auto& s = detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    s.marks.mark(key, detail::nowSeconds(), s.momentDrop ? kDrop : kLook);
}

// What brought the change to `key` a reader is asked for now: kNotAuto for a change by hand. `seenSeq` is the
// reader's own.
inline int takeAutoCause(const std::string& key, uint64_t& seenSeq) {
    auto& s = detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    return s.marks.takeCause(key, detail::nowSeconds(), seenSeq);
}

inline bool takeAuto(const std::string& key, uint64_t& seenSeq) { return takeAutoCause(key, seenSeq) != kNotAuto; }

// The user picked `key` (a style id) by hand. Any thread.
inline void handPicked(const std::string& key) {
    auto& s = detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    ++s.handPicks;
    s.handPick = key;
}

// The style the latest pick by hand chose since `seenSeq`, the reader's own; "" when none came since.
inline std::string takeHandPick(uint64_t& seenSeq) {
    auto& s = detail::shared();
    std::lock_guard<std::mutex> lock(s.lock);
    if (s.handPicks == seenSeq) return {};
    seenSeq = s.handPicks;
    return s.handPick;
}

}  // namespace geode::viz::transition_choice
