#include "viz/Renderer.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <ctime>
#include <utility>

#include "output/PreRoll.hpp"
#include "sound/Budget.hpp"
#include "sound/Tuning.hpp"
#include "util/Log.hpp"
#include "util/Trace.hpp"
#include "viz/gl/BuildReport.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/catalogue/StyleProperties.hpp"
#include "viz/director/AutoPlan.hpp"
#include "viz/director/DirectorStyle.hpp"
#include "viz/gl/GlProber.hpp"
#include "viz/glsl/ShaderOverrides.hpp"
#include "viz/passes/Underlay.hpp"
#include "util/WorkHint.hpp"

namespace geode::viz {

namespace {
constexpr const char* kTag = "GeodeRenderer";
constexpr int kPaletteSize = 256;
constexpr int kPaletteRows = 5;
constexpr int kPcmCapacity = 512 * 8;
// A renderer's own ring (Renderer::hearOwn): a second at the capture rate, published a runway at a time.
constexpr int kOwnRingMs = 1000;
constexpr int kOwnRingFrames = sound::budget::ringFrames(kOwnRingMs, sound::budget::kCaptureRateHz);
static_assert(kOwnRingFrames == 1 << 16, "a renderer's own ring changed size");
constexpr int kOwnRingRunway = 1 << 14;
// The app build, from app/build.gradle.kts: an update gets a fresh quarantine (its shaders may be fixed).
#ifndef GEODE_APP_BUILD
#define GEODE_APP_BUILD "dev"
#endif
}  // namespace

Renderer::Renderer(AAssetManager* assets, std::string cacheDir)
    : assets_(assets),
      cacheDir_(std::move(cacheDir)),
      deviceGl_(cacheDir_),
      registry_(assets_, &programCache_, &profile_,
                SceneHost{[this](const std::string& m) { fail(m); },
                          [this] { return marchScale_.load(std::memory_order_relaxed); },
                          [this] { return settingsLatch_.directorSeed(); },
                          [this] { return offscreen_.load(std::memory_order_relaxed); },
                          [this] { return paletteRamp_.active() ? paletteRampTex_.get() : GLuint{0}; },
                          [this] { return &shapeGraph_.packed(); },
                          [this] { return &fields_; },
                          [this] { return userPostFx_.load(std::memory_order_relaxed); }}),
      compositePass_(assets_, &programCache_),
      links_([this](const std::string& path) { return assets_.readAsset(path); },
             [this](const std::string& id) {
                 std::string why;
                 std::vector<nodes::Property> properties =
                     propertiesOf(id, [this](const std::string& path) { return assets_.readAsset(path); }, &why);
                 if (!why.empty()) GEODE_LOGW(kTag, "%s: %s", id.c_str(), why.c_str());
                 return properties;
             },
             [](const std::string& wrong) { GEODE_LOGW(kTag, "%s", wrong.c_str()); }),
      pcm_(kPcmCapacity),
      pcmDeliverScratch_(kPcmCapacity, 0.0f),
      pcmSideScratch_(kPcmCapacity, 0.0f) {
    programCache_.install(cacheDir_);
    resolver_.registerResponseKind(responder::kClock, &clockKind_);
    resolver_.registerResponseKind(responder::kThing, &thingKind_);
    resolver_.registerResponseKind(responder::kFront, &frontKind_);
    resolver_.registerResponseKind(responder::kField, &fieldKind_);
}

Renderer::~Renderer() = default;

void Renderer::setParams(const SceneParams& params) {
    std::lock_guard<std::mutex> lock(stateLock_);
    waitingParams_.set(params, requestedParams_);
}

void Renderer::setParams(const SceneParams& params, const std::string& sceneId) {
    const std::string& id = catalogue::resolveId(sceneId);
    const bool waits = !offscreen_.load(std::memory_order_relaxed) && registry_.knows(id);
    std::lock_guard<std::mutex> lock(stateLock_);
    if (waits && id != requestedSceneId_) {
        waitingParams_.wait(id, params);
    } else {
        waitingParams_.clear();
        requestedParams_ = params;
    }
}

void Renderer::pinLayer(bool on) {
    std::lock_guard<std::mutex> lock(stateLock_);
    if (on) {
        layerFollower_.pin();
    } else {
        layerFollower_.unpin();
    }
}

void Renderer::pinLayer(const layer_state::Layer& layer) {
    std::lock_guard<std::mutex> lock(stateLock_);
    layerFollower_.pin(layer);
}

// Under stateLock_, once a frame from beginFrame. The layer is process-wide (viz/LayerState, #364), so
// the live screen and an export both draw what Customize › Layers set; the
// follower hands it over only when it changed (or once, pinned, in an export). resolveLayerScene turns
// the setting into this renderer's style (viz/LayerPick), and an export's blocking build makes the layer
// scene whole on the first frame that asks for it, like the main scene.
void Renderer::syncLayerLocked() {
    layer_state::Layer layer;
    if (!layerFollower_.poll(layer)) return;
    layerMix_ = layer.mix;
    layerBlend_ = layer.blend;
    layerSetting_ = std::move(layer);
}

void Renderer::setTransition(const std::string& id, int64_t durationMs) {
    std::lock_guard<std::mutex> lock(stateLock_);
    transitionId_ = safety::transitionId(id);
    // A 0ms (or negative) duration turns the progress fraction in
    // drawSecondaryTargets into 0.0/0 == NaN, and NaN never satisfies
    // `progress >= 1.0f`, so the outgoing scene would never be released.
    transitionDurationMs_ = std::max<int64_t>(durationMs, 1);
}

void Renderer::beginParamMorph(float seconds) {
    seconds = clampPresetMorphSec(seconds);
    if (seconds <= 0.0f) return;
    std::lock_guard<std::mutex> lock(stateLock_);
    morphRequested_ = true;
    morphRequestSec_ = seconds;
}

void Renderer::writeAudio(const float* interleaved, int frames, int channels, int sampleRateHz) {
    if (!interleaved || frames <= 0 || channels <= 0 || sampleRateHz <= 0) return;
    // The waveform has its own lock, so the player's thread never waits on the frame's long hold of soundLock_;
    // a live renderer, which a shared analysis hears for, takes that lock not at all.
    soundWave_.write(interleaved, frames, channels, sampleRateHz);
    linkExport();
    if (!sharedHeard_.load(std::memory_order_acquire)) {
        std::lock_guard<std::mutex> lock(soundLock_);
        if (!sharedSound_) hearOwn(interleaved, frames, channels, sampleRateHz);
    }
    // The raw PCM is what this renderer just heard (#360): one ring, one cursor, every surface.
    // Taken under its own lock, never nested in soundLock_, so the two locks have no order to keep.
    if (!pcmWanted_.load(std::memory_order_relaxed)) return;
    std::lock_guard<std::mutex> lock(stateLock_);
    pcm_.write(interleaved, frames, channels, sampleRateHz);
}

// An export's audio is written on the thread that draws it, its pre-roll before the first frame: the analysis works out
// what its style's links need from there, so its slow parts have settled by then.
void Renderer::linkExport() {
    if (!offscreen_.load(std::memory_order_relaxed)) return;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        if (requestedSceneId_ == linkedIds_[0]) return;
        linkedIds_[0] = requestedSceneId_;
    }
    if (!links_.play(linkedIds_)) return;
    std::lock_guard<std::mutex> lock(soundLock_);
    linksNeed_ = links_.needs();
    askLinksDetail();
}

// Under soundLock_: audio only this renderer hears, into its own ring and analysis.
void Renderer::hearOwn(const float* interleaved, int frames, int channels, int sampleRateHz) {
    latchTuning();
    const bool offscreen = offscreen_.load(std::memory_order_relaxed);
    if (!ownSound_) {
        try {
            sound::AnalysisThread::setWorkReporter(&util::reportThreadWork);
            ownRing_ = std::make_shared<audio::ingest::PcmRing>(kOwnRingFrames, 2, kOwnRingRunway);
            ownSound_ = std::make_shared<sound::SharedAnalysis>(ownRing_);
        } catch (...) {
            // No memory: this block is not analysed, the next one tries again.
            ownSound_.reset();
            ownRing_.reset();
            return;
        }
        ownSound_->thread().setTuning(soundTuning_);
        // An export's track is the player from its first sample, the pre-roll's included (beginFrame), and its
        // analysis runs inline; a live one runs on its own thread.
        if (offscreen) {
            ownSound_->thread().setPlayerSource(true);
        } else {
            ownListening_ = sound::SharedAnalysis::Listening(ownSound_);
        }
        ownUnpumped_ = 0;
        soundReader_.restart();
        soundGraphRestart_ = true;
        // Before its first sample, so an export's graph hears the whole of it, the pre-roll too.
        askGraphDetail();
        askLinksDetail();
    }
    for (int done = 0; done < frames;) {
        const int n = std::min(frames - done, kOwnRingRunway);
        // An export's pre-roll is written whole before frame 0: pumped before the ring could lap the analysis.
        if (offscreen && ownUnpumped_ + n > kOwnRingFrames / 2) {
            ownSound_->thread().pump(0.0f);
            ownUnpumped_ = 0;
        }
        ownRing_->writeFloat(interleaved + static_cast<size_t>(done) * static_cast<size_t>(channels), n, channels,
                             sampleRateHz);
        ownUnpumped_ += n;
        done += n;
    }
}

void Renderer::hearAnalysis(std::shared_ptr<sound::SharedAnalysis> analysis) {
    std::lock_guard<std::mutex> lock(soundLock_);
    latchTuning();
    if (analysis == sharedSound_) return;
    sharedSound_ = std::move(analysis);
    sharedHeard_.store(sharedSound_ != nullptr, std::memory_order_release);
    soundReader_.restart();
    soundGraphRestart_ = true;
    askGraphDetail();
    askLinksDetail();
    heardTo_ = -1;
    if (!sharedSound_) return;
    // Nothing of the last source stays if this analysis has no hop to read yet (the mic off, and nothing played).
    soundReader_.forget(soundFrame_, soundEmotion_, soundHits_);
    soundHeard_ = false;
    sharedSound_->thread().setTuning(soundTuning_);
    ownListening_ = {};
    ownSound_.reset();
    ownRing_.reset();
}

void Renderer::resetAudio(int64_t from) {
    {
        std::lock_guard<std::mutex> lock(soundLock_);
        soundWave_.reset();
        soundGraphRestart_ = true;
        // A seek drops what the sink still held, which the shared analysis, ahead of the speaker, already heard: its
        // hits are never played, so the next read must not fire them.
        if (sharedSound_ && heardTo_ >= 0 && from > heardTo_) soundReader_.heardThrough(sharedSound_->thread(), from - 1);
        // The shared analysis restarts at the epoch on its own; the own ring starts one.
        if (!sharedSound_ && ownRing_) ownRing_->beginEpoch();
    }
    std::lock_guard<std::mutex> lock(stateLock_);
    pcm_.clear();
}

bool Renderer::endPreRoll(int64_t rangeStartMs) {
    {
        std::lock_guard<std::mutex> lock(soundLock_);
        if (!ownSound_ || ownRing_->headFrames() <= 0) return false;
        if (output::endPreRoll(ownSound_->thread(), soundReader_, ownRing_->headFrames(), output::preRollFor(rangeStartMs))) {
            sectionChangeOwed_ = true;
        }
        ownUnpumped_ = 0;
    }
    std::lock_guard<std::mutex> lock(stateLock_);
    pcm_.clear();
    return true;
}

void Renderer::setSoundTuning(const GeodeSoundTuning& tuning) {
    // Clamped here, so a NaN Reactivity reaches the engine as the default one, not a NaN.
    const GeodeSoundTuning clamped = sound::tuning::clamp(tuning);
    soundWave_.setTrimDb(clamped.inputTrimDb);
    std::lock_guard<std::mutex> lock(tuningLock_);
    tuningNext_ = clamped;
    tuningNew_.store(true, std::memory_order_release);
}

void Renderer::latchTuning() {
    if (!tuningNew_.load(std::memory_order_acquire)) return;
    {
        std::lock_guard<std::mutex> lock(tuningLock_);
        soundTuning_ = tuningNext_;
        tuningNew_.store(false, std::memory_order_relaxed);
    }
    if (sharedSound_) sharedSound_->thread().setTuning(soundTuning_);
    if (ownSound_) ownSound_->thread().setTuning(soundTuning_);
}

double Renderer::monotonicSeconds() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

void Renderer::setFluidInjectionShaders(const std::string& forceSrc, const std::string& dyeSrc) {
    std::lock_guard<std::mutex> lock(stateLock_);
    fluidForceSrc_ = forceSrc;
    fluidDyeSrc_ = dyeSrc;
    fluidInjectionDirty_ = true;
}

int Renderer::takeDirectorStyleMoments() {
    const int moments = directorStyleMoments_.exchange(0, std::memory_order_acq_rel);
    if (moments > 0) {
        std::lock_guard<std::mutex> guard(directorIntentLock_);
        director::publishStyleIntent(directorIntent_);
        transition_choice::noteMoment(directorIntent_.drop);
    }
    return moments;
}

void Renderer::applyPendingFluidInjection() {
    std::string force;
    std::string dye;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        if (!fluidInjectionDirty_) return;
        force = fluidForceSrc_;
        dye = fluidDyeSrc_;
    }
    // Every built scene on the fluid solver, not only the one named "fluid":
    // the fluid styles are profiles over the same engine and the user's
    // injection shaders belong to all of them.
    bool applied = false;
    for (auto& entry : scenes_) {
        if (!entry.second->isFluid()) continue;
        entry.second->setInjectionShaders(force, dye);
        applied = true;
    }
    if (!applied) return;
    {
        // A newer edit may have landed while the scenes were rebuilt; keep it dirty for next frame.
        std::lock_guard<std::mutex> lock(stateLock_);
        if (fluidForceSrc_ == force && fluidDyeSrc_ == dye) fluidInjectionDirty_ = false;
    }
}

// Any thread. Converts the ARGB ints to the RGBA8 bytes GL takes, outside stateLock_, into a new
// retained buffer; the GL upload happens on the GL thread in applyUnderlayUpload(), which shares the
// buffer rather than copying it. blend/amount are only meaningful (and only stored) alongside a
// non-empty pixel buffer; a null/zero-size buffer clears.
void Renderer::setUnderlayRgba(const uint32_t* pixels, int width, int height, int blend, float amount) {
    std::shared_ptr<const std::vector<uint8_t>> rgba;
    if (pixels != nullptr && width > 0 && height > 0) {
        const size_t count = static_cast<size_t>(width) * static_cast<size_t>(height);
        auto bytes = std::make_shared<std::vector<uint8_t>>(count * 4);
        underlay::toRgbaBytes(pixels, count, bytes->data());
        rgba = std::move(bytes);
    }
    shareUnderlay(std::move(rgba), width, height, blend, amount);
}

void Renderer::shareUnderlay(std::shared_ptr<const std::vector<uint8_t>> rgba, int width, int height, int blend, float amount) {
    std::lock_guard<std::mutex> lock(stateLock_);
    // Traded, so the old buffer goes with `rgba` after the lock: a frame waiting for the lock never waits for megabytes
    // to be freed.
    underlayRgba_.swap(rgba);
    if (!underlayRgba_) {
        underlayWidth_ = 0;
        underlayHeight_ = 0;
    } else {
        underlayWidth_ = width;
        underlayHeight_ = height;
        underlayBlend_ = blend;
        underlayAmount_ = amount;
    }
    underlayDirty_ = true;
}

// Any thread. The layer's blend and amount alone, so a drag of the amount neither converts nor uploads the image
// again. Nothing without an image, whose own call brings its blend and amount.
void Renderer::setUnderlayMix(int blend, float amount) {
    std::lock_guard<std::mutex> lock(stateLock_);
    if (!underlayRgba_) return;
    underlayBlend_ = blend;
    underlayAmount_ = amount;
    underlayMixDirty_ = true;
}

// GL thread, called once per frame from beginFrame(). Shares (not swaps, unlike
// applyPendingFluidInjection: the buffer is retained state that must survive a surface recreation,
// not a one-shot request) the latched bytes out from under stateLock_, then uploads them unlocked, a
// slice a live frame (UnderlayLayer). The buffer is immutable, so sharing it is safe.
void Renderer::applyUnderlayUpload() {
    bool underlayDirty = false;
    bool mixDirty = false;
    std::shared_ptr<const std::vector<uint8_t>> underlayRgba;
    int underlayWidth = 0;
    int underlayHeight = 0;
    int underlayBlend = 0;
    float underlayAmount = 0.0f;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        underlayDirty = underlayDirty_;
        underlayDirty_ = false;
        mixDirty = underlayMixDirty_;
        underlayMixDirty_ = false;
        underlayBlend = underlayBlend_;
        underlayAmount = underlayAmount_;
        if (underlayDirty) {
            underlayRgba = underlayRgba_;
            underlayWidth = underlayWidth_;
            underlayHeight = underlayHeight_;
        }
    }
    if (underlayDirty) {
        if (underlayRgba && underlayWidth > 0 && underlayHeight > 0) {
            compositePass_.setUnderlay(std::move(underlayRgba), underlayWidth, underlayHeight);
        } else {
            compositePass_.clearUnderlay();
        }
    }
    // An export has the picture on its first frame, and so has a new surface: the picture was up before the old one went.
    const bool whole = underlayWhole_ || blockingBuilds_.load(std::memory_order_relaxed);
    underlayWhole_ = false;
    const bool cameUp = compositePass_.stepUnderlay(whole);
    // The blend and amount come with their picture; until then the one on screen keeps its own.
    if (cameUp || mixDirty) compositePass_.setUnderlayMix(underlayBlend, underlayAmount);
    // The params do not carry the background, so a held picture has to be told to draw it, and to go on loading it.
    if (underlayDirty || mixDirty || cameUp || compositePass_.underlayLoading()) redrawFrames_ = std::max(redrawFrames_, 2);
}

void Renderer::setModMatrix(const modmatrix::Document& matrix) {
    std::lock_guard<std::mutex> lock(stateLock_);
    modMatrix_ = matrix;
    modMatrixDirty_ = true;
}

void Renderer::setReactionRoutes(const std::array<ReactRoute, ReactionEngine::kRoutes>& routes) {
    std::lock_guard<std::mutex> lock(stateLock_);
    reactionRoutes_ = routes;
    reactionRoutesDirty_ = true;
}

void Renderer::setSoundGraph(nodes::Setup setup) {
    std::lock_guard<std::mutex> lock(soundLock_);
    soundGraphOn_.store(setup.program != nullptr, std::memory_order_release);
    soundGraphSet_ = std::move(setup);
    soundGraphDirty_ = true;
    askGraphDetail();
}

void Renderer::askGraphDetail() {
    const std::uint32_t needs = soundGraphSet_.program ? soundGraphSet_.program->needs : 0u;
    graphAsking_ = sound::SharedAnalysis::Asking(sharedSound_ ? sharedSound_ : ownSound_, needs);
}

void Renderer::askLinksDetail() {
    linksAsking_ = sound::SharedAnalysis::Asking(sharedSound_ ? sharedSound_ : ownSound_, linksNeed_);
}

bool Renderer::setSoundKnob(std::string_view id, float value) {
    std::lock_guard<std::mutex> lock(soundLock_);
    if (!soundGraphSet_.turn(id, value)) return false;
    soundKnobsDirty_ = true;
    return true;
}

nodes::Setup Renderer::soundGraph() const {
    std::lock_guard<std::mutex> lock(soundLock_);
    return soundGraphSet_;
}

void Renderer::setResponses(const responder::Config& config) {
    std::lock_guard<std::mutex> lock(stateLock_);
    responses_ = config;
    responsesDirty_ = true;
}

void Renderer::previewResponse(const responder::Response& response) {
    std::lock_guard<std::mutex> lock(stateLock_);
    previewRequest_ = response;
    previewDirty_ = true;
}

responder::Status Renderer::responderStatus() const {
    std::lock_guard<std::mutex> lock(responderLock_);
    return responderStatus_;
}

void Renderer::fail(const std::string& message) {
    if (holdingErrors_) {
        heldErrors_.push_back(message);
        return;
    }
    // A broken preset left on screen reports the same message every frame. Only this (GL) thread
    // writes lastError_, so reading it here without the lock races nothing; an unchanged message
    // takes no lock and logs no line.
    if (message == lastError_) return;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        lastError_ = message;
    }
    if (!message.empty()) GEODE_LOGW(kTag, "%s", message.c_str());
}

// Any thread: returns a copy taken under stateLock_ rather than a reference,
// since fail() (GL thread) mutates lastError_ concurrently with callers here.
std::string Renderer::lastError() const {
    std::lock_guard<std::mutex> lock(stateLock_);
    return lastError_;
}

// GL thread, from readyScene (every frame's way to its scenes). The overrides are process-wide
// (viz/glsl/ShaderOverrides, #364): when their generation moves, every resident scene whose override
// changed gets the new source (or "" = its built-in one) and recompiles on its next draw through the
// same path a first build takes, so a compile error still reaches lastError(). One atomic load a
// frame otherwise.
void Renderer::syncShaderOverrides() {
    const uint64_t generation = shader_overrides::generation();
    if (generation == shaderGeneration_) return;
    shaderGeneration_ = generation;
    // An edited source may build where the last one failed.
    prep_.forgive();
    const auto overrides = shader_overrides::snapshot();
    std::vector<std::string> overridden;
    for (const auto& entry : overrides) {
        overridden.push_back(entry.first);
        quarantine_.leave(entry.first);
    }
    prep_.setOverridden(std::move(overridden));
    const std::string stock;
    for (auto& [id, scene] : scenes_) {
        const auto found = overrides.find(id);
        const std::string& want = found == overrides.end() ? stock : found->second;
        std::string& have = appliedShaders_[id];
        if (have == want) continue;
        have = want;
        scene->setFragmentSource(want);
        // The params do not carry the source, so a still picture has to be told to draw it.
        redrawFrames_ = std::max(redrawFrames_, 2);
    }
}

void Renderer::onSurfaceCreated() {
    stillDrawn_ = false;
    profile_ = deviceGl_.profileWithCurrentContext();
    GEODE_LOGI(kTag, "surface created: %s", profile_.summary().c_str());
    openQuarantine();
    // A new surface rebuilds every program and texture on its first frames.
    noteSettling();
    // The shell's label belongs to the old surface's collectors: say the mode again on the new one.
    liquidModeTaken_.store(-1, std::memory_order_relaxed);
    programCache_.prime();
    // The old context's staged programs died with it: drop their ids before releaseScenes clears.
    stager_.onContext(profile_.report.extensions.count("GL_KHR_parallel_shader_compile") > 0);
    // The helper hands programs over as binaries, so it needs a driver and a cache that take them. An export builds inline.
    const bool helped = programCache_.on() && !blockingBuilds_.load(std::memory_order_relaxed) && !offscreen_.load(std::memory_order_relaxed);
    stager_.setHelper(helped ? &compileHelper_ : nullptr);
    aheadSent_.clear();
    aheadCalm_ = 0.0f;
    // Deleted, as the passes' names below are: nothing asked of the old context is answered in this one.
    stagedPrograms_.release();
    stagedPrograms_.onContext(stager_.parallel());
    stagedPrograms_.setStaged(!blockingBuilds_.load(std::memory_order_relaxed));
    prep_.forgive();
    // Every name the old context made is released here, before this context's first glGen* (#374).
    // GL numbers names per context from 1, so an old name deleted after a new object was made can be
    // that new object: the passes' create() used to release first, after the overlays and the trail
    // pass had already made names on the new context, and deleted them. Deleting a name a fresh
    // context never made is a no-op, so releasing first is safe whether or not the context is new.
    releaseScenes();
    // The frame passes (frame::Pass) drop their names before anything below generates new ones.
    trailPass_.release();
    compositePass_.release();
    uiBlurPass_.release();
    liquidPass_.release();
    divePass_.release();
    bloomPass_.release();
    frontPass_.release();
    thingPass_.release();
    fieldPass_.release();
    physicsLayers_.release();
    flyPass_.release();
    overlays_.release();
    paletteLutTex_.reset();
    paletteRampTex_.reset();
    quadVao_.reset();
    touchField_.reset();
    smearTrail_.reset();
    smearLinger_.reset();
    fboA_.release();
    fboB_.release();
    fboL_.release();
    bornFbo_.release();
    liquidWasOn_ = false;
    lastBornSceneId_.clear();
    activeScene_ = nullptr;
    heldScene_ = nullptr;
    heldLayer_ = nullptr;
    outgoingScene_ = nullptr;
    outgoingParams_.reset();
    overlays_.recreate();
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        if (!fluidForceSrc_.empty() || !fluidDyeSrc_.empty()) fluidInjectionDirty_ = true;
        // W00: the compositePass_.release() call above already dropped the underlay
        // GL texture, so re-arm from the retained pixel buffer to reupload it once
        // compositePass_.create() (below) has run on the new context.
        if (underlayRgba_) underlayDirty_ = true;
        underlayWhole_ = true;
    }

    std::string error;
    const auto quadVert = assets_.load("quad_vert.glsl", &error);
    const auto fadeVert = assets_.load("fade_vert.glsl", &error);
    if (!quadVert || !fadeVert) {
        fail(error);
        return;
    }
    quadVert_ = *quadVert;
    if (!trailPass_.create(assets_, &programCache_, *fadeVert, &error)) fail(error);
    if (!compositePass_.create(*fadeVert, &error)) fail(error);
    compositePass_.onContext(stager_.parallel());
    // The passes below draw nothing until their program is there, so a live surface only asks for them here and
    // the frames after compile them (stagedPrograms_); an export has them before its first frame.
    // The glass sheet's blur is an extra: without it the sheet shows the visual unblurred through its tint.
    if (!uiBlurPass_.create(assets_, stagedPrograms_, *fadeVert, &error)) GEODE_LOGW(kTag, "ui blur off: %s", error.c_str());
    // Liquid mode: half float where this GPU renders it, so a deep pour-back does not band.
    if (!liquidPass_.create(assets_, stagedPrograms_, *fadeVert, fluid::probeFormats().ok, &error,
                            [this](const std::string& reason) { fail(reason); })) {
        fail(error);
    }
    // Endless zoom is an extra: without its pass the picture shows undived.
    if (!divePass_.create(assets_, stagedPrograms_, *fadeVert, &error)) GEODE_LOGW(kTag, "endless zoom off: %s", error.c_str());
    if (!bloomPass_.create(assets_, stagedPrograms_, *fadeVert, &error)) GEODE_LOGW(kTag, "glow blur off: %s", error.c_str());
    // Fronts are an extra: without the pass the picture shows without them.
    if (!frontPass_.create(assets_, stagedPrograms_, *fadeVert, &error)) GEODE_LOGW(kTag, "fronts off: %s", error.c_str());
    if (!thingPass_.create(assets_, stagedPrograms_, *fadeVert, &error)) GEODE_LOGW(kTag, "things off: %s", error.c_str());
    if (!fieldPass_.create(assets_, stagedPrograms_, *fadeVert, &error)) GEODE_LOGW(kTag, "fields off: %s", error.c_str());

    // The cyclic palette LUT: five 256-entry RGB rows.
    const auto palette = assets_.readAsset("shaders/cyclic_palettes.bin");
    if (palette && palette->size() >= static_cast<size_t>(kPaletteSize * kPaletteRows * 3)) {
        paletteLutTex_.reset(gl_gen::texture());
        glBindTexture(GL_TEXTURE_2D, paletteLutTex_.get());
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_REPEAT);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGB8, kPaletteSize, kPaletteRows, 0, GL_RGB, GL_UNSIGNED_BYTE, palette->data());
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    }

    quadVao_.reset(gl_gen::vertexArray());
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
    lastTimeS_ = -1.0;
    sceneClock_.reset();
    resolver_.reset();
    ratePhases_.reset();
    drift_.reset();
    camera_.reset();
}

void Renderer::surfaceChanged(int width, int height) {
    // A new window starts with no picture on it: the next frame is drawn.
    stillDrawn_ = false;
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
    glViewport(0, 0, width_, height_);
    resizeTargets();
    // The targets were rebuilt: the next frame steps by 0, not by that.
    restartClock();
}

void Renderer::setUserQuality(float marchScale, bool postFx) {
    // std::clamp passes NaN through; a corrupt pref means full quality instead.
    const auto unit = [](float v) { return std::isfinite(v) ? std::clamp(v, 0.25f, 1.0f) : 1.0f; };
    marchScale_.store(unit(marchScale), std::memory_order_relaxed);
    userPostFx_.store(postFx, std::memory_order_relaxed);
}

void Renderer::setUiBlurRegion(const UiBlurRegion& region) {
    // A non-finite value from the shell turns the blur off rather than reaching a scissor.
    const auto unit = [](float v) { return std::isfinite(v) ? std::clamp(v, 0.0f, 1.0f) : 0.0f; };
    UiBlurRegion r;
    r.left = unit(region.left);
    r.top = unit(region.top);
    r.right = unit(region.right);
    r.bottom = unit(region.bottom);
    // Any non-finite edge means the rect is unknown: switch the blur off rather than clamp an edge to 0 or 1.
    const bool edgesFinite = std::isfinite(region.left) && std::isfinite(region.top) && std::isfinite(region.right) &&
        std::isfinite(region.bottom);
    r.strength = edgesFinite ? unit(region.strength) : 0.0f;
    r.cornerPx = std::isfinite(region.cornerPx) ? std::max(region.cornerPx, 0.0f) : 0.0f;
    std::lock_guard<std::mutex> lock(stateLock_);
    uiBlurRegion_ = r;
    uiBlurOn_.store(r.active(), std::memory_order_relaxed);
}

void Renderer::resizeTargets() {
    // The scene targets are the surface's pixels, one to one. Settings › Performance's render resolution
    // is the surface's size: the shell sizes the window buffer and the display's scaler fills the screen,
    // so the composite, the UI blur and the final pass shade the same pixels the scene does.
    // A new window of the size the scenes already have (a resume) leaves them as they are: a resize
    // restarts a simulation. A lost context released every scene, and each is sized as it is built.
    const bool sameSize = sizeStamp_ != 0 && width_ == renderWidth_ && height_ == renderHeight_;
    renderWidth_ = width_;
    renderHeight_ = height_;
    // Spares over the budget go before anything is resized (#378). Then only the scenes drawn this frame
    // are resized; a spare is resized when readyScene hands it out again, so a size change costs one
    // resize per scene shown, not one per scene ever built.
    trimScenes({});
    if (!sameSize) {
        ++sizeStamp_;
        for (auto& entry : scenes_) {
            Scene* s = entry.second.get();
            if (s != activeScene_ && s != outgoingScene_ && s != layerScene_) continue;
            s->resize(renderWidth_, renderHeight_);
            residency_.markSized(entry.first, sizeStamp_);
        }
    }
    overlays_.resize(renderWidth_, renderHeight_);
    fboA_.ensure(renderWidth_, renderHeight_);
    if (outgoingScene_) fboB_.ensure(renderWidth_, renderHeight_);
}

bool Renderer::setScene(const std::string& sceneId) {
    // A look saved on a retired style draws the style that replaced it.
    const std::string& id = catalogue::resolveId(sceneId);
    if (!registry_.knows(id)) return false;
    std::lock_guard<std::mutex> lock(stateLock_);
    requestedSceneId_ = id;
    waitingParams_.arrived(id, requestedParams_);
    sceneSpin_.store(SceneRegistry::spinRate(id), std::memory_order_relaxed);
    return true;
}

void Renderer::setStyleSchedule(std::vector<StyleCue> cues, std::vector<std::string> beatCutIds, int everyBeats,
                                const std::vector<std::string>& lockedIds) {
    StyleSchedule schedule;
    schedule.set(std::move(cues), std::move(beatCutIds), everyBeats, lockedIds);
    std::lock_guard<std::mutex> lock(stateLock_);
    styleScheduleRequest_ = std::move(schedule);
}

void Renderer::applyStyleSchedule(float dt) {
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        if (styleScheduleRequest_) {
            styleSchedule_ = std::move(*styleScheduleRequest_);
            styleScheduleRequest_.reset();
        }
    }
    if (styleSchedule_.empty()) return;
    // The picture's clock, not render time: a silent stretch holds the schedule as it holds the picture,
    // and the beats the tracker keeps ticking through it are not the song's (no sound, no movement).
    const StyleCue* cue = styleSchedule_.advance(dt, musicRate_, soundFrame_.beatCount);
    if (!cue) return;
    std::string requestedScene;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        requestedScene = requestedSceneId_;
    }
    // The segment's first look is already requested (prepare()); asking again would only reload it.
    const std::string& cueScene = catalogue::resolveId(cue->sceneId);
    if (cueScene != requestedScene) {
        setScene(cueScene);
        if (scheduledSceneHook_) scheduledSceneHook_(cueScene);
    }
}

void Renderer::warmTransition(const std::string& id) { compositePass_.warmTransition(id); }

void Renderer::cut() {
    activeScene_ = nullptr;
    heldScene_ = nullptr;
    heldLayer_ = nullptr;
    outgoingScene_ = nullptr;
    outgoingParams_.reset();
    layerScene_ = nullptr;
}

void Renderer::dropScene(const std::string& id) {
    for (auto it = scenes_.begin(); it != scenes_.end(); ++it) {
        if (it->first != id) continue;
        Scene* s = it->second.get();
        if (s == activeScene_ || s == outgoingScene_ || s == layerScene_) return;
        s->close();
        scenes_.erase(it);
        residency_.remove(id);
        appliedShaders_.erase(id);
        return;
    }
}

void Renderer::admitScene(const std::string& id, const Scene& scene) {
    residency_.insert(id, SceneResidency::heavy(scene.isFluid()), sizeStamp_);
    trimScenes(id);
}

void Renderer::trimScenes(const std::string& keepId, TrimShed shed) {
    std::string requestedId;
    std::string layerId;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        requestedId = requestedSceneId_;
        layerId = layerSceneId_;
    }
    const auto pinned = [&](const std::string& id) {
        if (id == keepId || id == requestedId || id == layerId || id == bornSceneId_ || id == dropWarm_.id()) return true;
        const Scene* s = builtScene(id);
        return s != nullptr && (s == activeScene_ || s == outgoingScene_ || s == layerScene_);
    };
    if (shed.passTargets) {
        // The passes' own targets are the larger share of what a hidden app holds (the liquid's two
        // sides and their display alone are five screens of pixels). Each is built again by the frame that needs it.
        liquidPass_.releaseTargets();
        divePass_.releaseTarget();
        bloomPass_.releaseTargets();
        frontPass_.releaseTarget();
        thingPass_.releaseTarget();
        fieldPass_.releaseTarget();
        trailPass_.releaseTargets();
        uiBlurPass_.releaseTargets();
        physicsLayers_.releaseTargets();
        flyPass_.releaseTargets();
        bornFbo_.release();
    }
    if (shed.sceneTargets) {
        // ensureTargets builds them again on the next frame; a held scene or layer draws afresh into them.
        fboA_.release();
        fboB_.release();
        fboL_.release();
        heldScene_ = nullptr;
        heldLayer_ = nullptr;
    }
    const int budget = shed.spares ? 0 : SceneResidency::kSpareBudget;
    for (const std::string& victim : residency_.evict(pinned, budget)) {
        for (auto it = scenes_.begin(); it != scenes_.end(); ++it) {
            if (it->first != victim) continue;
            it->second->close();
            scenes_.erase(it);
            break;
        }
        appliedShaders_.erase(victim);
    }
    if (shed.sceneScratch) {
        for (auto& entry : scenes_) entry.second->rest();
    }
}

void Renderer::restSpares(float wallDt) {
    const auto drawn = [&](const std::string& id) {
        // The style warmed for a drop keeps what its first frame needs, however long the build before it. One that was
        // already at rest when it was foreseen makes its scratch again on that frame, as any returning spare does.
        // Liquid mode's next style is drawn every frame too.
        if (id == dropWarm_.id() || id == bornSceneId_) return true;
        const Scene* s = builtScene(id);
        return s != nullptr && (s == activeScene_ || s == outgoingScene_ || s == layerScene_);
    };
    for (const std::string& id : residency_.rested(drawn, wallDt)) {
        if (Scene* s = builtScene(id)) s->rest();
    }
}

void Renderer::logResidency(float wallDt) {
    if (scenes_.size() == loggedResident_) return;
    loggedResident_ = scenes_.size();
    int weight = 0;
    for (const auto& entry : residency_.entries()) weight += entry.weight;
    GEODE_LOGI(kTag, "residency: scenes=%zu weight=%d spareBudget=%d stagerIdle=%d settling=%d target=%dx%d frameMs=%.1f",
               scenes_.size(), weight, SceneResidency::kSpareBudget, stager_.idle() ? 1 : 0,
               settling() ? 1 : 0, renderWidth_, renderHeight_, wallDt * 1000.0f);
}

Scene* Renderer::builtScene(const std::string& id) {
    for (auto& entry : scenes_) {
        if (entry.first == id) return entry.second.get();
    }
    return nullptr;
}

// Once per renderer, on its first context (the driver's name needs one). The first renderer in the process
// sets aside what a dead process left; every renderer then keeps the quarantined styles off for good.
void Renderer::openQuarantine() {
    if (quarantine_.isOpen() || cacheDir_.empty()) return;
    const GlIdentity identity = prober::identity();
    quarantine_.open(StyleQuarantine::dirFor(cacheDir_, identity, GEODE_APP_BUILD), identity.renderer,
                     static_cast<long long>(std::time(nullptr)));
    applyQuarantine();
}

bool Renderer::applyQuarantine() {
    bool added = false;
    for (const std::string& id : quarantine_.quarantined()) {
        // Auto never draws it, on any renderer of the process.
        auto_plan::markOff(id);
        if (prep_.quarantined(id)) continue;
        GEODE_LOGW(kTag, "%s is off: it crashed this graphics driver twice", id.c_str());
        prep_.fail(id, build_report::text(id, build_report::Stage::Crash, ""), ScenePrep::Lasting::Yes);
        added = true;
    }
    return added;
}

// A live frame's way to the scene it wants: the built scene, or null while it is still being
// staged (the caller keeps drawing what it drew). Each call does a bounded slice of work: one
// attempt (setup plus the programs already compiled) or one budgeted ProgramStager step. Exports
// (blockingBuilds_) and scenes that keep deferring (ScenePrep::kMaxAttempts) build inline.
Scene* Renderer::readyScene(const std::string& id) {
    syncShaderOverrides();
    if (Scene* scene = builtScene(id)) {
        residency_.touch(id);
        // Skipped by a scale change while it was not drawn: sized now, as it comes back.
        if (residency_.needsResize(id, sizeStamp_)) {
            scene->resize(renderWidth_, renderHeight_);
            residency_.markSized(id, sizeStamp_);
        }
        return scene;
    }
    // A style that did not build is not built again every frame: the caller keeps what it drew.
    if (prep_.failed(id)) return nullptr;
    // A secondary target after the transitions compiled this frame: staged next frame.
    if (!frameBuilds_.sceneMayStage()) return nullptr;
    frameBuilds_.sceneWorked();
    // Until its first frames are drawn, a death in the driver is blamed on this style; a user's shader is not.
    if (!prep_.overridden(id)) quarantine_.arm(id);
    Scene* scene = nullptr;
    if (blockingBuilds_.load(std::memory_order_relaxed)) {
        scene = sceneFor(id);
    } else {
        if (prep_.retarget(id)) stager_.clear();
        stager_.setStyle(id);
        const double now = monotonicSeconds();
        switch (prep_.next(stager_.idle(), now, stager_.progress())) {
            case ScenePrep::Step::Wait: {
                const util::TraceSection section("geode.stagerStep");
                stager_.step(now, buildClock_.slice(budgetFps()));
                buildClock_.built(monotonicSeconds() - now);
                return nullptr;
            }
            case ScenePrep::Step::GiveUp:
                // A drop's warm gives up quietly: no report, and the style is not marked failed for the user's pick.
                if (quietBuild_) {
                    quietGaveUp_ = true;
                    break;
                }
                failBuild(id, build_report::text(id, build_report::Stage::Stall, ""));
                break;
            case ScenePrep::Step::Attempt:
                scene = attemptScene(id);
                break;
            case ScenePrep::Step::Block:
                // A drop's warm never builds inline: the hitch would land in the build, before any drop.
                if (quietBuild_) {
                    quietGaveUp_ = true;
                    break;
                }
                GEODE_LOGW(kTag, "%s kept deferring its programs; building it inline", id.c_str());
                scene = sceneFor(id);
                break;
        }
        buildClock_.built(monotonicSeconds() - now);
    }
    if (scene || prep_.failed(id) || quietGaveUp_) {
        prep_.done();
        stager_.clear();
    }
    return scene;
}

// A secondary target's way in (the layer, Liquid's next style): waits while the stager works for the
// other secondary target, so the two take turns instead of clearing each other's staging (#369).
Scene* Renderer::readySecondary(const std::string& id, const std::string& other) {
    if (!builtScene(id) && prep_.yieldsTo(id, other)) return nullptr;
    return readyScene(id);
}

// One staged build of `id`: the whole setup buildScene does, with every program build answered
// by the stager. Deferred (a program still compiling) drops the scene and its placeholders.
Scene* Renderer::attemptScene(const std::string& id) {
    const util::TraceSection section("geode.sceneAttempt");
    std::unique_ptr<Scene> scene;
    bool deferred = false;
    holdingErrors_ = true;
    heldErrors_.clear();
    {
        ProgramStager::Attempt attempt(stager_);
        scene = buildScene(id);
        if (scene) scene->build();
        deferred = attempt.deferred();
    }
    holdingErrors_ = false;
    std::vector<std::string> errors;
    errors.swap(heldErrors_);
    if (deferred) {
        if (scene) scene->close();
        appliedShaders_.erase(id);
        // Placeholders are unlinked programs; whatever the setup asked of them raised GL errors.
        prober::drainErrors();
        return nullptr;
    }
    return admitReported(id, std::move(scene), errors);
}

Scene* Renderer::sceneFor(const std::string& id) {
    if (Scene* scene = builtScene(id)) return scene;
    const util::TraceSection section("geode.sceneBuild");
    holdingErrors_ = true;
    heldErrors_.clear();
    auto built = buildScene(id);
    if (built) built->build();
    holdingErrors_ = false;
    std::vector<std::string> errors;
    errors.swap(heldErrors_);
    return admitReported(id, std::move(built), errors);
}

// A build's held errors: a scene that built says them as they came, one that did not gets one
// report naming the style and the stage (viz/gl/BuildReport), which the stage shows.
Scene* Renderer::admitReported(const std::string& id, std::unique_ptr<Scene> scene, const std::vector<std::string>& errors) {
    if (!scene || scene->buildFailed()) {
        failBuild(id, build_report::of(id, errors));
    } else {
        // A drop's warm (quietBuild_) reports nothing: the user never asked for it.
        if (!quietBuild_) {
            for (const auto& message : errors) fail(message);
        }
    }
    return admitBuilt(id, std::move(scene));
}

void Renderer::failBuild(const std::string& id, const std::string& report) {
    prep_.fail(id, report);
    if (!quietBuild_) fail(report);
}

// A scene that did not build (no scene, or its program failed: the error is already reported) is
// released and remembered as failed, so the frame keeps the scene it had instead of drawing nothing.
Scene* Renderer::admitBuilt(const std::string& id, std::unique_ptr<Scene> scene) {
    if (!scene || scene->buildFailed()) {
        if (scene) scene->close();
        prep_.fail(id);
        appliedShaders_.erase(id);
        return nullptr;
    }
    Scene* raw = scene.get();
    scenes_.emplace_back(id, std::move(scene));
    admitScene(id, *raw);
    return raw;
}

std::unique_ptr<Scene> Renderer::buildScene(const std::string& id) {
    auto scene = registry_.create(id, quadVert_, links_.of(id));
    if (!scene) return nullptr;
    // Snapshot every cross-thread field this function needs in one lock, then
    // do all the (non-locked) scene setup below so no scene call happens
    // while stateLock_ is held.
    SceneParams initialParams;
    std::string force;
    std::string dye;
    {
        std::lock_guard<std::mutex> lock(stateLock_);
        initialParams = requestedParams_;
        force = fluidForceSrc_;
        dye = fluidDyeSrc_;
    }
    if (paletteLutTex_) scene->setPaletteLut(paletteLutTex_.get());
    scene->setTouchField(&touchField_);
    scene->setCamera(&camera_.pose());
    // Before init, so it builds at the settings the first frame draws with (a fluid's quality tier) and that frame has
    // nothing left to build again (Scene::prepare); after it, for the scenes it makes inside (FieldPresent).
    scene->setParams(initialParams);
    scene->start();
    scene->setParams(initialParams);
    // A staged attempt that already holds a placeholder is dropped whole: its buffers are not sized for nothing.
    const ProgramStager* const staging = ProgramStager::current();
    if (staging == nullptr || !staging->deferred()) scene->resize(renderWidth_, renderHeight_);
    // The user's edited source for this style, whichever renderer this is (live or export): one process-wide table (viz/glsl/ShaderOverrides, #364). Recorded so syncShaderOverrides
    // only re-applies what changed after this build.
    const std::string custom = shader_overrides::get(id);
    appliedShaders_[id] = custom;
    if (!custom.empty()) scene->setFragmentSource(custom);
    if (!force.empty() || !dye.empty()) scene->setInjectionShaders(force, dye);
    return scene;
}

void Renderer::releaseScenes() {
    // Builds dropped with their scenes (a lost context, a closed view) ended without a crash.
    quarantine_.release();
    stager_.clear();
    prep_.done();
    for (auto& entry : scenes_) entry.second->close();
    scenes_.clear();
    appliedShaders_.clear();
    residency_.clear();
    activeScene_ = nullptr;
    heldScene_ = nullptr;
    heldLayer_ = nullptr;
    outgoingScene_ = nullptr;
    layerScene_ = nullptr;
}

}  // namespace geode::viz
