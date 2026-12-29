#include "viz/resolver/Resolver.hpp"

#include <algorithm>
#include <cmath>
#include <optional>

#include "viz/modulation/Slew.hpp"
#include "viz/modulation/VisualSafety.hpp"

namespace geode::signal {

namespace {
static_assert(viz::nodes::NodeRunner::kLightRise == viz::ReactionEngine::kLuminanceMinAttack &&
                  viz::nodes::NodeRunner::kLightFall == viz::ReactionEngine::kLuminanceMinRelease,
              "a sound graph's outs keep the reaction routes' luminance floors");
// The id used when no style is on screen.
const std::string kNoStyle;
// The feeling when nothing is heard (FrameReader::forget's).
const sound::Emotion::State kUnheard{};

bool allFinite(const viz::SceneParams& p) {
    for (int i = 0; i < viz::SceneParams::kFieldCount; ++i) {
        if (!std::isfinite(p.getSlot(i))) return false;
    }
    return true;
}
}  // namespace

void Resolver::beginMorph(float seconds) {
    if (seconds <= 0.0f) return;
    morphFadeSec_ = seconds;
    morphRemainSec_ = seconds * 3.0f;
}

void Resolver::reset() {
    // Exactly what a new surface has always reset; the fade and the director's commit count carry on (a reset director
    // counts from 0, so the next commit is a new moment again).
    reactions_.reset();
    director_.reset();
    songPlace_ = {};
    directorReach_.reset();
    soundGraph_.restart();
    styleKnobs_.restart();
}

void Resolver::newPlay() {
    reactions_.reset();
}

const Resolver::Frame& Resolver::step(const viz::SceneParams& asked, const GeodeSoundFrame& sound, float dt,
                                      const EngineSettings& settings, const StyleContext& style,
                                      const sound::Emotion::State* heard, float fadeDt) {
    using viz::SceneParams;
    const std::string& styleId = style.id != nullptr ? *style.id : kNoStyle;
    // One bad step must not stay in the stages' state: a non-finite or negative dt is a stopped step, a non-finite
    // wall step is none, and a non-finite requested value holds what is displayed.
    if (!std::isfinite(dt) || dt < 0.0f) dt = 0.0f;
    if (!std::isfinite(fadeDt)) fadeDt = -1.0f;
    SceneParams held;
    const SceneParams* wanted = &asked;
    if (!allFinite(asked)) {
        held = asked;
        for (int i = 0; i < SceneParams::kFieldCount; ++i) {
            if (!std::isfinite(held.getSlot(i))) held.setSlot(i, displayed_.getSlot(i));
        }
        wanted = &held;
    }
    const SceneParams& requested = *wanted;

    // The glide to the params asked for runs on the caller's own step when it gives one: the renderer's dt stops in
    // silence, and a look put up then must still arrive.
    const float glide = fadeDt >= 0.0f ? fadeDt : dt;
    float morph;
    if (morphRemainSec_ > 0.0f) {
        morphRemainSec_ -= glide;
        morph = morphFadeSec_;
    } else {
        morph = 0.0f;
    }
    const float fade = std::max(requested.paramFadeSec, morph);
    displayed_ = fade <= 0.01f ? requested : viz::lerpParams(displayed_, requested, viz::slew::alpha(glide, fade));
    // What a style knob means is the style's own, so a new style starts on its own knobs, never on a glide from the last
    // style's.
    if (!stepped_ || styleId != lastStyle_) {
        displayed_.knobPulse = requested.knobPulse;
        displayed_.knobTexture = requested.knobTexture;
        displayed_.knobFlow = requested.knobFlow;
        displayed_.knobTone = requested.knobTone;
        displayed_.knobBuild = requested.knobBuild;
        displayed_.knobSpace = requested.knobSpace;
        lastStyle_ = styleId;
        stepped_ = true;
    }

    // The style's knobs, then the graph's, on the glide's step and not the sound's: into the look and into what was asked, so
    // the director finds a turned knob where it would find a moved slider. Never into displayed_, which the next frame fades
    // from.
    styleKnobs_.aim(style.knobs, styleId);
    styleKnobs_.settle(glide);
    const SceneParams* look = &displayed_;
    const SceneParams* lookAsked = &requested;
    std::optional<SceneParams> steadyLook;
    std::optional<SceneParams> steadyAsked;
    if (styleKnobs_.playing() || soundGraph_.steady()) {
        soundGraph_.settle(glide);
        for (SceneParams* to : {&steadyLook.emplace(displayed_), &steadyAsked.emplace(requested)}) {
            styleKnobs_.applySteady(*to);
            soundGraph_.applySteady(*to);
        }
        look = &*steadyLook;
        lookAsked = &*steadyAsked;
    }

    // The auto-director hears the frame first: the reactions and the safety clamp act on top of its look.
    // With its settings and the style on screen, which a section remembers and a style moment steps on from.
    director_.configure(settings.director, settings.directorTuning, styleId);
    // With the song analysed ahead, the director is told where in it this frame is, not only what is heard.
    const std::optional<viz::songmap::Cue> cue = songPlace_.at(settings.songMap, settings.songMs);
    director_.step(sound, heard != nullptr ? *heard : kUnheard, dt, cue ? &*cue : nullptr);
    frame_.styleMoments = 0;
    const bool committed = director_.commits() != directorCommitsSeen_;
    if (committed) {
        directorCommitsSeen_ = director_.commits();
        if (director_.styleMoment()) frame_.styleMoments = 1;
    }
    {
        viz::DirectorReach::Inputs in;
        in.reach = settings.reach;
        in.seed = settings.director.seed;
        in.reducedMotion = settings.reducedMotion;
        in.styleId = &styleId;
        in.weight = director_.weight();
        in.committed = committed;
        in.reason = director_.lastReason();
        in.commit = director_.moment();
        in.energy = director_.target().energy;
        in.wallDt = glide;
        directorReach_.step(*lookAsked, sound, dt, in);
    }
    // The reaction matrix hears the feeling the director heard too (the degree accent, the mood and its tension are
    // sources like any other).
    reactions_.tick(sound, dt, &director_.emotion());
    SceneParams p = director_.applyAxes(director_.apply(directorReach_.applyShuffle(*look)));
    p = directorReach_.applyModulation(p);
    styleKnobs_.keep(p, *look);
    // What the music moves in the style: its own links, or for a style without any the reaction matrix, the routes its id is
    // dealt. Never both: the routes would kick, on the drums, what the links move with the music.
    if (style.links != nullptr && style.links->playing()) {
        style.links->apply(p);
    } else {
        reactions_.apply(p);
    }
    if (styleKnobs_.playing()) styleKnobs_.apply(p);
    // The sound graph, stepped by the hops the frame's sound was read from. Ahead of the clamp, like the matrix.
    if (soundGraph_.loaded()) soundGraph_.apply(p);
    // No stage follows it with routes of its own: the director plays none (owner's rule).
    // Spin: Rotation is a rate the scenes integrate, so a style that turns gets a constant one added, scaled by
    // its own rate, the look's Spin and Speed. Nothing in the sound sets it. Reduced motion scales it next.
    if (style.spin != 0.0f) {
        p.rotation = std::clamp(p.rotation + kSpinRadPerSecond * style.spin * std::clamp(p.motionDrift, 0.0f, 1.0f) * p.speed, -3.0f, 3.0f);
    }
    p = viz::safety::apply(p, settings.reducedMotion);
    // The screen effects move at most their flash-safe depth from the look asked for (the glided request, its knobs in).
    p = viz::safety::limitSwing(p, *look);
    frame_.params = p;
    frame_.cameraMoves = director_.moves();
    return frame_;
}

}  // namespace geode::signal
