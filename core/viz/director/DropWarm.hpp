#pragma once

#include <cmath>
#include <string>
#include <utility>

// One renderer's warm of a drop's style (owner: "build/drop show"). While Form hears a build, the director foresees the
// moment its drop will make (Director::foreseenDrop) and Auto's pick names the style that moment will land on
// (DirectorStyle's foresee, on a copy of Auto's bag, so nothing is drawn). The renderer stages that style in the
// frames before the drop, as it stages the layer: only once the requested style is whole and no transition runs, one
// target at a time, inside the shared build budget. So when the drop comes and Auto asks for it, it is whole, and its
// change lands on the drop's beat (viz/director/ChangeGate) on a frame that builds nothing.
//
// The warm style is pinned against eviction and kept guarded by the crash quarantine (StyleQuarantine::frame's `warm`)
// until it draws or is let go, kKeepSeconds after the build ends (the drop, or a build that fades). One let go unused
// is handed back once (takeLetGo) so the renderer can evict it; the switch frame arms any style not yet proven, so one
// drawn later from residency is still guarded. A warm build never shows an error or builds inline: one that would is
// abandoned, and that style is not tried again until the build is over. A prediction only: when the drop's moment
// turns out otherwise (another commit came first, a drop that opens no section), Auto's change is R5a's, landing on the
// next beat once whole. Live only: an export warms nothing (its switches are the recorded ones). Host-tested in
// core/tests/transition_programs_test.cpp, in renderFrame's order.
namespace geode::viz::drop_warm {

class Warm {
public:
    // How often the foreseen style is named again while a build runs (Auto's bag may have drawn since).
    static constexpr float kRecheckSeconds = 0.5f;
    // How long the warm style stays pinned once the build is over: the drop's moment, the shell's pick and Auto's
    // change reaching the renderer take a few frames.
    static constexpr float kKeepSeconds = 4.0f;

    // Each frame after the director stepped. `building`: Form hears a build (Director::building), or the analysis
    // ahead of the speaker does; `foresee()` names the drop's style ("" none), called at most every kRecheckSeconds.
    template <class Foresee>
    void step(bool live, bool building, float dt, Foresee&& foresee) {
        const float step = std::isfinite(dt) && dt > 0.0f ? dt : 0.0f;
        if (!live) {
            letGo();
            return;
        }
        if (building) {
            recheck_ -= step;
            if (recheck_ <= 0.0f) {
                std::string id = foresee();
                if (id != id_) letGo();
                id_ = id == abandoned_ ? std::string() : std::move(id);
                recheck_ = kRecheckSeconds;
            }
            keep_ = kKeepSeconds;
            return;
        }
        recheck_ = 0.0f;
        abandoned_.clear();
        keep_ -= step;
        if (keep_ <= 0.0f) letGo();
    }

    // Whether the warm style stages this frame: there is one, it is not built and has not failed, it is neither on
    // screen nor asked for (that one stages as the request), the requested style is whole and no transition runs.
    bool stages(const std::string& requested, const std::string& onScreen, bool built, bool failed, bool requestedPending,
                bool transitionRuns) const {
        return !id_.empty() && id_ != requested && id_ != onScreen && !built && !failed && !requestedPending && !transitionRuns;
    }

    // Its build would have shown an error or built inline: dropped, and not tried again until the build is over.
    void abandon() {
        abandoned_ = id_;
        id_.clear();
    }

    // The style warmed ("" none): pinned and guarded while set.
    const std::string& id() const { return id_; }
    // The style last let go unused ("" none), once: the renderer evicts it unless it is drawn or asked for.
    std::string takeLetGo() { return std::exchange(letGo_, std::string()); }
    // The surface paused, or memory is short: let it go now, pin and guard with it.
    void clear() {
        letGo();
        abandoned_.clear();
    }

private:
    void letGo() {
        if (!id_.empty()) letGo_ = std::move(id_);
        id_.clear();
        keep_ = 0.0f;
        recheck_ = 0.0f;
    }

    std::string id_;
    std::string letGo_;
    std::string abandoned_;
    float keep_ = 0.0f;
    float recheck_ = 0.0f;
};

}  // namespace geode::viz::drop_warm
