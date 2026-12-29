#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <utility>
#include <vector>

// The pure half of staged scene builds (ProgramStager is the GL half). No GL here, so the host
// tests (core/tests/viz_math_test.cpp) drive it frame by frame.
//
// Why staged at all: a style's first build compiles and links every program it draws with, and
// on a software GPU (the CI emulator, slow phones) that is seconds of work. Done inside one
// onDrawFrame, it holds the GLSurfaceView GL thread, and every main-thread call that waits on
// that thread (onPause, onResume, surfaceDestroyed, surfaceChanged) blocks main for the whole
// build: an ANR. So a live renderer builds a new scene across frames, a bounded slice per frame,
// and keeps drawing what it was drawing until the new scene is whole.
namespace geode::viz {

// What one frame may spend on queued program work. The first piece always goes, so a frame
// that is already late still moves the build along; after it, more pieces go while the frame is
// inside its time slice. A blocking compile (no GL_KHR_parallel_shader_compile, so the driver
// compiles on this thread) is capped at one per frame because its cost has no bound we can see
// in advance; cache loads and parallel kicks are cheap and only the time slice limits them.
//
// The slice is what three quarters of the frame budget (stage/SwapPace's FrameBudget: whole refresh
// periods of Swappy's swap interval, one period when Swappy does not pace; StageCore hands it to the
// renderer as its paced rate, never the surface's cap) leaves after the frame's own draw, and never more
// than the fixed 8 ms slice this replaced: that was a whole 120 Hz frame on top of the draw. The last
// quarter is for work outside render() (the frame's jobs, the swap, the other stages) and for the last
// piece, which starts while the slice is not spent and so runs past it. The 8 ms cap stays until a
// phone trace shows a slow frame clock can spare more. The budget is the CPU's: with Swappy
// pipelining, the GPU's half runs in the next one.
class BuildBudget {
public:
    static constexpr int kBlockingPerFrame = 1;
    // The least slice, for a draw that already fills its frame: builds still move, a little a frame.
    static constexpr double kMinSliceSeconds = 0.001;
    // The most a frame gives builds: the fixed slice before the budget sized it.
    static constexpr double kMaxSliceSeconds = 0.008;
    // The share of the budget the frame's draw and builds may take.
    static constexpr double kBudgetShare = 0.75;
    // The rate a frame is sized at before the frame clock says one (the first frames, a free-running surface).
    static constexpr float kUnpacedFps = 60.0f;

    // The slice for a frame budgeted at `budgetFps` (0 when not known) whose draw takes `drawSeconds`, of
    // which builds earlier in the frame already spent `spentSeconds`.
    static double sliceFor(float budgetFps, double drawSeconds, double spentSeconds = 0.0) {
        const float fps = std::isfinite(budgetFps) && budgetFps > 0.0f ? budgetFps : kUnpacedFps;
        const double draw = std::isfinite(drawSeconds) && drawSeconds > 0.0 ? drawSeconds : 0.0;
        const double spent = std::isfinite(spentSeconds) && spentSeconds > 0.0 ? spentSeconds : 0.0;
        const double room = std::min(kMaxSliceSeconds, kBudgetShare / static_cast<double>(fps) - draw);
        return std::max(kMinSliceSeconds, room - spent);
    }

    void begin(double nowS, double sliceS) {
        startS_ = nowS;
        sliceS_ = sliceS;
        pieces_ = 0;
        blocking_ = 0;
    }

    bool allows(double nowS, bool blocking) const {
        if (blocking && blocking_ >= kBlockingPerFrame) return false;
        if (pieces_ == 0) return true;
        return nowS - startS_ < sliceS_;
    }

    void spend(bool blocking) {
        ++pieces_;
        if (blocking) ++blocking_;
    }

    int pieces() const { return pieces_; }

private:
    double startS_ = 0.0;
    double sliceS_ = kMinSliceSeconds;
    int pieces_ = 0;
    int blocking_ = 0;
};

// A live renderer's frame as its builds see it: the draw (a frame's render less the build work in it, the
// slowest of the last kDrawFrames, so one quick frame does not hand the next a slice the usual draw cannot
// spare) and the build work this frame has done so far, so each build step gets what the frame still has.
class BuildClock {
public:
    static constexpr int kDrawFrames = 4;

    void frameBegun(double nowS) {
        startS_ = nowS;
        buildS_ = 0.0;
    }
    void built(double seconds) { buildS_ += seconds; }
    void frameEnded(double nowS) {
        draws_[static_cast<size_t>(next_)] = std::max(0.0, nowS - startS_ - buildS_);
        next_ = (next_ + 1) % kDrawFrames;
    }

    // `budgetFps`: the frame budget's rate (StageCore's paced rate), never the surface's cap.
    double slice(float budgetFps) const { return BuildBudget::sliceFor(budgetFps, drawSeconds(), buildS_); }
    double drawSeconds() const { return *std::max_element(draws_.begin(), draws_.end()); }

private:
    double startS_ = 0.0;
    double buildS_ = 0.0;
    std::array<double, kDrawFrames> draws_{};
    int next_ = 0;
};

// The scene a live frame wants but has not built yet, and what this frame does about it.
//
//  - Attempt: build the scene now with every program build routed through the stager. While any
//    program is not compiled yet the stager hands out a placeholder and marks the attempt
//    deferred; the renderer then drops the half-built scene and keeps drawing the old one. The
//    first attempt therefore only discovers what the scene needs; the next one, made once the
//    stager is idle, takes the compiled programs and succeeds.
//  - Wait: the stager still has work queued or compiling; advance it one budgeted step.
//  - Block: too many attempts came back deferred (a scene whose program list keeps changing),
//    so build it the old way, all at once, rather than never showing it.
//  - GiveUp: the stager has had work for kStallSeconds and finished none of it (a driver that never
//    completes a parallel compile). The renderer reports it and stops asking, as for a failed build.
//
// A target that failed (its programs did not build, or it gave up) is remembered, so the renderer keeps
// drawing the scene it had instead of building the broken one again every frame, until forgive().
class ScenePrep {
public:
    static constexpr int kMaxAttempts = 6;
    static constexpr double kStallSeconds = 30.0;

    enum class Step { Wait, Attempt, Block, GiveUp };

    // True when `id` is not the scene being prepared, which restarts the count; the caller then
    // drops whatever the stager holds for the old target.
    bool retarget(const std::string& id) {
        if (active_ && id == target_) return false;
        target_ = id;
        active_ = true;
        attempts_ = 0;
        stallSinceS_ = -1.0;
        return true;
    }

    // Once per frame after retarget(). `stagerIdle`: nothing queued or compiling. `progress`: a count
    // that moves whenever the stager finishes a piece of work (ProgramStager::progress).
    Step next(bool stagerIdle, double nowS = 0.0, int progress = 0) {
        if (attempts_ >= kMaxAttempts) return Step::Block;
        if (!stagerIdle) {
            if (stallSinceS_ < 0.0 || progress != progress_) {
                stallSinceS_ = nowS;
                progress_ = progress;
            }
            return nowS - stallSinceS_ > kStallSeconds ? Step::GiveUp : Step::Wait;
        }
        stallSinceS_ = -1.0;
        ++attempts_;
        return Step::Attempt;
    }

    // The target is built (or abandoned): the next request starts fresh.
    void done() {
        active_ = false;
        target_.clear();
        attempts_ = 0;
        stallSinceS_ = -1.0;
    }

    // Lasting: a style quarantined for crashing this driver (StyleQuarantine), which no new context or
    // shader edit of another style makes safe to try in this process. A Studio override of the style
    // itself is a different shader, so it may build (overridden()).
    enum class Lasting { No, Yes };

    // `id` did not build: not asked for again until forgive(). `report` is what the stage says about it.
    void fail(const std::string& id, const std::string& report = {}, Lasting lasting = Lasting::No) {
        auto& list = lasting == Lasting::Yes ? lasting_ : failed_;
        if (!find(list, id)) list.push_back(Failure{id, report});
    }
    bool failed(const std::string& id) const { return find(failed_, id) != nullptr || quarantined(id); }
    // Off for crashing this driver, and not drawn by an override.
    bool quarantined(const std::string& id) const { return find(lasting_, id) != nullptr && !overridden(id); }
    // What fail() was told about `id`, said again when the style is picked again; empty for none.
    std::string report(const std::string& id) const {
        if (quarantined(id)) return find(lasting_, id)->report;
        const auto* entry = find(failed_, id);
        return entry ? entry->report : std::string();
    }
    // True when `text` is the report of a failed style, so it can be taken down for another style.
    bool reported(const std::string& text) const {
        if (text.empty()) return false;
        const auto same = [&](const Failure& entry) { return entry.report == text; };
        return std::any_of(failed_.begin(), failed_.end(), same) || std::any_of(lasting_.begin(), lasting_.end(), same);
    }
    // A new context or a changed shader source may build what failed before.
    void forgive() { failed_.clear(); }

    // The styles a Studio shader override draws (viz/glsl/ShaderOverrides).
    void setOverridden(std::vector<std::string> ids) { overridden_ = std::move(ids); }
    bool overridden(const std::string& id) const { return std::find(overridden_.begin(), overridden_.end(), id) != overridden_.end(); }

    // The style a live frame stages for `requested`: itself, unless it is quarantined and not already on screen (a
    // style drawing in this process when a late quarantine lands keeps drawing); else the style on screen, else the
    // first of `candidates` that has not failed (never the request: it is quarantined); the request again when none will do.
    template <typename Candidates>
    const std::string& stageFor(const std::string& requested, const std::string& onScreen, const Candidates& candidates) const {
        if (!quarantined(requested) || onScreen == requested) return requested;
        if (!onScreen.empty() && !failed(onScreen)) return onScreen;
        for (const std::string& candidate : candidates) {
            if (!candidate.empty() && !failed(candidate)) return candidate;
        }
        return requested;
    }

    // True when `id`, a secondary target (the layer, Liquid's next style), must wait because the
    // stager is working for `other`, the other secondary target, which is still wanted. Without this
    // the two retarget each other every frame, so the stager is cleared and neither build ever
    // finishes (#369). A target nobody asks for any more (`other` empty, or not the one being
    // prepared) is taken over instead, so a stale target never blocks.
    bool yieldsTo(const std::string& id, const std::string& other) const {
        return active_ && !other.empty() && other != id && target_ == other;
    }

    bool active() const { return active_; }
    const std::string& target() const { return target_; }
    int attempts() const { return attempts_; }

private:
    std::string target_;
    bool active_ = false;
    int attempts_ = 0;
    double stallSinceS_ = -1.0;
    int progress_ = 0;
    struct Failure {
        std::string id;
        std::string report;
    };
    static const Failure* find(const std::vector<Failure>& list, const std::string& id) {
        const auto it = std::find_if(list.begin(), list.end(), [&](const auto& entry) { return entry.id == id; });
        return it == list.end() ? nullptr : &*it;
    }

    std::vector<Failure> failed_;
    std::vector<Failure> lasting_;
    std::vector<std::string> overridden_;
};

// One frame's turn between a live renderer's three program stagers: the scenes' (readyScene, for the requested
// scene and the secondaries), the staged programs' (StagedPrograms: the extras' passes, Morph World's parts) and
// the library transitions' (TransitionPrograms). Each may do one blocking compile a frame, so the frame gets at
// most one in all only if they take turns; the scenes go first.
class FrameBuilds {
public:
    void beginFrame() {
        scene_ = false;
        programs_ = false;
        transitions_ = false;
    }
    // readyScene went past a built or failed scene this frame: an attempt, a stager step or an inline build.
    void sceneWorked() { scene_ = true; }
    // The transitions may step now, after the requested scene is resolved: only on a frame that built no scene,
    // did not switch and has none pending. The scenes' stager being idle is not enough: it is idle again on the frame
    // a Wait step finished its last compile, and on the switch frame (readyScene clears it once the scene is whole).
    bool transitionsMayStep(bool sceneStagerIdle, bool sceneSwitched, bool scenePending) const {
        return !programs_ && programsMayStep(sceneStagerIdle, sceneSwitched, scenePending);
    }
    void transitionsStepped() { transitions_ = true; }
    // The staged programs step under the transitions' rule and ahead of them: a pass waits for its program, a
    // transition only falls back to the crossfade.
    bool programsMayStep(bool sceneStagerIdle, bool sceneSwitched, bool scenePending) const {
        return sceneStagerIdle && !scene_ && !sceneSwitched && !scenePending;
    }
    void programsStepped() { programs_ = true; }
    // A secondary target (the layer, Liquid's next style) stages after the others step: it waits a frame when
    // either took this one.
    bool sceneMayStage() const { return !programs_ && !transitions_; }

private:
    bool scene_ = false;
    bool programs_ = false;
    bool transitions_ = false;
};

}  // namespace geode::viz
