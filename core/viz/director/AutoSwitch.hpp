#pragma once

#include <algorithm>
#include <optional>
#include <string>

#include "viz/director/ChangeGate.hpp"
#include "viz/director/TransitionChoice.hpp"
#include "viz/params/Params.hpp"

// One renderer's hold on Auto's changes: what Renderer::resolveActiveScene and resolveParams do with a request, in
// the order they do it, so a host test drives the same calls (core/tests/auto_switch_test.cpp).
//
// Each frame, before staging, the request (latched with its params in one section) is heard: Auto's own (the
// shell marked it, transition_choice) waits for its mark on Rhythm's grid (viz/director/ChangeGate), a change by hand
// lands as soon as it is whole. A saved look of the style on screen is Auto's change too, of its params alone. Until
// the change lands the frame draws with the params the last frame drew with, and a preset's morph waits with them,
// so the look's params come in with its style. While it waits, the style staged for it stays guarded by the crash
// quarantine (viz/gl/StyleQuarantine) until its first draws, as on a switch on the frame it was built.
//
// It lets go of a change that will not come: a build that failed, or one still not whole past the wait (it then lands
// whenever it is, as by hand). A pick by hand (transition_choice::handPicked, with the style picked) of the very
// style it waits for lands it at once; one of another style holds it off the screen until the hand's own request
// arrives and replaces it (the shell counts the pick before its request reaches native).
namespace geode::viz::auto_switch {

class Switch {
public:
    // The longest a pick by hand of another style holds Auto's waiting change off the screen for the hand's request.
    static constexpr float kHandWaitSeconds = 2.0f;

    // Each frame, before staging: the frame's request as Renderer::hearRequest hands it over. `id` the style asked for,
    // `onScreen` the one drawing ("" none), `live` false in an export, `hand` the style a pick by hand chose since the
    // last frame ("" none), `take(id)` the cause Auto's mark for `id` gives (transition_choice::kTick, kLook, kDrop) or
    // kNotAuto, read once. A new request is heard with its cause; on the style on screen, Auto's mark is a saved look of
    // it, a change of its params alone.
    template <class Take>
    void ask(const std::string& id, const std::string& onScreen, bool live, const std::string& hand, Take&& take, float dt,
             const change_gate::Grid& grid, const change_gate::Rules& rules) {
        const float step = std::isfinite(dt) && dt > 0.0f ? dt : 0.0f;
        sinceMoment_ += step;
        handWait_ = std::max(0.0f, handWait_ - step);
        if (!hand.empty()) handPick(hand);
        const bool fresh = !heard(id);
        if (!fresh && (!live || id != onScreen)) return;
        const int cause = live ? take(id) : transition_choice::kNotAuto;
        if (!fresh && cause == transition_choice::kNotAuto) return;
        hear(id, cause, onScreen, grid, rules);
    }

    // Whether `id` is the request already heard.
    bool heard(const std::string& id) const { return heard_ && id == id_; }

    // A request: `cause` what Auto's mark says brought it (transition_choice::kTick, kLook, kDrop), kNotAuto for a
    // change by hand or an export. `onScreen` the style drawing now ("" none).
    void hear(const std::string& id, int cause, const std::string& onScreen, const change_gate::Grid& grid, const change_gate::Rules& rules) {
        heard_ = true;
        handWait_ = 0.0f;
        id_ = id;
        cause_ = cause;
        gate_.clear();
        held_.reset();
        paramsOnly_ = false;
        // A change that waits for no mark still waits for its build: the style on screen keeps its own params.
        const bool builds = !onScreen.empty() && id != onScreen && drawnValid_;
        if (cause == transition_choice::kNotAuto || onScreen.empty()) {
            if (builds) held_ = drawn_;
            return;
        }
        paramsOnly_ = id == onScreen;
        using change_gate::Kind;
        const Kind kind = cause == transition_choice::kDrop ? Kind::Drop : cause == transition_choice::kLook ? Kind::Look : Kind::Timer;
        // A moment's change on time: its moment fell on this kind's mark, a moment ago.
        const bool onMark = kind == Kind::Drop ? momentOnBeat_ : momentOnBar_;
        const float late = kind != Kind::Timer && onMark && sinceMoment_ <= change_gate::kMomentSeconds ? sinceMoment_ : -1.0f;
        gate_.request(kind, grid, rules, late);
        if (gate_.mark() == change_gate::Mark::Now) {
            gate_.clear();
            if (builds) held_ = drawn_;
            return;
        }
        if (drawnValid_) held_ = drawn_;
    }

    // A pick by hand of `id`: of the style that waits, it lands as soon as it is whole with the params asked for; of
    // another, what waits stays off the screen until the hand's request replaces it (kHandWaitSeconds at most).
    void handPick(const std::string& id) {
        if (!gate_.waiting()) return;
        if (id == id_) {
            release();
            cause_ = transition_choice::kNotAuto;
        } else {
            handWait_ = kHandWaitSeconds;
        }
    }

    // After staging: whether the requested style may come on screen this frame. `wholeBefore`: it was built before
    // this frame; `ready`: it is built now; `failed`: its build failed for good; `nothingOnScreen`: no style draws.
    bool lands(const change_gate::Grid& grid, float dt, bool wholeBefore, bool ready, bool failed, bool nothingOnScreen) {
        if (!gate_.waiting()) {
            if (ready || failed || nothingOnScreen) held_.reset();
            return true;
        }
        if (handWait_ > 0.0f && !nothingOnScreen) return false;
        if (failed || nothingOnScreen) {
            release();
            return true;
        }
        const bool whole = paramsOnly_ || (wholeBefore && ready);
        if (gate_.step(grid, dt, whole)) {
            release();
            return true;
        }
        if (!whole && gate_.waited() >= gate_.wait() - change_gate::kSlackSeconds) {
            release();
            return true;
        }
        return false;
    }

    // The params the frame draws with: the held look's while a change waits, else those asked for.
    const SceneParams& params(const SceneParams& asked) const { return held_ ? *held_ : asked; }
    // A preset's morph waits with the held look.
    bool holdsMorph() const { return held_.has_value(); }
    // What the frame drew with (resolveParams' latch): the look a change heard next holds.
    void drew(const SceneParams& p) {
        drawn_ = p;
        drawnValid_ = true;
    }

    // This renderer's director asked for a new style on this frame's grid.
    void moment(const change_gate::Grid& grid) {
        sinceMoment_ = 0.0f;
        momentOnBar_ = grid.known && grid.on(change_gate::Mark::Bar);
        momentOnBeat_ = grid.known && grid.on(change_gate::Mark::Beat);
    }

    // The style a change waits for, built and held off the screen: the crash quarantine keeps it guarded alongside
    // whatever stages (StyleQuarantine::frame's `waiting`) until its first draws. "" when none waits.
    const std::string& held() const { return gate_.waiting() && !paramsOnly_ ? id_ : kNone; }

    // The request is Auto's (its switch plays Auto's longer fade).
    bool automatic() const { return cause_ != transition_choice::kNotAuto; }
    // What brought it (transition_choice::kTick, kLook, kDrop; kNotAuto by hand): the event its switch plays
    // (transition_choice::eventOf).
    int cause() const { return cause_; }
    bool waiting() const { return gate_.waiting(); }
    const change_gate::Gate& gate() const { return gate_; }

private:
    void release() {
        gate_.clear();
        held_.reset();
    }

    change_gate::Gate gate_;
    bool heard_ = false;
    std::string id_;
    int cause_ = transition_choice::kNotAuto;
    bool paramsOnly_ = false;
    std::optional<SceneParams> held_;
    SceneParams drawn_;
    bool drawnValid_ = false;
    float sinceMoment_ = 1.0e9f;
    float handWait_ = 0.0f;
    inline static const std::string kNone;
    bool momentOnBar_ = false;
    bool momentOnBeat_ = false;
};

}  // namespace geode::viz::auto_switch
