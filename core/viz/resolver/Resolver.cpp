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

viz::macrobank::KnobMods Resolver::knobModsOf() const {
    using viz::macrobank::KnobMods;
    KnobMods mods;
    const auto& rows = matrix_.doc.rows;
    for (size_t i = 0; i < rows.size(); ++i) {
        const viz::modmatrix::Row& r = rows[i];
        if (!r.on || r.dest != viz::LfoTarget::Macro || r.knob <= 0 || r.source.kind == viz::modmatrix::SourceKind::None) continue;
        // How far the row can turn the knob: its amount, one way or both.
        const float amount = std::clamp(r.amount, -1.0f, 1.0f);
        const float lo = r.bipolar ? -std::fabs(amount) : std::min(amount, 0.0f);
        const float hi = r.bipolar ? std::fabs(amount) : std::max(amount, 0.0f);
        const int from = r.source.kind == viz::modmatrix::SourceKind::Lfo ? KnobMods::kWave : KnobMods::kEnvelope;
        mods.add(r.knob, matrix_.rowValue(static_cast<int>(i)), from, lo, hi);
    }
    return mods;
}

void Resolver::reset() {
    // Exactly what a new surface has always reset; the modulators' state, the fade and the director's
    // commit count carry on (a reset director counts from 0, so the next commit is a new moment again).
    reactions_.reset();
    responder_.reset();
    director_.reset();
    songPlace_ = {};
    directorReach_.reset();
    momentWatch_.reset();
    soundGraph_.restart();
    flyingGraph_.restart();
}

void Resolver::newPlay() {
    reactions_.reset();
    momentWatch_.reset();
    matrix_.reset();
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

    // The glide to what the user asked for runs on the caller's own step when it gives one: the renderer's
    // dt stops in silence, and a slider moved then must still arrive.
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
    // style's (reachStyle_ is still the last frame's here).
    if (!reachKnown_ || styleId != reachStyle_) {
        displayed_.knobPulse = requested.knobPulse;
        displayed_.knobTexture = requested.knobTexture;
        displayed_.knobFlow = requested.knobFlow;
        displayed_.knobTone = requested.knobTone;
        displayed_.knobBuild = requested.knobBuild;
        displayed_.knobSpace = requested.knobSpace;
    }

    // The graph's knobs, on the glide's step and not the sound's: into the look and into what was asked, so the director
    // finds a turned knob where it would find a moved slider. Never into displayed_, which the next frame fades from.
    const SceneParams* look = &displayed_;
    const SceneParams* lookAsked = &requested;
    std::optional<SceneParams> steadyLook;
    std::optional<SceneParams> steadyAsked;
    if (soundGraph_.steady()) {
        soundGraph_.settle(glide);
        soundGraph_.applySteady(steadyLook.emplace(displayed_));
        soundGraph_.applySteady(steadyAsked.emplace(requested));
        look = &*steadyLook;
        lookAsked = &*steadyAsked;
    }

    // The auto-director hears the frame first: its look lies under the user's knobs, so the macro bank,
    // the LFOs, the reactions and the safety clamp all still act on top of it.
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
        in.handMask = settings.handMask;
        in.reducedMotion = settings.reducedMotion;
        in.kept = settings.kept;
        in.styleId = &styleId;
        in.weight = director_.weight();
        in.committed = committed;
        in.reason = director_.lastReason();
        in.commit = director_.moment();
        in.energy = director_.target().energy;
        in.wallDt = glide;
        directorReach_.step(*lookAsked, sound, dt, in);
    }
    // The reaction matrix hears the frame before the modulators, so an LFO or an envelope triggered by a source
    // restarts or fires on this frame's hit; its routes still land after them. It hears
    // the feeling the director heard too (the degree accent, the mood and its tension are sources like any other).
    // The Event Responder gives its compiled routes their levels between the matrix's two halves.
    reactions_.stepSignals(sound, dt, &director_.emotion());
    const std::uint32_t moments = momentWatch_.step(reactions_.signals());
    responder_.step(sound, dt, reactions_.signals(), moments, reactions_, glide);
    reactions_.tickRoutes();
    matrix_.tick(dt, sound, reactions_.signals(), {songSeconds_, static_cast<std::uint32_t>(settings.director.seed)});
    // A row on a macro knob turns the knob, not a param: it is added to the knob's turn where the
    // bank runs, so the knob's links move with it, and the user's turn is never rewritten (base plus modulation).
    frame_.knobMods = knobModsOf();
    // Order: the director's shuffle, its look, its axes and modulators, then the user's macro bank and matrix
    // over all of it. The bank adds its offsets to what the director left (base plus modulation), so every
    // stage after it (and the safety clamp) sees the knobbed look.
    if (!reachKnown_ || styleId != reachStyle_) {
        reach_ = viz::macrobank::reachMask(styleId);
        reachStyle_ = styleId;
        reachKnown_ = true;
    }
    const SceneParams shuffled = directorReach_.applyShuffle(*look);
    // A control the user keeps is not the director's to turn, by any of its hands.
    SceneParams p = directorReach_.holdKept(director_.applyAxes(director_.apply(shuffled)), shuffled);
    p = directorReach_.applyModulation(p);
    if (settings.bank) p = viz::macrobank::apply(p, *settings.bank, reach_, &frame_.knobMods);
    matrix_.apply(p);
    // What the music moves in the style: its own links, or for a style without any the routes its id is dealt. Never both:
    // those would kick, on the drums, what the links move with the music. The user's own routes and Song events play on
    // every style, ahead of its links.
    const bool linked = style.links != nullptr && style.links->playing();
    reactions_.apply(p, !linked);
    if (linked) style.links->apply(p);
    // The sound graph, stepped by the hops the frame's sound was read from. Ahead of the clamp, like the matrix.
    if (soundGraph_.loaded()) soundGraph_.apply(p);
    // It only shapes particles that are there: none fly until the user, a knob or a route asks for some.
    if (flyingGraph_.loaded() && p.flyAmount > 0.0f) flyingGraph_.apply(p, std::clamp(p.flyMusic, 0.0f, 1.0f));
    // No stage follows the matrix with routes of its own: the director plays none (owner's rule).
    // Spin: Rotation is a rate the scenes integrate, so a style that turns gets a constant one added, scaled by
    // its own rate, the user's Spin dial and Speed. Nothing in the sound sets it. Reduced motion scales it next.
    if (style.spin != 0.0f) {
        p.rotation = std::clamp(p.rotation + kSpinRadPerSecond * style.spin * std::clamp(p.motionDrift, 0.0f, 1.0f) * p.speed, -3.0f, 3.0f);
    }
    p = viz::safety::apply(p, settings.reducedMotion);
    // The screen effects move at most their flash-safe depth from the look the user set (the glided request, the graph's
    // knobs in).
    p = viz::safety::limitSwing(p, *look);
    frame_.params = p;
    frame_.cameraMoves = directorReach_.holdKept(director_.moves());
    return frame_;
}

}  // namespace geode::signal
