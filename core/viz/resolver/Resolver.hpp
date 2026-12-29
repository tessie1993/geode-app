#pragma once
#include <array>
#include <cstdint>
#include <memory>
#include <string>

#include "viz/resolver/EngineSettings.hpp"
#include "viz/resolver/StyleKnobPlayer.hpp"
#include "sound/SoundFrame.h"
#include "viz/CameraRig.hpp"
#include "viz/director/Director.hpp"
#include "viz/director/DirectorReach.hpp"
#include "viz/params/Params.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/nodes/GraphPlayer.hpp"
#include "viz/nodes/StyleLinks.hpp"

namespace geode::signal {

// The scene params resolver (GLOSSARY): the engine's per-frame chain that turns the params the shell asked
// for into the ones a scene is drawn with. One step a frame, in this order, and nowhere else:
//
//   param fade (the style's own paramFadeSec, or a preset morph; a new style's knobs never glide)
//   → the style's own eight knobs, when the person turned one (viz/resolver/StyleKnobPlayer): into the look, like the next
//   → the sound graph's steady outs, when it has any: its knobs, set into the look as sliders were, so all that follows,
//     Reaction strength's readers too, takes them for the look
//   → the director's shuffle (rolled offsets over the look's params, when its reach asks)
//   → auto-director (its look lies under everything after it)
//   → the director's axes (its behaviour offsets; never a colour) → the director's own modulators (its reach)
//     → what a turned knob sets, back where the look has it: the director leaves it alone
//   → the style's own links (viz/nodes/StyleLinks), or for a style without any its reaction routes (its DNA; the director
//     plays no route) → the style knobs' outs that hear the sound → the sound graph's other outs, when one is loaded (viz/nodes)
//   → Spin (a steady turn on a style that turns)
//   → safety::apply, last, so nothing before it can pass the flash and motion limits
//
// WHY a module of its own (#344): the chain used to sit inside the GL renderer, behind its mutex and
// atomics, reading the process-wide settings live. The order was only visible on a device, and an export heard live
// edits. Here it knows nothing of GL or threads: everything it reads arrives as a plain value (EngineSettings,
// StyleContext, the sound frame, dt), so the order is host-tested in one place (core/tests/resolver_test.cpp), two
// resolvers given the same inputs give the same bits, and every renderer (live, export) runs the same chain.
//
// Single-threaded: no mutex, no atomics. The renderer keeps its lock and atomics and hands the resolver
// copies at its frame latch. Device policy (post-FX), the camera rig and the post pass's integrators stay in the
// renderer, after the step.
//
// It depends on core/sound (the frame) and on the GL-free stage code still in core/viz (Director,
// Reactions, VisualSafety, Catalogue); never on a GL header.
// Later steps (route producers, base plus modulation, one clamp) rebuild behind this interface.

// The chain reads one EngineSettings value a frame (viz/resolver/EngineSettings.hpp): the renderer's SettingsLatch
// hands it the process globals live, or an export's copy pinned at prepare (#350).

// The style on screen this frame.
struct StyleContext {
    const std::string* id = nullptr;  // null when no style is on screen
    float spin = 0.0f;                // SceneRegistry::spinRate of the style: 0 holds still
    const viz::nodes::StyleLinks* links = nullptr;  // what the music moves in this style, stepped; null for none
    std::shared_ptr<const viz::knobs::TurnedKnobs> knobs{};  // the person's knobs of every style; null while all rest
};

// What a style that turns (spinRate 1, Spin at 1, Speed 1) adds to Rotation, in radians a second: a steady
// turn, never set by the sound.
inline constexpr float kSpinRadPerSecond = 0.5f;

class Resolver {
public:
    struct Frame {
        // The params a scene is drawn with, before the renderer's device masks.
        viz::SceneParams params;
        // The director's style moments this step: a look committed at a new section or a drop (Auto
        // changes style on each).
        int styleMoments = 0;
        // The camera rig's music moves: the director's Space and Chaos axes under its look.
        viz::CameraRig::Moves cameraMoves{};
    };

    // Per-renderer configuration, kept until changed. Plain copies; call from the stepping thread.
    void setReactionRoutes(const std::array<viz::ReactRoute, viz::ReactionEngine::kRoutes>& routes) { reactions_.routes = routes; }
    // The sound graph (viz/nodes): nothing until set(). Its hops come from the caller, before the step that shows them.
    viz::nodes::GraphPlayer& soundGraph() { return soundGraph_; }
    // The knobs of the style on screen. step() aims them; a caller with hops to give before the step aims them first.
    StyleKnobPlayer& styleKnobs() { return styleKnobs_; }
    // The last step's `p` for another style drawn beside this one: without what this one's knobs set.
    void liftStyleKnobs(viz::SceneParams& p) const { styleKnobs_.lift(p, displayed_); }
    // A preset morph: the params glide over `seconds`, for three times that long. <= 0 is ignored.
    void beginMorph(float seconds);
    // A new surface: the stages' state starts over (their configuration and the fade are kept).
    void reset();
    // A new play (the director's seed changed): what the reaction matrix learned of the last song (its sections, its
    // melody and chord followers, its smoothed outputs) starts over, so none of it drives the new song's first frames.
    // Routes, the fade and the director (which restarts on its own seed) stay.
    void newPlay();

    // One frame. `heard`: the engine's feeling, null when nothing is heard.
    const Frame& step(const viz::SceneParams& requested, const GeodeSoundFrame& sound, float dt,
                      const EngineSettings& settings, const StyleContext& style,
                      const sound::Emotion::State* heard = nullptr, float fadeDt = -1.0f);

    // The last step's result.
    const Frame& frame() const { return frame_; }

    const viz::Director& director() const { return director_; }
    const viz::DirectorReach& directorReach() const { return directorReach_; }

private:
    viz::ReactionEngine reactions_;
    viz::nodes::GraphPlayer soundGraph_;
    StyleKnobPlayer styleKnobs_;
    viz::Director director_;
    viz::songmap::Follower songPlace_;
    int directorCommitsSeen_ = 0;
    viz::DirectorReach directorReach_;

    // The faded params, before the director; what the next frame fades from.
    viz::SceneParams displayed_;
    float morphFadeSec_ = 0.0f;
    float morphRemainSec_ = 0.0f;
    // The style the last step drew, once one has.
    std::string lastStyle_;
    bool stepped_ = false;
    Frame frame_;
};

}  // namespace geode::signal
