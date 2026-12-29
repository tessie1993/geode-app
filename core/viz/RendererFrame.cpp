#include "viz/Renderer.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstring>
#include <random>

#include "sound/DriveGain.hpp"
#include "sound/Form.hpp"
#include "viz/BandTrim.hpp"
#include "viz/passes/Births.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/passes/CompositeGrade.hpp"
#include "viz/passes/EndlessZoom.hpp"
#include "viz/FrameStep.hpp"
#include "viz/nodes/HopFeed.hpp"
#include "viz/clock/TimeBase.hpp"
#include "viz/passes/TwistShape.hpp"
#include "viz/panel/ParamRandomizer.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/gl/SceneTarget.hpp"
#include "viz/director/DirectorStyle.hpp"
#include "viz/director/TransitionChoice.hpp"

namespace geode::viz {

namespace {
// Endless zoom fades in and out over this long when it is switched, on the wall clock.
constexpr float kDiveFadeSeconds = 0.6f;
const std::string kNoScene;
// The last stand-in: every free style marches, so this is the one shader style that does not, a single pass of
// waves on water. It is Pro: shown only when the style on screen and every proven free style will not do.
const std::string kLightScene = catalogue::kPool;
// Liquid mode's hand and sound on the flow (clip units per second into FlowField's kicks), and the
// radius of each kind of kick: a drag moves the liquid about as fast as the finger.
constexpr float kLiquidPush = 1.0f;
constexpr float kLiquidSwirl = 2.4f;
constexpr float kPushRadius = 0.08f;
constexpr float kSwirlRadius = 0.07f;
// How hard the liquid sharpens its own back-trace, and how much extra the style's edges are re-poured.
constexpr float kLiquidSharpen = 0.35f;
constexpr float kLiquidEdge = 0.6f;
// Wall seconds the feedback pass may sit unused before its targets are freed.
constexpr float kFeedbackIdleSeconds = 2.0f;
// Wall seconds the UI blur may sit unused (no sheet over the visual) before its targets are freed.
constexpr float kUiBlurIdleSeconds = 1.0f;
// Wall seconds Glow's blur may sit unused before its targets are freed.
constexpr float kBloomIdleSeconds = 2.0f;
// A sum of frame steps lands within this of its whole seconds (60 steps of 1/60 in float).
constexpr float kStepSumSlack = 1e-4f;
// A speaker that stands this long is paused (the sound engine's own starve time).
constexpr float kListenStillSeconds = 0.25f;

// Each hop to the ones that may want it, null for one that does not.
class HopShare final : public sound::interp::HopListener {
public:
    explicit HopShare(std::array<sound::interp::HopListener*, 3> to) : to_(to) {}
    bool any() const {
        return std::ranges::any_of(to_, [](const auto* one) { return one != nullptr; });
    }
    void hop(const sound::AnalysisThread::Heard& heard) override {
        for (sound::interp::HopListener* one : to_) {
            if (one != nullptr) one->hop(heard);
        }
    }

private:
    std::array<sound::interp::HopListener*, 3> to_;
};
}  // namespace

float Renderer::beginFrame(double timeSeconds) {
    resetFrameState();
    frameNowS_ = timeSeconds;
    const float dt = frameStepSeconds(fixedFps_.load(std::memory_order_relaxed), lastTimeS_, timeSeconds);
    lastTimeS_ = timeSeconds;
    if (settleHoldSeconds_ > 0.0f) settleHoldSeconds_ -= dt;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        frameKnobs_ = styleKnobs_;
        linkedIds_[0] = requestedSceneId_;
        if (frameKnobs_ != nullptr || links_.any() || soundGraphOn_.load(std::memory_order_acquire)) {
            // This frame's band trims for a sound graph's hops, which are read before the frame's params are latched: an
            // export's first hops are trimmed like the rest, at any frame rate.
            soundGraphLook_ = requestedParams_;
        }
        // Before the hops, with the style asked for while none is drawn: an export's first ones reach its knobs too.
        resolver_.styleKnobs().aim(frameKnobs_, activeScene_ ? activeScene_->id() : requestedSceneId_);
    }
    // Outside every lock: a style that comes up has its links read here. The one asked for hears the song while it builds, so
    // it stands in it when it is shown.
    linkedIds_[1] = bornSceneId_;
    linkedIds_[2] = activeScene_ ? activeScene_->id() : kNoScene;
    linkedIds_[3] = outgoingScene_ ? outgoingScene_->id() : kNoScene;
    const bool relinked = links_.play(linkedIds_);
    {
        // Before anything reads it this frame. No analysis yet (nothing heard) leaves the frame silent.
        std::lock_guard<std::mutex> lock(soundLock_);
        if (relinked) {
            linksNeed_ = links_.needs();
            askLinksDetail();
        }
        latchTuning();
        // The engine settings, latched once per frame for the resolver.
        frameSettings_ = latchEngineSettings(timeSeconds);
        sound::SharedAnalysis* heard = sharedSound_ ? sharedSound_.get() : ownSound_.get();
        float fade = 1.0f;
        // What the player told the analysis (core/sound/PlayerSignals), live renderers only: an export hears
        // its own track, with no boundaries but its own and no player fades, so it keeps fadeGain at 1, and
        // counts as the player, so a silent stretch in the track holds the song like a pause does live.
        if (!offscreen_.load(std::memory_order_relaxed)) {
            const bool player = sound::player::heardAsPlayer(fedPlayersRing_.load(std::memory_order_relaxed),
                                                             sound::player::playerIsSource(),
                                                             layerAlone_.load(std::memory_order_relaxed));
            const sound::player::Boundary boundary = sound::player::boundary();
            if (boundary.epoch != boundarySeen_) {
                boundarySeen_ = boundary.epoch;
                if (heard && player) {
                    heard->trackBoundary(boundary.epoch);
                    sectionChangeOwed_ = true;
                }
            }
            if (heard) {
                heard->thread().setPlayerSource(player);
                heard->thread().setAutoGain(sound::player::autoGainSource(
                    player, fedOutputMix_.load(std::memory_order_relaxed), sound::player::micSource()));
                heard->thread().setFadeGain(sound::player::fadeGain());
            }
            if (player) fade = sound::player::fadeGain();
        }
        if (offscreen_.load(std::memory_order_relaxed) && ownSound_) {
            // An export's analysis runs here, inline, on exactly the audio written up to this frame.
            ownSound_->thread().pump(dt);
            ownUnpumped_ = 0;
        }
        if (soundGraphDirty_) {
            resolver_.soundGraph().set(soundGraphSet_);
            soundGraphDirty_ = false;
        } else if (soundKnobsDirty_) {
            resolver_.soundGraph().setKnobs(soundGraphSet_.knobs);
        }
        soundKnobsDirty_ = false;
        if (soundGraphRestart_) {
            resolver_.soundGraph().restart();
            resolver_.styleKnobs().restart();
            links_.restart();
            soundGraphRestart_ = false;
        }
        if (heard) {
            readSound(*heard, dt, fade);
        } else if (soundHeard_) {
            // The source is gone and nothing replaced it: the last frame is not what is playing, so it must not
            // keep the picture moving (the clock runs on its presence) or its reactions fed.
            soundReader_.forget(soundFrame_, soundEmotion_, soundHits_);
            resolver_.soundGraph().restart();
            resolver_.styleKnobs().restart();
            links_.restart();
            soundHeard_ = false;
            frameInputGain_ = 1.0f;
            trimmedValid_ = false;
            sectionChangeOwed_ = false;
            lastListen_ = -1;
            listenStillSeconds_ = 0.0f;
        }
    }
    // No sound, no movement: the picture's clock is the frame's step times the music's rate. A renderer
    // nothing feeds stays still.
    musicRate_ = soundHeard_ ? sound::motionRate(soundFrame_) : 0.0f;
    // On screen the picture idles through a pause or a silence instead of stopping (owner 2026-12-15). An export
    // follows its sound alone, so its frames are as before, and Remove animations still stills it.
    const bool idles = !offscreen_.load(std::memory_order_relaxed) && !frameSettings_.reducedMotion;
    pictureRate_ = idles ? std::max(musicRate_, sound::kMotionIdle) : musicRate_;
    sceneStep_ = dt * pictureRate_;
    timebase::step({sceneStep_, soundHeard_ && (soundFrame_.hardCut > 0.0f || soundFrame_.sectionChange > 0.0f)}, timeSeconds_);
    applyStyleSchedule(dt);
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        // The samples heard since the last frame reach this frame's scenes once; none heard, no PCM (PcmHandoff), and
        // through the automatic input gain the frame's hop was heard through: the raw PCM is what the analysis heard.
        // readSound() above set that gain this frame, from the hop at the listen position, which is where the samples
        // taken here end (both read up to it): no frame of lag. A frame with no analysis keeps the last gain (1 once
        // the source is gone).
        framePcmCount_ = pcm_.take(pcmDeliverScratch_.data(), pcmSideScratch_.data(), frameInputGain_);
    }
    applyUnderlayUpload();
    // An export builds a program on the frame that asks for it, so its frames do not depend on the driver's pace.
    compositePass_.setStaged(!blockingBuilds_.load(std::memory_order_relaxed));
    // And whatever its surface asked for before it was told it is an export, before this frame draws.
    stagedPrograms_.setStaged(!blockingBuilds_.load(std::memory_order_relaxed));
    return dt;
}

void Renderer::readSound(const sound::SharedAnalysis& heard, float dt, float fadeGain) {
    const sound::AnalysisThread& analysis = heard.thread();
    const int64_t head = heard.ring().headFrames();
    // Live: the speaker's sample (never past what was written); an own ring: everything written to it.
    int64_t position = sharedSound_ ? std::min(listenPosition_, head) : head;
    listenStillSeconds_ = position == lastListen_ ? listenStillSeconds_ + dt : 0.0f;
    lastListen_ = position;
    if (position >= 0) heardTo_ = position;
    // A paused speaker, or a stopped one (no sample known), once its writer has stopped and the analysis runs on
    // silence: the frame is that silence, as the renderer's own engine heard it, not the last sample played held
    // forever. The hops the sink still holds fire when the speaker plays them, not now.
    const bool paused = listenStillSeconds_ > kListenStillSeconds && sound::interp::FrameReader::starved(analysis);
    if (paused) position = std::max(position, analysis.newestPosition());
    trimmedValid_ = false;
    // A sound graph is stepped by the very hops this read delivers, so it stands the same at a sample at any frame rate.
    nodes::GraphPlayer& graph = resolver_.soundGraph();
    graph.play(static_cast<std::uint32_t>(frameSettings_.director.seed));
    // So are the turned knobs of the style on screen, by a graph of their own.
    nodes::GraphPlayer& knobs = resolver_.styleKnobs().graph();
    knobs.play(static_cast<std::uint32_t>(frameSettings_.director.seed));
    if (sectionChangeOwed_) {
        graph.oweSectionChange();
        knobs.oweSectionChange();
        links_.oweSectionChange();
    }
    nodes::HopFeed feed(graph, soundGraphLook_, graphAsking_.ring());
    std::optional<nodes::HopFeed> knobFeed;
    if (resolver_.styleKnobs().hears()) knobFeed.emplace(knobs, soundGraphLook_);
    links_.listen(soundGraphLook_, linksAsking_.ring(), static_cast<std::uint32_t>(frameSettings_.director.seed));
    HopShare share({graph.loaded() ? &feed : nullptr, knobFeed ? &*knobFeed : nullptr, links_.any() ? &links_ : nullptr});
    HopShare* const hops = share.any() ? &share : nullptr;
    const bool heardNow = paused ? soundReader_.readStill(analysis, soundFrame_, soundEmotion_, soundHits_, hops)
                                 : soundReader_.read(analysis, position, soundFrame_, soundEmotion_, soundHits_, hops);
    graph.at(position);
    knobs.at(position);
    links_.at(position);
    if (heardNow) soundHeard_ = true;
    // The analysis runs ahead of the speaker by the sink's buffer (~0.5-1 s, sound/interp/PlayoutClock). While a build
    // may be under way, its newest hop says whether it already hears the build or the drop, so the drop's style warms
    // from then (viz/director/DropWarm). One hop read, live only, and only then; nothing drawn ever reads it.
    buildAhead_ = false;
    if (sharedSound_ && heardNow && !paused && !offscreen_.load(std::memory_order_relaxed)) {
        const auto stateOf = [](const GeodeSoundFrame& f) { return std::isfinite(f.sectionState) ? static_cast<int>(std::lround(f.sectionState)) : -1; };
        const bool maybe = stateOf(soundFrame_) == GEODE_SECTION_BUILD || (std::isfinite(soundFrame_.buildUp) && soundFrame_.buildUp >= 0.25f);
        const int64_t newest = maybe ? analysis.newestPosition() : -1;
        if (newest > position) {
            sound::AnalysisThread::Heard ahead;
            if (analysis.hopAt(newest, ahead)) {
                const GeodeSoundFrame& a = ahead.frame;
                buildAhead_ = sound::dropped(a) || stateOf(a) == GEODE_SECTION_BUILD || stateOf(a) == GEODE_SECTION_DROP ||
                              (std::isfinite(a.buildUp) && a.buildUp >= sound::Form::kEventFloor);
            }
        }
    }
    frameInputGain_ = std::pow(10.0f, soundReader_.autoGainDb() / 20.0f);
    if (sectionChangeOwed_ && soundHeard_) {
        // A boundary is the event (the engine's step fired it): Form was reset and cannot fire for eight bars.
        soundFrame_.sectionChange = 1.0f;
        soundHits_.at[offsetof(GeodeSoundFrame, sectionChange) / sizeof(float)] = position;
        sectionChangeOwed_ = false;
    }
    soundFrame_.fadeGain = std::isfinite(fadeGain) ? std::clamp(fadeGain, 0.0f, 1.0f) : 1.0f;
    if (paused) {
        std::fill(std::begin(soundFrame_.waveform), std::end(soundFrame_.waveform), 0.0f);
    } else {
        soundWave_.draw(soundFrame_.waveform, frameInputGain_);
    }
}

Scene* Renderer::resolveActiveScene() {
    std::string& requestedId = requestedIdScratch_;
    int64_t fadeMs = 0;
    {
        // The style and its params in one latch: a look the shell sets between two reads never pairs one's new
        // params with the other's old style (the hold below keeps what the last frame drew).
        std::lock_guard<std::mutex> lock(stateLock_);
        requestedId = requestedSceneId_;
        frameParams_ = requestedParams_;
        frameKnobs_ = styleKnobs_;
        fadeMs = fadeMs_;
    }
    // Picking a style that failed says why again; picking another takes that report down.
    if (requestedId != reportedRequestId_) {
        reportedRequestId_ = requestedId;
        if (prep_.failed(requestedId)) {
            fail(prep_.report(requestedId));
        } else if (prep_.reported(lastError())) {
            fail("");
        }
    }
    // An automatic change waits for its mark on the music's grid while its style stages (viz/director/AutoSwitch).
    frameGrid_ = soundHeard_ ? change_gate::gridOf(soundFrame_, gateMeter_) : change_gate::Grid{};
    hearRequest(requestedId);
    // A style turned off for crashing this driver draws a stand-in, every frame it stays requested: the style on
    // screen, else a free style proven on this driver, else the light one. An export draws no other.
    if (prep_.quarantined(requestedId) && !offscreen_.load(std::memory_order_relaxed)) {
        std::vector<std::string> candidates;
        for (std::string& id : FreeStyles::process().get()) {
            if (quarantine_.proven(id)) candidates.push_back(std::move(id));
        }
        candidates.push_back(kLightScene);
        requestedId = prep_.stageFor(requestedId, activeScene_ ? activeScene_->id() : kNoScene, candidates);
    }
    // Live, a scene not built yet comes back null for a few frames while it is staged; the frame
    // keeps drawing activeScene_ (or a clear when there is none) until it is whole.
    // Whole before this frame: the frame an automatic change lands on builds nothing.
    const bool wholeBefore = builtScene(requestedId) != nullptr;
    Scene* requested = readyScene(requestedId);
    requestedPending_ = requested == nullptr;
    sceneJustSwitched_ = false;
    if (!autoSwitch_.lands(frameGrid_, gateDt_, wholeBefore, requested != nullptr, prep_.failed(requestedId), activeScene_ == nullptr) &&
        requested != nullptr) {
        // Whole, and waiting for its mark: the style on screen keeps drawing.
        requested = activeScene_;
    }
    if (requested && requested != activeScene_) {
        // The build ran inside this frame: the next one steps by 0, not by the build.
        restartClock();
        // What Auto's change answers picks how it plays (transition_choice::Event): a drop comes in fast, with a camera
        // cut where the style flies the rig; a breakdown or an outro eases back slowly. By hand, or in an export (no
        // Auto cause), the plain fade.
        const int formState = soundHeard_ && frameGrid_.known ? static_cast<int>(std::lround(soundFrame_.sectionState)) : -1;
        const transition_choice::Event event = transition_choice::eventOf(autoSwitch_.cause(), formState);
        if (event == transition_choice::Event::Drop && catalogue::fliesCamera(requested->id())) camera_.cutOnDrop();
        if (requested != outgoingScene_) requested->arrive();  // one still leaving never left the picture
        if (activeScene_) {
            outgoingScene_ = activeScene_;
            outgoingParams_ = lastFinalParams_;
            transitionStartS_ = frameNowS_;
            // An export replays its switches as the user made them: never Auto's longer fade (hearRequest).
            playedFadeMs_ = transition_choice::eventMs(fadeMs, autoSwitch_.automatic(), event,
                                                       frameGrid_.known ? frameGrid_.beatSeconds : 0.0f, frameSettings_.reducedMotion);
        }
        // A style not yet proven on this driver is guarded from its first draw however it was built: a drop's warm the
        // drop did not use, an Auto hold a newer request replaced, a spare kept from earlier (arm touches nothing for one
        // proven or armed).
        quarantine_.arm(requested->id());
        activeScene_ = requested;
        sceneJustSwitched_ = true;
        // A new style gets about a second of draws even in silence: its build and first load span frames.
        redrawSeconds_ = kRedrawSeconds;
    }
    return activeScene_;
}

// The frame's request as Auto's hold hears it (viz/director/AutoSwitch). A new one: Auto's own (the shell marked it,
// with what brought it: a tick, a moment's look or a drop) waits for its mark; one by hand, or any change in an
// export, lands as soon as it is whole. A saved look of the style on screen is Auto's change of its params alone. A
// pick by hand of the very style that waits lands it; one of another holds it off the screen for the hand's request.
void Renderer::hearRequest(const std::string& requestedId) {
    const bool live = !offscreen_.load(std::memory_order_relaxed);
    std::string hand = transition_choice::takeHandPick(handPicksSeen_);
    if (!hand.empty()) hand = catalogue::resolveId(hand);
    const director::Tuning& tuning = frameSettings_.directorTuning ? *frameSettings_.directorTuning : director::defaultTuning();
    autoSwitch_.ask(requestedId, activeScene_ ? activeScene_->id() : kNoScene, live, live ? hand : std::string(),
                    [this](const std::string& id) { return transition_choice::takeAutoCause(id, seenAutoMark_); }, gateDt_, frameGrid_,
                    change_gate::rulesOf(tuning));
}

const GeodeSoundFrame& Renderer::trimmedSound(const SceneParams& p) {
    if (bandTrimsAreIdentity(p)) return soundFrame_;
    const std::array<float, 3> key{p.bassGain, p.midGain, p.trebGain};
    if (!trimmedValid_ || key != trimmedKey_) {
        bandTrimInto(soundFrame_, p, trimmedSound_);
        trimmedKey_ = key;
        trimmedValid_ = true;
    }
    return trimmedSound_;
}

SceneParams Renderer::resolveParams(float dt, float wallDt) {
    SceneParams requested;
    {
        // The frame latch: the shell's latest params, morph and routes reach the resolver as copies.
        std::lock_guard<std::mutex> lock(stateLock_);
        requested = autoSwitch_.params(frameParams_);
        if (morphRequested_ && !autoSwitch_.holdsMorph()) {
            resolver_.beginMorph(morphRequestSec_);
            morphRequested_ = false;
        }
        if (reactionRoutesDirty_) {
            resolver_.setReactionRoutes(reactionRoutes_);
            reactionRoutesDirty_ = false;
        }
    }
    signal::StyleContext style;
    style.id = activeScene_ ? &activeScene_->id() : nullptr;
    style.spin = sceneSpin_.load(std::memory_order_relaxed);
    style.knobs = frameKnobs_;
    // The feeling comes from the engine, stepped on the sample clock, so it is the same at every frame rate
    // and in an export. A new seed is a new play: the director forgets the song, the feeling too.
    const sound::Emotion::State* heard = nullptr;
    if (soundHeard_) {
        if (emotionSeeded_ && frameSettings_.director.seed != emotionSeed_) {
            std::lock_guard<std::mutex> lock(soundLock_);
            sound::SharedAnalysis* heard = sharedSound_ ? sharedSound_.get() : ownSound_.get();
            if (heard) heard->newPlay(frameSettings_.director.seed);
            resolver_.newPlay();
        }
        emotionSeed_ = frameSettings_.director.seed;
        emotionSeeded_ = true;
        heard = &soundEmotion_;
    }
    links_.frame(requested.reactAmount, dt);
    const std::shared_ptr<const nodes::StyleLinks> links = activeScene_ ? links_.of(activeScene_->id()) : nullptr;
    style.links = links.get();
    // The chain itself, param fade to safety clamp (viz/resolver/Resolver).
    // The band trims reach the whole chain, not only the scene's own read of the frame: the reactions
    // and the director hear the same bass.
    const signal::Resolver::Frame& out =
        resolver_.step(requested, trimmedSound(requested), dt, frameSettings_, style, heard, wallDt);
    autoSwitch_.drew(requested);
    if (out.styleMoments > 0) {
        autoSwitch_.moment(frameGrid_);
        // The intent first, so a take that sees the count finds the moment's intent with it.
        {
            std::lock_guard<std::mutex> guard(directorIntentLock_);
            directorIntent_ = resolver_.director().styleIntent();
        }
        directorStyleMoments_.fetch_add(out.styleMoments, std::memory_order_acq_rel);
    }
    {
        // Match energy and the drop's warm (viz/director/StyleEnergy, DropWarm): what Auto's timer draws lean toward,
        // and while a build is heard (here, or ahead in the analysis) the style its drop will bring. Live only.
        const bool live = !offscreen_.load(std::memory_order_relaxed);
        const Director& director = resolver_.director();
        if (live) director::publishLean(director.energyLean());
        dropWarm_.step(live, director.building() || buildAhead_, wallDt,
                       [&director] { return director::foresee(director.foreseenDrop()); });
    }
    SceneParams p = out.params;
    // Settings › Performance's extra effects.
    const bool userPostFx = userPostFx_.load(std::memory_order_relaxed);
    // Liquid mode is a mode the user switched on, not an optional pass.
    liveLiquid_ = p.flowEnabled ? liquid::Mode::Full : liquid::Mode::Off;
    if (!userPostFx) p.fluidBloom = false;
    stepShapeGraph(p, dt, wallDt);
    lastFinalParams_ = p;
    ratePhases_.step(p, sceneStep_);
    drift_.step(p.driftX, p.driftY, sceneStep_);
    return p;
}

// Once a frame, after the params resolve: the shape graph follows the drawn params (Spawn, Morph, Formula,
// Fractal, Shapes, Speed), so the style's reaction routes and the Auto Director move it and nothing else does.
// Its glides and crossfades run on the wall step, as the resolver's param fades do; its drift on the music's
// step times Speed, the uTime rule, so a pause or silence holds it.
// The seed is the frame's latched play seed (what settingsLatch_.directorSeed() answers, an export's pinned
// one), so a new play gives the graph new shapes and an export replays the screen's.
void Renderer::stepShapeGraph(const SceneParams& p, float dt, float wallDt) {
    shapes::Inputs in;
    in.seed = frameSettings_.director.seed;
    in.spawn = p.spawn;
    in.morph = p.morph;
    in.formula = p.formula;
    in.fractal = p.fractal;
    in.shapes = p.shapes;
    in.speed = p.speed;
    shapeGraph_.tick(in, wallDt, dt);
}

// A drop's style, foreseen during a build, staged before its drop (viz/director/DropWarm): once the requested style is
// whole and nothing leaves, one target at a time inside the frame's build budget, and only while the stager works for
// nobody else, so it never takes the staging of Liquid mode's next style. Its build is quiet: no error shown for a
// style the user never asked for, never an inline build (one that would is abandoned). A warm let go unused is evicted,
// unless something else draws it or asks for it.
void Renderer::stageDropWarm() {
    const std::string gone = dropWarm_.takeLetGo();
    const std::string& warm = dropWarm_.id();
    if (warm.empty() && gone.empty()) return;
    std::string requestedId;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        requestedId = requestedSceneId_;
    }
    if (!gone.empty() && gone != requestedId && gone != warm && gone != bornSceneId_) {
        const Scene* s = builtScene(gone);
        if (s != nullptr && s != heldScene_) dropScene(gone);  // dropScene keeps what draws
    }
    if (!dropWarm_.stages(requestedId, activeScene_ ? activeScene_->id() : kNoScene, builtScene(warm) != nullptr, prep_.failed(warm),
                          requestedPending_, outgoingScene_ != nullptr)) {
        return;
    }
    if (prep_.active() && prep_.target() != warm) return;
    quietBuild_ = true;
    quietGaveUp_ = false;
    readyScene(warm);
    quietBuild_ = false;
    if (quietGaveUp_) {
        dropWarm_.abandon();
        quietGaveUp_ = false;
    }
}

bool Renderer::ensureTargets() {
    if (!fboA_.ensure(renderWidth_, renderHeight_)) return false;
    // The outgoing style's target lives only while a transition runs: made when one starts, released on the frame
    // after it ends.
    if (!outgoingScene_) {
        fboB_.release();
    } else if (!fboB_.ensure(renderWidth_, renderHeight_)) {
        outgoingScene_ = nullptr;
        outgoingParams_.reset();
    }
    return true;
}

void Renderer::deliverPcm(Scene& scene) {
    // beginFrame took this frame's block (if any) into the scratch buffer; acceptPcm() runs unlocked.
    if (framePcmCount_ > 0) scene.acceptPcmStereo(pcmDeliverScratch_.data(), pcmSideScratch_.data(), framePcmCount_);
}

float Renderer::drawOutgoing(const SceneParams& p, float dt) {
    float progress = 1.0f;
    if (outgoingScene_) {
        progress = std::clamp(static_cast<float>((frameNowS_ - transitionStartS_) * 1000.0 / playedFadeMs_), 0.0f, 1.0f);
        if (progress >= 1.0f) {
            outgoingScene_ = nullptr;
            outgoingParams_.reset();
        } else {
            const SceneParams& op = outgoingParams_ ? *outgoingParams_ : p;
            outgoingScene_->setParams(op);
            deliverPcm(*outgoingScene_);
            updateScene(*outgoingScene_, op, dt);
            outgoingScene_->simulate();
            glBindFramebuffer(GL_FRAMEBUFFER, fboB_.fbo());
            glViewport(0, 0, renderWidth_, renderHeight_);
            glClear(GL_COLOR_BUFFER_BIT);
            const SceneTarget target(fboB_.fbo(), renderWidth_, renderHeight_);
            outgoingScene_->paint(static_cast<float>(timeSeconds_));
            quarantine_.drew(outgoingScene_->id());
        }
    }
    return progress;
}

// A simulation or particle style steps once per draw whatever the step, so a stopped clock keeps
// the frame it last drew. A shader style is a function of the clock and redraws the same picture.
bool Renderer::holds(const Scene& scene, const Scene* held) const {
    return frameStill_ && held == &scene && scene.family() != SceneFamily::Shader;
}

void Renderer::updateScene(Scene& scene, const SceneParams& p, float dt) { scene.step(trimmedSound(p), p.speed, sceneStep_, dt); }

void Renderer::drawSceneTarget(Scene& scene, const SceneParams& p, float dt) {
    if (!sceneJustSwitched_ && holds(scene, heldScene_)) {
        // The field holds, but a scene that draws the rig owes a moved eye a new picture of it.
        if (!scene.drawsCamera() || camera_.pose() == heldPose_) return;
        heldPose_ = camera_.pose();
        glBindFramebuffer(GL_FRAMEBUFFER, fboA_.fbo());
        glViewport(0, 0, renderWidth_, renderHeight_);
        glClear(GL_COLOR_BUFFER_BIT);
        const SceneTarget target(fboA_.fbo(), renderWidth_, renderHeight_);
        scene.repaintHeld();
        return;
    }
    heldScene_ = &scene;
    heldPose_ = camera_.pose();
    scene.setParams(p);
    deliverPcm(scene);
    updateScene(scene, p, dt);
    scene.simulate();
    glBindFramebuffer(GL_FRAMEBUFFER, fboA_.fbo());
    glViewport(0, 0, renderWidth_, renderHeight_);
    const float keep = scene.trailRetention(p);
    if (keep > 0.0f && !sceneJustSwitched_) {
        trailPass_.apply(p, keep, static_cast<float>(timeSeconds_), dt, fboA_, quadVao_.get(), renderWidth_, renderHeight_);
    } else {
        glClear(GL_COLOR_BUFFER_BIT);
    }
    // After the trail pass: its echo trades fboA_'s framebuffer for its own.
    const SceneTarget target(fboA_.fbo(), renderWidth_, renderHeight_);
    scene.paint(static_cast<float>(timeSeconds_));
    quarantine_.drew(scene.id());
}

void Renderer::composite(float progress, GLuint targetFbo, GLuint liquidTex) {
    CompositePass::Inputs& in = compositeInputs_;
    in.texA = liquidTex != 0 ? liquidTex : fboA_.tex();
    in.texB = physicsOutgoingTex_ != 0 ? physicsOutgoingTex_ : fboB_.tex();
    // Glow's picture is made before the window's framebuffer is bound. It is one of Performance's optional passes;
    // without it the composite lifts the bright parts in place.
    GLuint glow = 0;
    if (lastFinalParams_.bloom > 0.001f && userPostFx_.load(std::memory_order_relaxed)) {
        BloomPass::Frame bf;
        bf.texA = in.texA;
        bf.texB = in.texB;
        bf.progress = outgoingScene_ ? progress : 1.0f;
        bf.width = renderWidth_;
        bf.height = renderHeight_;
        glow = bloomPass_.run(bf, quadVao_.get());
    }
    in.bloomTex = glow != 0 ? glow : compositePass_.zeroTex();
    glBindFramebuffer(GL_FRAMEBUFFER, targetFbo);
    glViewport(0, 0, width_, height_);
    glDisable(GL_BLEND);
    if (targetFbo == 0) {
        // The composite's full-screen triangle writes every pixel of the surface, so a tiler need not reload
        // last frame's colour (or any depth) into tile memory first.
        static constexpr GLenum kSurfaceAttachments[] = {GL_COLOR, GL_DEPTH};
        glInvalidateFramebuffer(GL_FRAMEBUFFER, 2, kSurfaceAttachments);
    } else {
        Framebuffer::discardColorAttachments(GL_FRAMEBUFFER, 1);
    }
    // The smear bends the finished picture by the flow field; Liquid mode rides that field itself.
    fluid::FlowField* ff = overlays_.flow();
    const bool smear = smearWarp_ > 0.0f && ff != nullptr && ff->available();
    in.flowTex = smear ? ff->velocityTex() : compositePass_.zeroTex();
    in.progress = progress;
    in.hasOutgoing = outgoingScene_ != nullptr;
    in.ratio = static_cast<float>(renderWidth_) / static_cast<float>(renderHeight_);
    in.timeSeconds = static_cast<float>(timeSeconds_);
    const SceneParams& fx = lastFinalParams_;
    const double birthsWrap = static_cast<double>(kTimeWrapSeconds);
    in.postBirths = births::compute(static_cast<float>(ratePhases_.wrapped(ParamSlot::speed, birthsWrap)), fx.life);
    in.quadVao = quadVao_.get();
    Scene* other = outgoingScene_ ? outgoingScene_ : activeScene_;
    // The rig's flat projection, for every scene that does not march the 3D pose itself.
    const CameraPose& cam = camera_.pose();
    composite::Source src;
    src.fx = fx;
    src.rotation = static_cast<float>(ratePhases_.wrapped(ParamSlot::rotation, grade::kTau));
    src.flowStrength = smear ? smearWarp_ : 0.0f;
    src.time = in.timeSeconds;
    src.driftX = static_cast<float>(drift_.x);
    src.driftY = static_cast<float>(drift_.y);
    src.camFlat = cam.flat;
    src.camTilt = cam.tilt;
    src.twistSeed = styleVariantSeed(activeScene_->id());
    src.gateA = grade::gateFor(activeScene_->family(), activeScene_->finishesItself());
    src.gateB = grade::gateFor(other->family(), other->finishesItself());
    src.cameraA = !activeScene_->drawsCamera();
    src.cameraB = !other->drawsCamera();
    src.outputHeight = static_cast<float>(height_);
    src.ratio = in.ratio;
    // Settings › Performance's extra effects: Edge glow's and Sharpen's fetches are optional costs.
    src.extraEffects = userPostFx_.load(std::memory_order_relaxed);
    src.glowReady = glow != 0;
    in.terms = composite::describe(src);
    // W00: read this frame's latched underlay straight from CompositePass (it owns the texture -
    // see CompositePass.hpp), the same way uFlow above is read from Overlays.
    in.underlayTex = compositePass_.underlayTexOrZero();
    in.underlayBlend = compositePass_.underlayBlendMode();
    in.underlayAmount = compositePass_.underlayAmount();
    compositePass_.draw(in);
}

void Renderer::stepOverlays(Scene& scene, const SceneParams& p, float dt) {
    // Stepped once per frame ahead of every draw so each scene reads the same anchor.
    touchField_.step(dt);
    stepLiquid(scene, p, dt);
    stepSmear(dt);
}

void Renderer::stepSmear(float dt) {
    smearWarp_ = 0.0f;
    const touch::SmearSettings s{smearOn_.load(std::memory_order_relaxed), smearStrength_.load(std::memory_order_relaxed)};
    // Never in an export, never beside Liquid mode, and, as flow distortion, one of the optional passes: off
    // without Performance's extra effects. The field is built only once smear can run.
    const bool wanted = s.on && !offscreen_.load(std::memory_order_relaxed) && liveLiquid_ == liquid::Mode::Off &&
                        userPostFx_.load(std::memory_order_relaxed);
    fluid::FlowField* ff = wanted ? overlays_.useFlow() : nullptr;
    const bool can = ff != nullptr && ff->available();
    if (!can) {
        smearTrail_.reset();
        smearLinger_.reset();
        return;
    }
    smearTrail_.step(touchField_.points(), dt, s, [&](const touch::SmearKick& k) {
        ff->queueKick(k.x, k.y, k.vx, k.vy, touch::kSmearRadius);
        smearLinger_.kicked();
    });
    if (!smearLinger_.live()) return;
    if (dt > 0.0f) ff->stepTouch(dt, touch::kSmearDissipation);
    smearLinger_.step(dt);
    smearWarp_ = touch::smearWarp(s, smearLinger_.fade(), frameSettings_.reducedMotion);
}

void Renderer::stepCamera(const SceneParams& p, float dt) {
    camera_.setMoves(resolver_.frame().cameraMoves);
    camera_.step(p, dt, frameSettings_.reducedMotion, sceneSpin_.load(std::memory_order_relaxed) != 0.0f, &soundFrame_);
}

void Renderer::render(double timeSeconds, GLuint targetFbo) {
    buildClock_.frameBegun(monotonicSeconds());
    renderFrame(timeSeconds, targetFbo);
    buildClock_.frameEnded(monotonicSeconds());
}

void Renderer::renderFrame(double timeSeconds, GLuint targetFbo) {
    repeated_ = false;
    frameBuilds_.beginFrame();
    // A style turned off after this renderer reported on the request: say it again.
    // A style Auto's change waits for stays guarded until its first draws, as one switched in on its build frame; so
    // does a drop's style warmed ahead of its drop.
    if (quarantine_.frame(prep_.target(), monotonicSeconds(), autoSwitch_.held(), dropWarm_.id()) && applyQuarantine()) reportedRequestId_.clear();
    const float wallDt = beginFrame(timeSeconds);
    gateDt_ = wallDt;
    const float dt = sceneStep_;
    // Memory pressure (#854): shed the spare scenes on this GL thread; what is drawn is pinned. This reaches
    // a surface that is still drawing, so its passes keep their history (#999); one that pauses sheds more
    // at the pause (trimSpares).
    if (SceneResidency::trimSignal().poll(seenTrim_)) {
        trimScenes({}, SceneResidency::shedFor(MemoryTrim::UiHidden, true));
        restartClock();
    }
    Scene* scene = resolveActiveScene();
    // The staged programs (the extras' passes, Morph World's parts) and the steady composite compile on a frame no scene
    // was built in and that did not switch, the staged programs first: one stager's blocking compile per frame at
    // most, and the switch frame's draw is not held up by one.
    if (stagedPrograms_.pending() &&
        frameBuilds_.programsMayStep(stager_.idle(), sceneJustSwitched_, requestedPending_ && prep_.active())) {
        const double now = monotonicSeconds();
        stagedPrograms_.step(now, buildClock_.slice(budgetFps()));
        buildClock_.built(monotonicSeconds() - now);
        frameBuilds_.programsStepped();
    }
    if (compositePass_.staging() &&
        frameBuilds_.transitionsMayStep(stager_.idle(), sceneJustSwitched_, requestedPending_ && prep_.active())) {
        // Out of the same clock as the scene builds: what this frame has left once its draw and any build so far are in.
        const double now = monotonicSeconds();
        compositePass_.step(now, buildClock_.slice(budgetFps()));
        buildClock_.built(monotonicSeconds() - now);
        frameBuilds_.transitionsStepped();
    }
    // Staging, a fresh switch, a transition's two scenes or another build's compiles: not the phone's pace.
    // A target that gave up staging (ScenePrep::Block) and still will not build is not settling.
    const bool staging = requestedPending_ && prep_.active() && prep_.attempts() < ScenePrep::kMaxAttempts;
    if (staging || sceneJustSwitched_ || outgoingScene_ || !stager_.idle() || compositePass_.staging() ||
        stagedPrograms_.pending()) {
        noteSettling();
    }
    if (!offscreen_.load(std::memory_order_relaxed)) logResidency(wallDt);
    restSpares(wallDt);
    if (!scene || !ensureTargets()) {
        stillDrawn_ = false;
        glBindFramebuffer(GL_FRAMEBUFFER, targetFbo);
        glViewport(0, 0, width_, height_);
        glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
        return;
    }
    const SceneParams p = resolveParams(dt, wallDt);
    stageDropWarm();
    // Still: the clock is stopped and nothing the scenes draw from changed since the last frame.
    std::array<float, SceneParams::kFieldCount> wire;
    p.toWire(wire.data());
    const bool sameLook = wire == heldWire_ && heldWidth_ == renderWidth_ && heldHeight_ == renderHeight_;
    if (scene->owesPicture()) redrawFrames_ = std::max(redrawFrames_, 2);
    if (redrawFrames_ > 0) redrawFrames_--;
    if (redrawSeconds_ > 0.0f) {
        redrawSeconds_ -= wallDt;
        if (redrawSeconds_ < kStepSumSlack) redrawSeconds_ = 0.0f;
    }
    frameStill_ = !(dt > 0.0f) && sameLook && redrawFrames_ == 0 && redrawSeconds_ == 0.0f && !outgoingScene_;
    heldWire_ = wire;
    heldWidth_ = renderWidth_;
    heldHeight_ = renderHeight_;
    stepOverlays(*scene, p, dt);
    stepCamera(p, dt);
    const float progress = drawOutgoing(p, dt);
    // A shader style paints its whole frame, so its Trails cannot live in the scene target: they are
    // the feedback pass's sustain. The particle styles keep their own trail (trailRetention). Without
    // Performance's extra effects the pass does not run: Trails are one of the optional passes.
    const bool trails = liquid::shaderTrailsRun(liveLiquid_ == liquid::Mode::Off, p.trails,
                                                scene->family() == SceneFamily::Shader, scene->trailRetention(p),
                                                userPostFx_.load(std::memory_order_relaxed)) &&
                        liquidPass_.ensure(renderWidth_, renderHeight_, false);
    if (!trails) trailsWereOn_ = false;
    if (trails || liveLiquid_ != liquid::Mode::Off) {
        feedbackIdleSeconds_ = 0.0f;
    } else if (feedbackIdleSeconds_ < kFeedbackIdleSeconds - kStepSumSlack) {
        feedbackIdleSeconds_ += wallDt;
        if (feedbackIdleSeconds_ >= kFeedbackIdleSeconds - kStepSumSlack) {
            liquidPass_.releaseTargets();
            bornFbo_.release();
        }
    }
    if (stillRepeats(*scene, p, wallDt, trails, targetFbo)) {
        // The window already shows this frame. What the draw would have freed on its idle clocks is free already.
        repeated_ = true;
        trailPass_.releaseIdle(wallDt, kFeedbackIdleSeconds - kStepSumSlack);
        uiBlurPass_.releaseIdle(wallDt, kUiBlurIdleSeconds - kStepSumSlack);
        bloomPass_.releaseIdle(wallDt, kBloomIdleSeconds - kStepSumSlack);
        return;
    }
    drawSceneTarget(*scene, p, dt);
    // The scene target's trail echo (TrailPass) frees its own target on the same idle window.
    trailPass_.releaseIdle(wallDt, kFeedbackIdleSeconds - kStepSumSlack);
    GLuint shown = trails ? drawTrails(*scene, p, dt, wallDt) : drawLiquid(*scene, p, dt);
    shown = drawDive(*scene, p, wallDt, shown);
    shown = drawPhysics(p, dt, wallDt, shown);
    uiBlurPass_.releaseIdle(wallDt, kUiBlurIdleSeconds - kStepSumSlack);
    bloomPass_.releaseIdle(wallDt, kBloomIdleSeconds - kStepSumSlack);
    // With a blur running the frame is drawn into the blur's own image, which draw() then copies to the
    // window: the window is written once and never read back.
    UiBlurRegion blurRegion;
    GLuint frameFbo = targetFbo;
    if (uiBlurWanted(blurRegion)) {
        if (const GLuint f = uiBlurPass_.beginFrame(blurRegion, width_, height_)) frameFbo = f;
    }
    composite(progress, frameFbo, shown);
    if (compositeHook_) compositeHook_(frameFbo, width_, height_);
    if (frameFbo != targetFbo || blurRegion.active()) uiBlurPass_.draw(blurRegion, targetFbo, width_, height_, quadVao_.get());
    updatePcmWanted();
    noteStillDrawn();
}

// How long every input must have stood the same before a frame is left undrawn: past the idle windows that free
// the feedback, trail, blur and physics targets (they run on the draw), so a skipped frame holds none of them.
constexpr float kRepeatAfterSeconds = 3.0f;
static_assert(kRepeatAfterSeconds > kFeedbackIdleSeconds && kRepeatAfterSeconds > kUiBlurIdleSeconds &&
                  kRepeatAfterSeconds > physics::kIdleSeconds && kRepeatAfterSeconds > kBloomIdleSeconds,
              "a repeated frame runs after every idle window has freed its target");

// True when drawing this frame would repeat the last drawn one exactly, so the buffer on screen is already it.
// Every input the picture reads: the clock stopped (frameStill_: dt 0, same params, no redraw owed), the sound
// frame the shader uniforms and the sound texture come from (and no new PCM block), the touch points, the camera, the size; and no pass
// that runs on the wall clock or feeds back on itself (trails, Liquid mode, dive, physics layers, smear, an outgoing
// scene, the blur and the edge glow, the recording, cast and still taps, an offscreen target). Only a shader style, a
// function of its clock; the others keep their own hold.
bool Renderer::stillRepeats(const Scene& scene, const SceneParams& p, float wallDt, bool trails, GLuint targetFbo) {
    const bool inputsSame = stillDrawn_ && stillTouch_ == touchField_.points() && stillPose_ == camera_.pose() &&
                            stillMarch_ == marchScale_.load(std::memory_order_relaxed) &&
                            stillPostFx_ == userPostFx_.load(std::memory_order_relaxed) &&
                            std::memcmp(&stillSound_, &soundFrame_, sizeof soundFrame_) == 0;
    const bool quiet = inputsSame && frameStill_ && framePcmCount_ == 0 && heldScene_ == &scene && !sceneJustSwitched_ &&
                       scene.family() == SceneFamily::Shader && !requestedPending_ && stager_.idle() &&
                       outgoingScene_ == nullptr && !trails && !liquidOn() &&
                       diveMix_ == 0.0f && !p.endlessZoom && CameraRig::flatDive(p) == 0.0f &&
                       !physics::planFor(p).any() && smearWarp_ == 0.0f && !smearLinger_.live() &&
                       !uiBlurOn_.load(std::memory_order_relaxed) &&
                       !offscreen_.load(std::memory_order_relaxed) && targetFbo == 0;
    stillSeconds_ = quiet ? stillSeconds_ + wallDt : 0.0f;
    return repeatAllowed_ && quiet && stillSeconds_ >= kRepeatAfterSeconds;
}

// After a frame that drew: what it saw, for the next frame to compare with.
void Renderer::noteStillDrawn() {
    stillDrawn_ = true;
    stillSound_ = soundFrame_;
    stillTouch_ = touchField_.points();
    stillPose_ = camera_.pose();
    stillMarch_ = marchScale_.load(std::memory_order_relaxed);
    stillPostFx_ = userPostFx_.load(std::memory_order_relaxed);
}

// The PCM tail (PcmHandoff) is mixed down only while a built scene reads it, or a build is under way that soon will:
// a scene built in the frame it is drawn finds the block it would always have found.
void Renderer::updatePcmWanted() {
    bool wanted = requestedPending_ || prep_.active() || !stager_.idle();
    for (const auto& entry : scenes_) {
        if (entry.second && entry.second->readsPcm()) {
            wanted = true;
            break;
        }
    }
    if (pcmWanted_.load(std::memory_order_relaxed) == wanted) return;
    // Reopened: a held remainder from before the gap is not part of the next block.
    if (wanted) {
        std::lock_guard<std::mutex> lock(stateLock_);
        pcm_.clear();
    }
    pcmWanted_.store(wanted, std::memory_order_relaxed);
}

bool Renderer::uiBlurWanted(UiBlurRegion& region) {
    if (offscreen_.load(std::memory_order_relaxed) || !uiBlurOn_.load(std::memory_order_relaxed)) return false;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        region = uiBlurRegion_;
    }
    return region.active();
}

void Renderer::stepLiquid(Scene& scene, const SceneParams& p, float dt) {
    if (!liquidOn()) {
        liquidWasOn_ = false;
        return;
    }
    if (!liquidWasOn_) {
        // Truly random each play (the user's call): the device's entropy, never the clock or the track.
        std::random_device rd;
        const uint64_t seed = (static_cast<uint64_t>(rd()) << 32) ^ rd();
        liquidDive_.reseed(seed);
        bornClock_.reseed(seed * 0x9E3779B97F4A7C15ull + 1);
        liquidGestures_.reset();
        liquidPass_.reset();
        bornRolled_ = false;
        bornSceneId_.clear();
        liquidWasOn_ = true;
    }
    const liquid::Plan plan = liquid::planFor(liveLiquid_);
    // The fingers down now (TouchField keeps released ones fading at strength < 1).
    const auto& pts = touchField_.points();
    float xy[4] = {0.0f, 0.0f, 0.0f, 0.0f};
    int fingers = 0;
    for (int i = 0; i < TouchField::kMaxPoints; i++) {
        const size_t base = static_cast<size_t>(i * TouchField::kPointStride);
        if (pts[base + 2] < 0.999f) break;
        if (fingers < 2) {
            xy[fingers * 2] = pts[base];
            xy[fingers * 2 + 1] = pts[base + 1];
        }
        fingers++;
    }
    const liquid::GestureOut g = liquidGestures_.step(std::min(fingers, 2), xy, dt);
    const float aspect = static_cast<float>(renderWidth_) / static_cast<float>(std::max(renderHeight_, 1));
    const bool threeD = scene.drawsCamera();
    const bool reducedMotion = frameSettings_.reducedMotion;
    const float rate = threeD ? 0.0f : std::clamp(p.endlessZoomSpeed, 0.0f, endless::kMaxSpeed) * diveFollow_.rate();
    liquidFrame_ = liquidDive_.step(dt, rate, g.steerX * aspect, g.steerY, g.steerWeight, reducedMotion);
    if (threeD) {
        liquidFrame_.scale = 1.0f;
        liquidFrame_.twist = 0.0f;
    }
    const bool trigger = soundFrame_.phrase > 0.5f || sound::sectionChanged(soundFrame_);
    if (bornClock_.step(dt, trigger, soundFrame_.beatConf > 0.35f)) {
        bornRolled_ = false;
        bornSceneId_.clear();
    }
    // The field is asked for on the first frame Liquid mode pours, and there a few frames later (Overlays::useFlow).
    fluid::FlowField* ff = plan.velocityGrid > 0 ? overlays_.useFlow() : nullptr;
    if (ff == nullptr || !ff->available()) return;
    ff->setGrid(plan.velocityGrid, plan.macCormack);
    const float force = std::clamp(p.flowForce, 0.0f, 3.0f);
    if (g.push) ff->queueKick(g.x, g.y, g.vx * kLiquidPush * force, g.vy * kLiquidPush * force, kPushRadius);
    if (std::fabs(g.swirl) > 0.02f) ff->queueVortex(g.x, g.y, g.swirl * kLiquidSwirl * force, kSwirlRadius);
    // The mids drive the swirl: Swirl is what a full mid band reaches.
    SceneParams fp = p;
    fp.flowCurl = std::clamp(p.flowCurl, 0.0f, 50.0f) * (0.4f + 0.6f * std::clamp(soundFrame_.middle, 0.0f, 1.0f));
    overlays_.stepFlow(trimmedSound(p), dt, fp, !offscreen_.load(std::memory_order_relaxed));
}

GLuint Renderer::drawBorn(Scene& scene, const SceneParams& p, float dt) {
    const liquid::Born born = liquid::bornFrom(p.liquidBorn);
    // A re-roll and the next style each draw a whole second scene, so only the full liquid affords them.
    if (liveLiquid_ != liquid::Mode::Full || born == liquid::Born::Live || born == liquid::Born::Forms) return fboA_.tex();
    if (!bornFbo_.ensure(renderWidth_, renderHeight_)) return fboA_.tex();
    if (born == liquid::Born::Rerolled) {
        // A stateful family (the fluid) cannot draw twice in one frame without stepping twice.
        if (scene.family() != SceneFamily::Shader) return fboA_.tex();
        if (!bornRolled_) {
            const uint64_t seed = bornClock_.rollSeed();
            bornParams_ = randomizer::randomize(p, seed, randomizer::Tab::Shape, scene.id(), {});
            bornParams_ = randomizer::randomize(bornParams_, seed ^ 0x5DEECE66Dull, randomizer::Tab::Color, scene.id(), {});
            bornRolled_ = true;
        }
        glBindFramebuffer(GL_FRAMEBUFFER, bornFbo_.fbo());
        glViewport(0, 0, renderWidth_, renderHeight_);
        glClear(GL_COLOR_BUFFER_BIT);
        scene.setParams(bornParams_);
        {
            const SceneTarget target(bornFbo_.fbo(), renderWidth_, renderHeight_);
            scene.paint(static_cast<float>(timeSeconds_));
        }
        scene.setParams(p);
        return bornFbo_.tex();
    }
    // The next style: a flat shader style the born clock picked, staged like the requested one, one target
    // at a time. The one it replaces is released, so a long play does not keep every style it passed.
    if (requestedPending_ || outgoingScene_ != nullptr) return fboA_.tex();
    if (bornSceneId_.empty()) {
        std::vector<std::string> pool;
        for (const std::string& id : catalogue::allIds()) {
            if (id != scene.id() && catalogue::isShaderStyle(id) && !catalogue::isMarched(id) && registry_.knows(id) && !prep_.failed(id)) {
                pool.push_back(id);
            }
        }
        if (pool.empty()) return fboA_.tex();
        bornSceneId_ = pool[static_cast<size_t>(bornClock_.rollSeed() % pool.size())];
        if (!lastBornSceneId_.empty() && lastBornSceneId_ != bornSceneId_) dropScene(lastBornSceneId_);
        lastBornSceneId_ = bornSceneId_;
        if (Scene* spare = builtScene(bornSceneId_)) spare->arrive();
    }
    Scene* next = readyScene(bornSceneId_);
    if (next == nullptr || next == &scene) return fboA_.tex();
    glBindFramebuffer(GL_FRAMEBUFFER, bornFbo_.fbo());
    glViewport(0, 0, renderWidth_, renderHeight_);
    glClear(GL_COLOR_BUFFER_BIT);
    // In the look of the style on screen, but with its own knobs.
    SceneParams own = p;
    resolver_.liftStyleKnobs(own);
    bornKnobs_.aim(frameKnobs_, bornSceneId_);
    bornKnobs_.settle(dt);
    bornKnobs_.applySteady(own);
    next->setParams(own);
    deliverPcm(*next);
    updateScene(*next, own, dt);
    const SceneTarget target(bornFbo_.fbo(), renderWidth_, renderHeight_);
    next->paint(static_cast<float>(timeSeconds_));
    quarantine_.drew(next->id());
    return bornFbo_.tex();
}

GLuint Renderer::drawTrails(const Scene& scene, const SceneParams& p, float dt, float wallDt) {
    namespace motion = liquid::motion;
    if (!trailsWereOn_) {
        // Starts from this frame's style: an old pour must not show.
        liquidPass_.reset();
        trailsWereOn_ = true;
    }
    // The motion is per second and already held to the silence rule, so it steps on the wall clock;
    // the frame clock (dt) has that rule in it too and would apply it twice.
    const float time = static_cast<float>(timeSeconds_);
    const motion::TrailAsk ask{p.trailZoom, p.trailWarp};
    const liquid::echo::WorldEcho* world = liquid::echo::find(scene.id());
    const motion::Motion heard = world != nullptr
                                     ? liquid::echo::motionFor(*world, ask, soundFrame_, time, frameSettings_.reducedMotion)
                                     : motion::trailMotion(ask, soundFrame_, frameSettings_.reducedMotion);
    liquid::LiquidPass::Frame f;
    f.styleTex = fboA_.tex();
    f.bornTex = fboA_.tex();
    f.velocityTex = compositePass_.zeroTex();
    f.styleWidth = renderWidth_;
    f.styleHeight = renderHeight_;
    f.dt = dt;
    f.terms = motion::derive(motion::perFrame(heard, wallDt), time);
    f.inject = endless::feedback::sustainInject(p.trailLength, dt);
    if (world != nullptr) {
        f.echoKeep = liquid::echo::keepFor(*world, p.trailLength, soundFrame_, dt);
        f.echoHue = liquid::echo::hueFor(*world, soundFrame_, dt);
    }
    f.edge = kLiquidEdge;
    f.sharpen = kLiquidSharpen;
    f.bornGain = 0.0f;
    f.feedback = true;
    f.time = static_cast<float>(timeSeconds_);
    f.quadVao = quadVao_.get();
    return liquidPass_.run(f);
}

GLuint Renderer::drawDive(const Scene& scene, const SceneParams& p, float wallDt, GLuint shown) {
    const float wall = std::isfinite(wallDt) ? std::clamp(wallDt, 0.0f, 0.1f) : 0.0f;
    diveFollow_.step(soundFrame_, wall, p.audioDrive, p.diveFollow);
    // Liquid mode's liquid has a dive of its own on a flat style (LiquidMath's Dive), which takes Dive
    // speed there; a 3D style in Liquid mode has none, so the stage is its dive.
    const bool flat = !scene.drawsCamera();
    const bool liquid3d = liquidOn() && !flat;
    const bool zoom = (p.endlessZoom && !(liquidOn() && flat)) || liquid3d;
    // Travel zoom: a flat style's Fly speed (its sign too) travels the same stage.
    const float fly = flat && !liquidOn() ? CameraRig::flatDive(p) : 0.0f;
    const bool on = zoom || fly != 0.0f;
    const bool was = diveMix_ > 0.0f;
    diveMix_ = std::clamp(diveMix_ + (on ? wall : -wall) / kDiveFadeSeconds, 0.0f, 1.0f);
    if (!(diveMix_ > 0.0f)) {
        divePhase_ = 0.0f;
        if (was) divePass_.releaseTarget();
        return shown;
    }
    // The scene clock's own step: no sound, no travel.
    if (on) {
        const float octaves = endless::travel((zoom ? p.endlessZoomSpeed : 0.0f) + fly, diveFollow_);
        divePhase_ = endless::advance(divePhase_, endless::copiesPerSecond(octaves, p.diveSpacing), sceneStep_);
    }
    const auto look = endless::tunnel::lookFor(p, static_cast<float>(renderWidth_) / static_cast<float>(std::max(renderHeight_, 1)));
    const bool plain = shown == 0;
    const GLuint dived =
        divePass_.run(plain ? fboA_.tex() : shown, plain ? renderWidth_ : liquidPass_.width(),
                      plain ? renderHeight_ : liquidPass_.height(), renderWidth_, renderHeight_, divePhase_,
                      diveMix_ * diveMix_ * (3.0f - 2.0f * diveMix_), look, quadVao_.get());
    return dived != 0 ? dived : shown;
}

GLuint Renderer::drawPhysics(const SceneParams& p, float dt, float wallDt, GLuint shown) {
    physicsOutgoingTex_ = 0;
    physics::PhysicsLayers::Frame f;
    f.styleTex = shown != 0 ? shown : fboA_.tex();
    f.width = renderWidth_;
    f.height = renderHeight_;
    // The music's clock, as every simulation steps: silence holds the layers, an export steps exactly 1/fps.
    f.dt = dt;
    f.wallDt = wallDt;
    f.live = !offscreen_.load(std::memory_order_relaxed);
    f.time = static_cast<float>(timeSeconds_);
    f.zeroTex = compositePass_.zeroTex();
    f.quadVao = quadVao_.get();
    f.blocking = blockingBuilds_.load(std::memory_order_relaxed);
    const GLuint layered = physicsLayers_.run(physics::planFor(p), f);
    if (physicsLayers_.building()) noteSettling();
    if (layered == f.styleTex) return shown;
    if (outgoingScene_) physicsOutgoingTex_ = physicsLayers_.over(fboB_.tex());
    return layered;
}

GLuint Renderer::drawLiquid(Scene& scene, const SceneParams& p, float dt) {
    if (!liquidOn()) return 0;
    const liquid::Plan plan = liquid::planFor(liveLiquid_);
    const int w = std::max(static_cast<int>(static_cast<float>(renderWidth_) * plan.liquidScale), 1);
    const int h = std::max(static_cast<int>(static_cast<float>(renderHeight_) * plan.liquidScale), 1);
    if (!liquidPass_.ensure(w, h, true)) return 0;
    fluid::FlowField* ff = overlays_.flow();
    const bool flowing = ff != nullptr && ff->available() && plan.velocityGrid > 0;
    const bool threeD = scene.drawsCamera();
    const liquid::Born born = liquid::bornFrom(p.liquidBorn);
    liquid::LiquidPass::Frame f;
    f.styleTex = fboA_.tex();
    f.bornTex = threeD ? fboA_.tex() : drawBorn(scene, p, dt);
    f.velocityTex = flowing ? ff->velocityTex() : compositePass_.zeroTex();
    f.velScaleX = flowing ? ff->velScaleX() : 0.0f;
    f.velScaleY = flowing ? ff->velScaleY() : 0.0f;
    f.flowing = flowing;
    f.styleWidth = renderWidth_;
    f.styleHeight = renderHeight_;
    f.dt = dt;
    f.terms = liquid::motion::derive(liquid::motion::fromDive(liquidFrame_, static_cast<float>(w) / static_cast<float>(h)),
                                     static_cast<float>(timeSeconds_));
    f.vpX = liquidFrame_.vpX;
    f.vpY = liquidFrame_.vpY;
    const float liquidity = std::clamp(p.flowStrength, 0.0f, 1.0f);
    f.inject = liquid::injectWeight(liquidity, dt);
    f.edge = kLiquidEdge * (1.0f - 0.5f * liquidity);
    f.sharpen = liveLiquid_ == liquid::Mode::Full ? kLiquidSharpen : 0.0f;
    f.bornRadius = liquid::bornRadius(liquidity);
    // A 3D style dives by flying its camera; nothing is born at a vanishing point it does not have.
    f.bornGain = threeD ? 0.0f : bornClock_.gain();
    f.bornMode = born == liquid::Born::Forms ? 3 : 0;
    f.age = static_cast<int>(liquid::ageFrom(p.liquidAge));
    f.surface = static_cast<int>(liquid::surfaceFrom(p.liquidSurface));
    f.feedback = plan.feedback;
    f.shimmer = std::clamp(soundFrame_.high, 0.0f, 1.0f) * 0.8f;
    f.light = std::clamp(soundFrame_.level, 0.0f, 1.0f);
    f.time = static_cast<float>(timeSeconds_);
    f.quadVao = quadVao_.get();
    return liquidPass_.run(f);
}

}  // namespace geode::viz
