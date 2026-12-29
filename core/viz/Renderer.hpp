#pragma once
#include <GLES3/gl3.h>
#include <android/asset_manager.h>

#include <array>
#include <type_traits>
#include <utility>
#include <atomic>
#include <cstdint>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <set>
#include <string>
#include <string_view>
#include <vector>

#include "api/geode_api.h"
#include "viz/modulation/ModMatrix.hpp"
#include "viz/resolver/Resolver.hpp"
#include "sound/PlayerSignals.hpp"
#include "sound/SoundEngine.hpp"
#include "sound/hop/SharedAnalysis.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "sound/interp/Hits.hpp"
#include "sound/interp/Waveform.hpp"
#include "viz/modulation/Adsr.hpp"
#include "viz/CameraRig.hpp"
#include "viz/clock/ClockResponse.hpp"
#include "viz/passes/CompositePass.hpp"
#include "viz/passes/CompositeTerms.hpp"
#include "viz/director/AutoSwitch.hpp"
#include "viz/director/DropWarm.hpp"
#include "viz/director/Director.hpp"
#include "viz/passes/BloomPass.hpp"
#include "viz/passes/DivePass.hpp"
#include "viz/passes/FrontPass.hpp"
#include "viz/fronts/FrontField.hpp"
#include "viz/fronts/FrontResponse.hpp"
#include "viz/passes/ThingPass.hpp"
#include "viz/passes/FieldPass.hpp"
#include "viz/fields/FieldResponse.hpp"
#include "viz/fields/FieldSet.hpp"
#include "viz/things/ThingPool.hpp"
#include "viz/things/ThingResponse.hpp"
#include "viz/passes/EndlessZoom.hpp"
#include "viz/gl/CompileHelper.hpp"
#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/GlHandle.hpp"
#include "viz/gl/GlProfile.hpp"
#include "viz/LayerPick.hpp"
#include "viz/LayerState.hpp"
#include "viz/looks/LookSnapshot.hpp"
#include "viz/modulation/Lfo.hpp"
#include "viz/passes/Overlays.hpp"
#include "viz/params/Params.hpp"
#include "viz/params/RatePhases.hpp"
#include "viz/PcmHandoff.hpp"
#include "viz/gl/ProgramBinaryCache.hpp"
#include "viz/gl/ProgramStager.hpp"
#include "viz/modulation/Reactions.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/gl/ScenePrep.hpp"
#include "viz/gl/StagedPrograms.hpp"
#include "viz/gl/StyleQuarantine.hpp"
#include "viz/nodes/LinkedStyles.hpp"
#include "viz/styles/catalogue/SceneRegistry.hpp"
#include "viz/SceneResidency.hpp"
#include "viz/styles/catalogue/StyleSchedule.hpp"
#include "viz/glsl/ShaderSource.hpp"
#include "viz/styles/shared/ShapeGraph.hpp"
#include "viz/input/TouchField.hpp"
#include "viz/input/TouchSmear.hpp"
#include "viz/passes/TrailPass.hpp"
#include "viz/frame/LiveFps.hpp"
#include "viz/frame/PresentTime.hpp"
#include "viz/frame/Quality.hpp"
#include "viz/frame/LiveFps.hpp"
#include "viz/passes/UiBlurPass.hpp"
#include "viz/modulation/SpeedClock.hpp"
#include "viz/modulation/VisualSafety.hpp"
#include "viz/liquid/LiquidMath.hpp"
#include "viz/liquid/LiquidPass.hpp"
#include "viz/liquid/WorldEcho.hpp"
#include "viz/physics/PhysicsLayers.hpp"
#include "viz/flying/FlyPass.hpp"
#include "viz/gl/ProgramLoader.hpp"

namespace geode::viz {

// The frame graph: scene pass -> trail -> liquid -> dive -> physics layers -> composite -> target.
class Renderer {
public:
    // The scene clocks accumulate in double and wrap here, about every two hours. The wrap stays: what reaches
    // the GPU is a highp float, whose step at 7100 s is already 0.0005 s, so a longer period would only coarsen
    // uTime; a sin(uTime * k) jumps at the wrap unless k * 7100 is a whole number of turns (Births is
    // built to land on one). Moving the wrap needs a two-float uTime in the shaders, which changes them.
    static constexpr float kTimeWrapSeconds = 7100.0f;

    Renderer(AAssetManager* assets, std::string cacheDir);
    ~Renderer();

    // Any thread.
    void setParams(const SceneParams& params);
    // The params of a look on `sceneId`, a style asked for but not set yet: live, they are drawn from the frame that
    // sets it (WaitingParams). An export sets its scene itself, so there they count at once.
    void setParams(const SceneParams& params, const std::string& sceneId);
    void setReducedMotion(bool on) { reducedMotion_.store(on, std::memory_order_relaxed); }
    // Settings › Performance, live surfaces only: an offscreen (export) renderer never calls this,
    // so it keeps full quality. marchScale is a 0..1 multiplier; postFx = false drops the optional passes
    // and fluid bloom. The render resolution is the surface's own size: the shell sizes the window buffer
    // (SurfaceHolder.setFixedSize, viz/frame/Quality bufferSize) and the display scales it up.
    void setUserQuality(float marchScale, bool postFx);
    // The rate the display last presented at and the surface's own cap (Settings › Performance,
    // Cast's fixed rate), 0 when free-running. Any thread.
    void setPacedFps(float pacedFps, float ownCapFps) {
        pacedFps_.store(pacedFps, std::memory_order_relaxed);
        ownCapFps_.store(ownCapFps, std::memory_order_relaxed);
    }
    // The rate this surface really draws at: its paced rate under its own cap. A stage with no cap of its
    // own runs at its paced rate, free-running until a vsync says one. The fluid scenes read it.
    float pacedFps() const {
        const float paced = pacedFps_.load(std::memory_order_relaxed);
        const float own = ownCapFps_.load(std::memory_order_relaxed);
        return frame::effectiveCapFps(paced, own);
    }
    // Export (geode_viz_set_offscreen): every scene is built whole on the frame that first asks for
    // it, so no exported frame ever shows the previous scene or a clear in its place. A live renderer
    // (the default) builds a new scene across frames instead; see ScenePrep.hpp.
    void setBlockingBuilds(bool on) { blockingBuilds_.store(on, std::memory_order_relaxed); }
    // Export (geode_viz_set_offscreen): never draws the UI blur, whatever region it was given.
    void setOffscreen(bool on) { offscreen_.store(on, std::memory_order_relaxed); }
    // Export: step every frame by exactly 1/fps (viz/FrameStep); 0 measures the frame time, as live does.
    void setFixedFrameRate(int fps) { fixedFps_.store(fps > 0 ? fps : 0, std::memory_order_relaxed); }
    // The app's glass sheet over the live visual (UiBlurPass): latched for the next frame. Any thread.
    void setUiBlurRegion(const UiBlurRegion& region);
    // What Liquid mode ran last frame (liquid::Mode), or -1 when it has not changed since the last take.
    // Taken every live frame by geode_viz_frame (frame::LiveFrame), so the shell wakes its collectors only on
    // a change. A new surface reports again (onSurfaceCreated). One taker: the live shell's GL thread.
    int takeLiquidMode() {
        const int mode = liquidMode_.load(std::memory_order_relaxed);
        return liquidModeTaken_.exchange(mode, std::memory_order_relaxed) == mode ? -1 : mode;
    }
    // An export's engine settings (signal::SettingsLatch, #350): pinned once at prepare, after which this
    // renderer never reads the process-wide macro bank, hand mask or director again, so live
    // edits and the player moving on never reach a render in progress. The director comes from the user's
    // switch, `entitled` and `durationMs` (director::forExport). Any thread.
    // Returns the pinned hand mask.
    uint32_t pinEngineSettings(bool entitled, long long durationMs) { return settingsLatch_.pinForExport(entitled, durationMs); }
    // The rest of an export's pinned play, after pinEngineSettings and before the first frame: whether its director is
    // on, the analysed song that plans from, and another play's seed.
    bool pinnedDirector() const { return settingsLatch_.pinnedDirector(); }
    void pinSong(songmap::MapPtr map, long long startMs) { settingsLatch_.pinSong(std::move(map), startMs); }
    void pinSeed(uint64_t seed) { settingsLatch_.pinSeed(seed); }
    void editPin(const std::function<void(signal::EngineSettings&)>& edit) { settingsLatch_.editPin(edit); }
    void pinLayer(const layer_state::Layer& layer);
    // The frame just drawn: the style on screen ("" before the first) and the settings it was latched with. Render thread.
    std::string drawnSceneId() const { return activeScene_ ? activeScene_->id() : std::string(); }
    const signal::EngineSettings& drawnSettings() const { return frameSettings_; }
    // How the last change of style was made, as played rather than as asked: "random" drawn, Auto's own length. "" before
    // the first. Render thread.
    const std::string& playedTransitionId() const { return playedTransitionId_; }
    int64_t playedTransitionMs() const { return playedTransitionMs_; }
    // Customize › Layers is process-wide (viz/LayerState, geode_layer_set): every renderer follows it.
    // An export pins the layer it started with (geode_viz_set_offscreen), so a live edit during a
    // background render never reaches the video; off follows the store again. Any thread.
    void pinLayer(bool on);
    void setTransition(const std::string& id, int64_t durationMs);
    void beginParamMorph(float seconds);
    void submitTouchPoints(const float* xy, int n) { touchField_.submit(xy, n); }
    // Settings › Gestures & controls › Touch › Smear (viz/input/TouchSmear): any thread; the GL thread reads it per frame.
    void setTouchSmear(bool on, float strength) {
        smearOn_.store(on, std::memory_order_relaxed);
        smearStrength_.store(touch::smearStrength(strength), std::memory_order_relaxed);
    }
    // What this renderer hears: interleaved PCM in play order, every sample once, up to the sample it draws. Call
    // from the render thread before render(), live and in export alike. The samples are this frame's raw PCM for
    // the PCM scenes (PcmHandoff) and its waveform (sound/interp/Waveform). The analysis reads them
    // from the ring itself (hearAnalysis); without one they go to this renderer's own analysis: an export's,
    // inline (AnalysisThread::pump), or a live feed's with the mic layered in, on its own thread.
    void writeAudio(const float* interleaved, int frames, int channels, int sampleRateHz);
    // A seek, track change or source switch: drop what was heard. `from`: the ring sample the new stream is heard from.
    void resetAudio(int64_t from);
    // Export: the pre-roll the shell wrote before frame 0 is heard (output/PreRoll): its triggers dropped,
    // its raw PCM not frame 0's, the song started over where the plan says. False when nothing was heard.
    bool endPreRoll(int64_t rangeStartMs);
    // Live, render thread: the ring's shared analysis this renderer reads (sound/hop/SharedAnalysis), null to
    // analyse what writeAudio hears instead; and each frame, before render(), the ring position it draws (the
    // speaker's sample), below 0 to read nothing yet.
    void hearAnalysis(std::shared_ptr<sound::SharedAnalysis> analysis);
    void setListenPosition(int64_t position) { listenPosition_ = position; }
    // Where the last frame's triggers fired (sound/interp/Hits). Render thread only.
    // The live feed hears only its layered source (the mic, the player stopped): the engine then treats
    // the source as not the player's, so its silence rule and fadeGain are the mic's (PlayerSignals).
    void setLayerAlone(bool on) { layerAlone_.store(on, std::memory_order_relaxed); }
    // The live feed is the player's ring (one a sink plays). Off for another ring (the output
    // mix): the player's source, fade and boundaries are not this engine's (PlayerSignals::heardAsPlayer).
    void setFedPlayersRing(bool on) { fedPlayersRing_.store(on, std::memory_order_relaxed); }
    // The live feed is the output mix's ring (a Visualizer's 8-bit snapshots, after the volume): never heard through
    // the automatic input gain (PlayerSignals::autoGainSource).
    void setFedOutputMix(bool on) { fedOutputMix_.store(on, std::memory_order_relaxed); }
    // Settings › Audio: kept across engine rebuilds (a new sample rate builds a new engine).
    void setSoundTuning(const GeodeSoundTuning& tuning);
    void setFluidInjectionShaders(const std::string& forceSrc, const std::string& dyeSrc);
    // How many times the director committed a look at a new section or a drop since the last take.
    // The shell's Auto changes style on each (one Auto mode: the director picks the moments). Taking them
    // publishes the director's style intent for Auto's pick (viz/director/DirectorStyle), so the renderer whose
    // moments the shell takes is the one whose director names the next style. Any thread.
    int takeDirectorStyleMoments();
    // Whether a take would find any, without taking: the live frame's event (geode_viz_frame).
    bool directorStyleMomentsPending() const { return directorStyleMoments_.load(std::memory_order_acquire) > 0; }
    // The hand mask the reaction matrix merges under: an export's pinned one, else the process's (hand::global).
    uint32_t handMask() const { return settingsLatch_.handMask(); }
    void setModMatrix(const modmatrix::Document& matrix);
    // Where in the song an offscreen render's time 0 is, in seconds. Live renderers hear it from the player.
    void setSongOrigin(double seconds) { songOrigin_.store(seconds, std::memory_order_relaxed); }
    void setReactionRoutes(const std::array<ReactRoute, ReactionEngine::kRoutes>& routes);
    // The sound graph (viz/nodes/ParamTargets, loadForParams), from the next frame's sound on; null takes it away. Any thread.
    // Its knobs start at their defaults, or where the setup has them: an export is handed the screen's soundGraph().
    void setSoundGraph(std::shared_ptr<const nodes::Program> graph) { setSoundGraph(nodes::Setup(std::move(graph))); }
    void setSoundGraph(nodes::Setup setup);
    // Turns one of its knobs, by its node's id, from the next frame's sound on, eased. False when the graph set last has
    // no such knob or the value is not a number. Any thread.
    bool setSoundKnob(std::string_view id, float value);
    // The graph set last and where its knobs were turned to. Any thread.
    nodes::Setup soundGraph() const;
    // The Event Responder's rows and responses (viz/modulation/Responder), latched for the next frame like the routes.
    void setResponses(const responder::Config& config);
    // Plays one response once on the next frame, as its event would (the picker's preview). Any thread.
    void previewResponse(const responder::Response& response);
    // The responder's lights and cost budget as the last frame left them, for the Customize page. Any thread.
    responder::Status responderStatus() const;
    // Gyro look, -1..1 per axis; read by the camera only while camGyro is on.
    void setLook(float yaw, float pitch) {
        lookYaw_.store(yaw, std::memory_order_relaxed);
        lookPitch_.store(pitch, std::memory_order_relaxed);
    }
    // W00: the full-frame underlay layer, latched here and uploaded to a GL texture at the
    // start of the next frame; see CompositePass.hpp for the pass itself. `pixels` is Android's
    // Bitmap.getPixels ARGB layout; null (or a non-positive size) clears the layer.
    void setUnderlayRgba(const uint32_t* pixels, int width, int height, int blend, float amount);
    // The same from RGBA8 bytes the caller already holds (width * height * 4), shared and never copied: an export's
    // setup and its renderer hold one 4K picture, not two. Null clears.
    void shareUnderlay(std::shared_ptr<const std::vector<uint8_t>> rgba, int width, int height, int blend, float amount);
    // Any thread: the held image's blend and amount alone, with no conversion and no upload; nothing without an image.
    void setUnderlayMix(int blend, float amount);
    // Any thread: returns a copy (see Renderer.cpp) since fail() mutates lastError_ concurrently.
    std::string lastError() const;
    bool knows(const std::string& sceneId) const { return registry_.knows(sceneId); }
    std::vector<std::string> availableSceneIds() const { return registry_.availableIds(); }

    // GL thread.
    void onSurfaceCreated();
    void surfaceChanged(int width, int height);
    bool setScene(const std::string& sceneId);
    // Export (Studio 2D): the styles this segment switches to, by render time and by beat
    // (StyleSchedule.hpp). Latched; the next frame starts it from its beginning. Empty clears it.
    // Styles in `lockedIds` (the entitlement) are dropped from it.
    void setStyleSchedule(std::vector<StyleCue> cues, std::vector<std::string> beatCutIds, int everyBeats,
                          const std::vector<std::string>& lockedIds);
    // Told, on the GL thread inside beginFrame, each scene the style schedule switches to, before this frame's
    // params resolve. geode_viz uses it to re-deal the reaction DNA to the style now playing (#352).
    void setScheduledSceneHook(std::function<void(const std::string&)> hook) { scheduledSceneHook_ = std::move(hook); }
    // Told, on the GL thread inside render, that targetFbo now holds the finished visual (composite and edge
    // glow) at width x height, before the UI blur frosts part of it. Record copies the frame from here.
    void setCompositeHook(std::function<void(GLuint, int, int)> hook) { compositeHook_ = std::move(hook); }
    // A stage that can leave the last presented buffer on screen (the live stage, drawing to the window) says so
    // before each render; every other caller (an export, the legacy shell, a recording, the cast tee, a still)
    // leaves it false and every render draws. Render thread only.
    void setRepeatAllowed(bool allowed) { repeatAllowed_ = allowed; }
    // The last render drew nothing because the frame would have been the one already on screen: no scene, no
    // composite, and the swap is to be skipped. Render thread only.
    bool frameRepeated() const { return repeated_; }
    // The sound frame the last render stepped to. Render thread only.
    const GeodeSoundFrame& soundFrame() const { return soundFrame_; }
    int width() const { return width_; }
    int height() const { return height_; }
    void warmTransition(const std::string& id);
    void cut();
    void render(double timeSeconds, GLuint targetFbo);
    // The next live frame steps by 0: the time since the last one did not pass on screen (a start or a resume after
    // a pause, a frame no vsync asked for). GL thread.
    void restartClock() { lastTimeS_ = -1.0; }
    void releaseScenes();
    // The surface is about to stop drawing (the host's pause, an in-app hide): the spares,
    // the passes' targets and the two scene targets go now (SceneResidency::shedFor), since the trim signal
    // is only read by a frame and none follows. GL thread, with the context current.
    // A drop's warm is let go with them: nothing pins it through a pause.
    void trimSpares() {
        dropWarm_.clear();
        dropAhead();
        trimScenes({}, SceneResidency::shedFor(MemoryTrim::UiHidden, false));
    }
    // The same pause, with or without a context: a kill while nothing draws is not a style's crash.
    void pauseQuarantine() {
        dropWarm_.clear();
        dropAhead();
        quarantine_.pause();
    }
    const GlProfile& profile() const { return profile_; }

private:
    struct Live {
        std::unique_ptr<Scene> scene;
        SceneParams params;
    };

    Scene* sceneFor(const std::string& id);
    Scene* readyScene(const std::string& id);
    Scene* readySecondary(const std::string& id, const std::string& other);
    Scene* attemptScene(const std::string& id);
    Scene* admitBuilt(const std::string& id, std::unique_ptr<Scene> scene);
    Scene* admitReported(const std::string& id, std::unique_ptr<Scene> scene, const std::vector<std::string>& errors);
    void failBuild(const std::string& id, const std::string& report);
    Scene* builtScene(const std::string& id);
    // Releases a built scene nothing is drawing (Liquid mode's last born style); a no-op otherwise.
    void dropScene(const std::string& id);
    // A scene just built: recorded as the most recent, then the spares over the tier's budget go (#378).
    void admitScene(const std::string& id, const Scene& scene);
    // Releases the built scenes SceneResidency says are over budget; `keepId` is pinned beside the
    // ones in use this frame.
    // A trim (#854, #999) drops what `shed` names: every spare whatever the tier would keep, and for a surface
    // that stops drawing the passes' and the scene targets too.
    void trimScenes(const std::string& keepId, TrimShed shed = {});
    // Once a frame: a spare that has stood undrawn for a while gives back its scratch (SceneResidency::rested).
    void restSpares(float wallDt);
    // One logcat line when the resident scene count changes (the device checklist reads it).
    void logResidency(float wallDt);
    std::unique_ptr<Scene> buildScene(const std::string& id);
    float beginFrame(double timeSeconds);
    // render()'s frame, timed around it by buildClock_.
    void renderFrame(double timeSeconds, GLuint targetFbo);
    void updatePcmWanted();
    // Under soundLock_: what writeAudio hears without a shared analysis (an export, a layered live feed).
    void hearOwn(const float* interleaved, int frames, int channels, int sampleRateHz);
    // Under soundLock_: asks the analysis heard now for what the sound graph set last needs beyond the frame.
    void askGraphDetail();
    // The same for the styles' own links.
    void askLinksDetail();
    void linkExport();
    void latchTuning();
    // Under soundLock_, once a frame: the frame at this renderer's sample, its triggers, feeling and waveform.
    void readSound(const sound::SharedAnalysis& heard, float dt, float fadeGain);
    // Steps styleSchedule_ once per frame (after the sound engine and musicRate_) on the picture's clock,
    // the frame's step dt times musicRate_, and requests its change, if any. Still, it holds (#999 F3).
    void applyStyleSchedule(float dt);
    void resizeTargets();
    Scene* resolveActiveScene();
    void hearRequest(const std::string& requestedId);
    // This frame's engine settings (viz/resolver/EngineSettings): the process globals, or an export's pinned copy.
    signal::EngineSettings latchEngineSettings(double timeSeconds) {
        return settingsLatch_.latch(reducedMotion_.load(std::memory_order_relaxed), timeSeconds);
    }
    // Latches the requested params and configs, steps the resolver, then the device masks.
    SceneParams resolveParams(float dt, float wallDt);
    const GeodeSoundFrame& trimmedSound(const SceneParams& p);
    const GeodeSoundFrame& sceneSound(const SceneParams& p);
    void uploadPaletteRamp(const SceneParams& p);
    void stepShapeGraph(const SceneParams& p, float dt, float wallDt);
    bool holds(const Scene& scene, const Scene* held) const;
    void resolveLayerScene();
    void stageDropWarm();
    // beginFrame, under stateLock_: takes the layer layerFollower_ hands over when it changed.
    void syncLayerLocked();
    bool ensureTargets();
    float drawSecondaryTargets(const SceneParams& p, float dt);
    void bindSecondaryTarget();
    void drawSceneTarget(Scene& scene, const SceneParams& p, float dt);
    void composite(const SceneParams& p, float progress, GLuint targetFbo, GLuint liquidTex);
    // After the composite: the UI blur region, live surfaces only; nothing at strength 0. Its targets go after
    // a short spell without a draw (wallDt, the frame's wall step).
    bool uiBlurWanted(UiBlurRegion& region);
    void deliverPcm(Scene& scene);
    // dt: the scene clock's step; inputDt: the picture's own (touch, smear, the liquid's gestures).
    void stepOverlays(Scene& scene, const SceneParams& p, float dt, float inputDt);
    void stepCamera(const SceneParams& p, float dt);
    // Liquid mode (viz/liquid): the gestures, the flow field and the dive, after the touch field steps.
    void stepLiquid(Scene& scene, const SceneParams& p, float dt, float inputDt);
    // The smear: the fingers' kicks into the flow field and this frame's bend (smearWarp_), Liquid off only.
    void stepSmear(float dt);
    // What forms at the vanishing point this frame; the scene target itself for Born = Live.
    GLuint drawBorn(Scene& scene, const SceneParams& p, float dt);
    // Runs the liquid over the scene target; 0 when Liquid is off (the composite then reads the target).
    GLuint drawLiquid(Scene& scene, const SceneParams& p, float dt);
    // A shader style's Trails with Liquid off (length, echo zoom, warp), run through the liquid pass on
    // the wall clock. 0 when its targets are not there.
    GLuint drawTrails(const Scene& scene, const SceneParams& p, float dt, float wallDt);
    // Fronts over the style's finished picture, before the trails: when any is alive, steps and draws them into the
    // pass's own target and points sceneShown_ at it (fboA_ keeps the scene's own drawing). Nothing alive: nothing
    // runs, and the pass's target is freed once it has stood idle.
    void drawFronts(const SceneParams& p, float dt, float wallDt);
    // `count` palette positions (0..1) as the colours the style draws at them, three floats each into `out`: the ramp
    // of the look's palette stack when one draws, else the old stops or cosine ramp.
    void paletteTints(const SceneParams& p, const float* positions, int count, float* out) const;
    // Things (viz/things/ThingPool.hpp) laid over the picture right after the fronts: same shape, same skip.
    void drawThings(const SceneParams& p, float dt, float wallDt);
    // Fields (viz/fields/FieldSet.hpp) bend the whole picture after the Things and before the trails, then age.
    // Nothing alive: nothing runs, and the pass's target is freed once it has stood idle.
    void drawFields(float dt, float wallDt);
    // Endless zoom (EndlessZoom.hpp, viz/passes/DivePass): the same stage over every style's finished picture.
    // Returns `shown` (0 = the scene picture, sceneShown_) when the dive is off, else the dived picture.
    GLuint drawDive(const Scene& scene, const SceneParams& p, float wallDt, GLuint shown);
    // The physics layers (viz/physics) over the finished picture: back fluid | picture | front particles. Returns
    // `shown` untouched when no layer is on (0 = the scene target), else the layered picture; with a transition
    // running it also lays them over the outgoing style (physicsOutgoingTex_), so they hold across the fade.
    GLuint drawPhysics(const SceneParams& p, float dt, float wallDt, GLuint shown);
    // The flying particles (viz/flying) over that, the same way.
    void loadFlyingGraph();
    GLuint drawFlying(const SceneParams& p, float dt, float wallDt, GLuint shown);
    bool liquidOn() const { return liveLiquid_ != liquid::Mode::Off; }
    // This frame builds or blends a style (a staged build, a transition), until a moment after the last such frame.
    // GL thread.
    void noteSettling() { settleHoldSeconds_ = kSettleHoldSeconds; }
    bool settling() const { return settleHoldSeconds_ > 0.0f; }
    void applyPendingFluidInjection();
    void applyUnderlayUpload();
    void stageAhead();
    void dropAhead() {
        for (const std::string& id : stager_.dropAhead()) aheadSent_.erase(id);
    }
    static double monotonicSeconds();
    void fail(const std::string& message);
    // Re-applies the process-wide shader overrides (viz/glsl/ShaderOverrides) to resident scenes when they change.
    void syncShaderOverrides();
    void openQuarantine();
    bool applyQuarantine();

    ShaderSource assets_;
    std::string cacheDir_;
    ProgramBinaryCache programCache_;
    DeviceGl deviceGl_;
    GlProfile profile_ = GlProfile::unprobed();
    ProgramLoader loader_{assets_, &programCache_};
    // Compiles stager_'s programs off this thread (viz/gl/CompileHelper). Before the stager, which uses it as it goes.
    CachedCompileHelper compileHelper_{programCache_};
    // Staged scene builds (live renderers only): the programs being compiled for prep_'s target.
    ProgramStager stager_{&programCache_};
    // The programs a frame can draw without (the extras' passes, Morph World's parts), built off the frame path.
    // Before the scenes, which cancel what they asked for as they go.
    StagedPrograms stagedPrograms_{&programCache_};
    ScenePrep prep_;
    // Sizes each stager step from the frame budget less the recent draws (BuildBudget::sliceFor).
    BuildClock buildClock_;
    // The frame budget's rate as StageCore hands it on (whole refresh periods of the rate setting), 0 while free-running:
    // what a build step is sized at.
    float budgetFps() const { return pacedFps_.load(std::memory_order_relaxed); }
    // This frame's turn between stager_, stagedPrograms_ and the transitions' stager: one blocking compile a frame in all.
    FrameBuilds frameBuilds_;
    // Styles that crashed this driver while building or first drawing (opened at the first surface).
    StyleQuarantine quarantine_;
    std::atomic<bool> blockingBuilds_{false};
    // While a staged attempt runs, scene errors wait here: a deferred attempt's errors are about
    // placeholders and are dropped; a whole one's are reported as an inline build would have.
    bool holdingErrors_ = false;
    std::vector<std::string> heldErrors_;
    // The style last asked for, so a failed one's report is said again when it is picked again.
    std::string reportedRequestId_;
    // The requested scene is still being staged this frame, so a layer scene not built yet waits its turn.
    bool requestedPending_ = false;
    SceneRegistry registry_;
    Overlays overlays_{loader_, stagedPrograms_};
    std::vector<std::pair<std::string, std::unique_ptr<Scene>>> scenes_;
    // Which of scenes_ stay resident, and which were sized before the last tier or scale change
    // (viz/SceneResidency). sizeStamp_ moves on every resizeTargets.
    SceneResidency residency_;
    uint32_t sizeStamp_ = 0;
    std::string quadVert_;

    TouchField touchField_;
    touch::SmearTrail smearTrail_;
    touch::SmearLinger smearLinger_;
    std::atomic<bool> smearOn_{false};
    std::atomic<float> smearStrength_{touch::kSmearStrengthDefault};
    float smearWarp_ = 0.0f;
    TrailPass trailPass_;
    CompositePass compositePass_;
    CompositePass::Inputs compositeInputs_;
    // The new style's first frames still upload textures and load its preset.
    static constexpr float kSettleHoldSeconds = 1.5f;
    float settleHoldSeconds_ = 0.0f;
    std::atomic<float> pacedFps_{0.0f};
    std::atomic<float> ownCapFps_{0.0f};
    // The scene params resolver (viz/resolver/Resolver): the per-frame chain from the requested params to the
    // drawn ones, director to safety clamp, and the stages' state. GL thread only; it is handed copies.
    signal::Resolver resolver_;
    // This frame's engine settings, latched once in beginFrame; the sound engine's tuning, the resolver,
    // the camera and the liquid all read this one copy.
    signal::EngineSettings frameSettings_{};
    // The globals live, or an export's settings pinned at prepare (pinEngineSettings); latched once a frame.
    signal::SettingsLatch settingsLatch_;
    std::atomic<int> directorStyleMoments_{0};
    // The style intent of the last moment counted; written on the stepping thread, read by a take.
    std::mutex directorIntentLock_;
    director::StyleIntent directorIntent_;  // guarded by directorIntentLock_
    // Frosted glass under the app's sheet. The region is guarded by stateLock_; uiBlurOn_ lets a frame
    // with no sheet skip the lock.
    UiBlurPass uiBlurPass_;
    UiBlurRegion uiBlurRegion_;
    std::atomic<bool> uiBlurOn_{false};
    std::atomic<bool> offscreen_{false};
    std::atomic<double> songOrigin_{0.0};
    std::atomic<bool> layerAlone_{false};
    std::atomic<bool> fedPlayersRing_{true};
    std::atomic<bool> fedOutputMix_{false};
    std::atomic<int> fixedFps_{0};
    CameraRig camera_;
    // The sound this renderer reads, never analyses on its own thread: the ring's shared analysis (live), or its
    // own ring and analysis (an export, inline; a live feed with the mic layered in, on its thread), made at the
    // first write. Each frame reads the frame at its sample (sound/interp/FrameBlend). Guarded by soundLock_ only
    // because the setters are public; in practice one thread does everything.
    mutable std::mutex soundLock_;
    std::shared_ptr<sound::SharedAnalysis> sharedSound_;
    // sharedSound_ is set, for writeAudio to look without soundLock_ (stored under it).
    std::atomic<bool> sharedHeard_{false};
    std::shared_ptr<audio::ingest::PcmRing> ownRing_;
    std::shared_ptr<sound::SharedAnalysis> ownSound_;
    sound::SharedAnalysis::Listening ownListening_;  // after ownSound_: it lets go first
    sound::SharedAnalysis::Asking graphAsking_;      // what the sound graph hears beyond the frame, and so is this
    // The styles' own links (viz/nodes/LinkedStyles), of every style drawn or coming up; GL thread.
    nodes::LinkedStyles links_;
    std::array<std::string, 4> linkedIds_;
    // What they hear beyond the frame.
    std::uint32_t linksNeed_ = 0;
    sound::SharedAnalysis::Asking linksAsking_;
    int64_t ownUnpumped_ = 0;     // export: frames written since the last pump
    int64_t listenPosition_ = -1;
    int64_t lastListen_ = -1;     // and how long it has stood still, for a paused speaker
    float listenStillSeconds_ = 0.0f;
    int64_t heardTo_ = -1;        // the last sample read of this analysis, over a flush that forgets the speaker's
    bool sectionChangeOwed_ = false;  // a boundary: the next frame fires sectionChange, as the engine's step did
    sound::interp::FrameReader soundReader_;
    sound::interp::Hits soundHits_;
    // setSoundGraph's latest with setSoundKnob's turns, and a break in the sound the graph starts over at; the resolver's
    // graph takes them on the GL thread before the frame's hops.
    nodes::Setup soundGraphSet_;
    bool soundGraphDirty_ = false;
    bool soundKnobsDirty_ = false;
    bool soundGraphRestart_ = false;
    // Whether a graph was set, so a frame without one takes no lock for it; and the look its hops are heard through.
    std::atomic<bool> soundGraphOn_{false};
    SceneParams soundGraphLook_;
    // On the analysis settings every engine here runs (SharedAnalysis's thread takes AnalysisSettings{}).
    sound::interp::Waveform soundWave_;
    GeodeSoundTuning soundTuning_ = sound::SoundEngine::defaultTuning();
    std::mutex tuningLock_;
    GeodeSoundTuning tuningNext_{};
    std::atomic<bool> tuningNew_{false};
    GeodeSoundFrame soundFrame_{};
    // The frame the scenes and the resolver hear: soundFrame_ with the band trims of the params asked about
    // (viz/BandTrim.hpp), made once per distinct trim per frame. A frame with no trim is soundFrame_ itself.
    GeodeSoundFrame trimmedSound_{};
    std::array<float, 3> trimmedKey_{};
    bool trimmedValid_ = false;
    // The player's last track boundary this renderer passed to its engine (core/sound/PlayerSignals). Starts
    // at the current one: an engine built after a boundary is already fresh. Live renderers only.
    uint64_t boundarySeen_ = sound::player::boundary().epoch;
    // The engine's feeling, copied with the frame (the director reads it), and the play it
    // belongs to: a new director seed is a new play, and the feeling starts over with it.
    sound::Emotion::State soundEmotion_{};
    bool soundHeard_ = false;
    // The automatic input gain the frame's hop was heard through, linear (sound/interp/FrameReader::autoGainDb): the
    // waveform and the raw PCM drawn this frame carry it, so they show what the analysis heard. GL thread.
    float frameInputGain_ = 1.0f;
    uint64_t emotionSeed_ = 0;
    uint64_t responderSeed_ = 0;
    bool responderSeeded_ = false;
    bool emotionSeeded_ = false;
    std::atomic<float> lookYaw_{0.0f};
    std::atomic<float> lookPitch_{0.0f};
    Framebuffer fboA_{"sceneA"};
    // The outgoing style's target: made while a transition runs, released when none does (ensureTargets).
    Framebuffer fboB_{"sceneB"};
    // The layer's own target, so a style transition (fboB_) and the layer both draw in one frame. Made while
    // a layer draws, released when none does.
    Framebuffer fboL_{"sceneLayer"};
    // Handles (viz/gl/GlHandle), so a renderer destroyed while its context lives (the cast's fallback, freed and
    // made again during a cast) deletes them, as its targets and passes do; onSurfaceCreated resets them.
    GlVertexArray quadVao_;
    GlTexture paletteLutTex_;
    // The look's palette stack, composed for this frame's amounts (resolveParams).
    palette::Ramp paletteRamp_;
    GlTexture paletteRampTex_;
    // The shape graph the Scope::Shapes styles melt into their form (viz/styles/shared/ShapeGraph, lib_shapes), ticked once a
    // frame in resolveParams from the resolved params and the frame's play seed, so the music moves it only
    // through those params; scenes read its upload through SceneHost::shapeGraph. One per renderer: live and an
    // export each tick their own on their own clock, and an export's fresh
    // renderer replays its film from the pinned seed.
    shapes::ShapeGraph shapeGraph_;

    mutable std::mutex stateLock_;
    SceneParams requestedParams_;
    WaitingParams<SceneParams> waitingParams_;
    std::string requestedSceneId_ = kFirstSceneId;
    // The style this renderer draws as its layer, picked each frame (resolveLayerScene, viz/LayerPick) and
    // written on the GL thread under stateLock_, so trimScenes keeps it resident.
    std::string layerSceneId_;
    // Under stateLock_: the Customize › Layers setting (viz/LayerState) and this renderer's view of the store
    // (followed live, pinned in an export).
    layer_state::Layer layerSetting_;
    float layerMix_ = 0.5f;
    int layerBlend_ = static_cast<int>(BlendMode::Screen);
    layer_state::Follower layerFollower_;
    std::string transitionId_ = kFirstTransitionId;
    int64_t transitionDurationMs_ = kFirstTransitionMs;
    std::atomic<bool> reducedMotion_{false};
    std::atomic<float> marchScale_{1.0f};
    std::atomic<bool> userPostFx_{true};
    // SceneRegistry::spinRate of the requested scene, set by setScene so the
    // frame never compares ids.
    std::atomic<float> sceneSpin_{0.0f};
    // beginParamMorph's latest request, handed to the resolver at the next frame latch (stateLock_).
    bool morphRequested_ = false;
    float morphRequestSec_ = 0.0f;
    // The configs the shell last set, handed to the resolver at the next frame latch (stateLock_).
    modmatrix::Document modMatrix_{};
    std::array<ReactRoute, ReactionEngine::kRoutes> reactionRoutes_{};
    bool modMatrixDirty_ = false;
    bool reactionRoutesDirty_ = false;
    responder::Config responses_;
    bool responsesDirty_ = false;
    responder::Response previewRequest_;
    bool previewDirty_ = false;
    mutable std::mutex responderLock_;
    responder::Status responderStatus_;
    PcmHandoff pcm_;
    // Whether writeAudio keeps the PCM tail: a built scene reads it, or one is being built. Set at the end of each frame.
    std::atomic<bool> pcmWanted_{true};
    int framePcmCount_ = 0;  // GL thread: samples of pcmDeliverScratch_ this frame's scenes get.
    std::vector<float> pcmDeliverScratch_;
    std::vector<float> pcmSideScratch_;
    // Drained by beginFrame; nothing queues into it since the overrides went process-wide (#364), and
    // the frame code that drains it is being moved (#344), which drops it.
    std::vector<std::pair<std::string, std::string>> pendingShaders_;
    // GL thread: the shader override each built scene was last given ("" = its built-in source), and
    // the ShaderOverrides generation syncShaderOverrides last applied. An entry lives as long as its
    // scene: a scene built again reads its override afresh in buildScene, so a dropped, evicted, deferred
    // or failed build takes its entry (and its copy of the edited source) with it.
    std::map<std::string, std::string> appliedShaders_;
    uint64_t shaderGeneration_ = 0;
    std::string fluidForceSrc_;
    std::string fluidDyeSrc_;
    bool fluidInjectionDirty_ = false;
    // W00: the underlay layer. Retained (not just "pending") so a surface recreation can
    // re-arm the dirty flag and re-upload, the same way fluidForceSrc_/fluidDyeSrc_ do above;
    // see onSurfaceCreated() and applyUnderlayUpload(). Null = cleared. Kept as the RGBA8 bytes GL
    // takes and shared, never copied, with the upload (#999: a 1080p image was held once here and
    // copied twice more on every upload, as ints and again as bytes).
    std::shared_ptr<const std::vector<uint8_t>> underlayRgba_;
    int underlayWidth_ = 0;
    int underlayHeight_ = 0;
    int underlayBlend_ = 0;
    float underlayAmount_ = 0.0f;
    bool underlayDirty_ = false;
    bool underlayMixDirty_ = false;  // the blend or amount alone changed (setUnderlayMix)
    bool underlayWhole_ = false;     // GL thread: a new surface's first frame uploads the picture whole
    // setStyleSchedule's latest schedule, moved into styleSchedule_ by the GL thread (stateLock_).
    std::optional<StyleSchedule> styleScheduleRequest_;
    StyleSchedule styleSchedule_;
    std::function<void(const std::string&)> scheduledSceneHook_;
    std::function<void(GLuint, int, int)> compositeHook_;
    // Liquid mode. The dive and the born clock are reseeded from the device's entropy each time Liquid
    // is switched on: truly random each play, the user's call, so an export does not replay the screen.
    liquid::LiquidPass liquidPass_;
    liquid::Dive liquidDive_;
    liquid::DiveFrame liquidFrame_;
    liquid::Gestures liquidGestures_;
    liquid::BornClock bornClock_;
    liquid::Mode liveLiquid_ = liquid::Mode::Off;
    Framebuffer bornFbo_{"born"};
    SceneParams bornParams_;
    bool bornRolled_ = false;
    std::string bornSceneId_;
    std::string lastBornSceneId_;
    // The secondary targets' staging asks (#369): this frame's layer, and the next style's this frame
    // and the frame before.
    std::string layerAsked_;
    // GL thread: the layer's source made a style id each frame, and the last one this renderer told
    // Customize › Layers about (layer_state::publishShown, live renderers only).
    layer_pick::Picker layerPicker_;
    std::string layerShown_;
    std::string bornAsked_;
    std::string bornAskedBefore_;
    bool liquidWasOn_ = false;
    bool trailsWereOn_ = false;
    DivePass divePass_;
    BloomPass bloomPass_;
    FrontPass frontPass_;
    fronts::FrontField fronts_;
    ThingPass thingPass_;
    things::ThingPool things_;
    FieldPass fieldPass_;
    fields::FieldSet fields_;
    // The scene's picture as the later passes read it: fboA_'s texture, or the last effect pass's (fronts, Things,
    // then Fields) result over it. fboA_ itself holds only what the scene drew, so the trails' feedback never sees an effect.
    GLuint sceneShown_ = 0;
    // fronts_.spawns(), things_.revision() and fields_.revision() as the last frame saw them.
    unsigned frontsSeen_ = 0;
    unsigned thingsSeen_ = 0;
    unsigned fieldsSeen_ = 0;
    // The physics layers (viz/physics): nothing made until a layer's param turns it on.
    physics::PhysicsLayers physicsLayers_{loader_, stagedPrograms_};
    flying::FlyPass flyPass_{loader_, stagedPrograms_};
    bool flyingGraphAsked_ = false;  // its sound graph was read, or could not be
    // The outgoing style with this frame's physics layers over it; 0 when the composite reads fboB_ as it is.
    GLuint physicsOutgoingTex_ = 0;
    endless::Follow diveFollow_;
    float divePhase_ = 0.0f;
    // 0 the plain picture .. 1 the dive: the switch fades over kDiveFadeSeconds, never cuts.
    float diveMix_ = 0.0f;
    // Seconds (the wall step) since the feedback pass last drew; its targets are freed once this reaches kFeedbackIdleSeconds.
    float feedbackIdleSeconds_ = 0.0f;
    std::atomic<int> liquidMode_{0};
    std::atomic<int> liquidModeTaken_{-1};

    SceneParams lastFinalParams_;
    // The rate params' phases (viz/params/RatePhases), stepped once a frame on the drawn params: the post pass's
    // rotation angle reads Rotation's, and Life's births (a clock Speed-integrated like a scene's uTime, wrapping
    // with it) read Speed's.
    RatePhases ratePhases_;
    speedclock::DriftClock drift_{composite::kDriftPeriod};  // the composite's Drift, for a style that does not draw its own
    Scene* activeScene_ = nullptr;
    Scene* outgoingScene_ = nullptr;
    Scene* layerScene_ = nullptr;
    std::optional<SceneParams> outgoingParams_;
    double transitionStartS_ = 0.0;
    bool sceneJustSwitched_ = false;
    int width_ = 1;
    int height_ = 1;
    int renderWidth_ = 1;
    int renderHeight_ = 1;
    uint32_t seenTrim_ = 0;  // the SceneResidency trim signal generation this renderer acted on (GL thread)
    // What `adb logcat -s GeodeRenderer` last showed of scene residency (logged on a change only).
    size_t loggedResident_ = SIZE_MAX;
    double lastTimeS_ = -1.0;
    double frameNowS_ = 0.0;
    double timeSeconds_ = 0.0;  // double, wrapped as one; cast to float where a scene or uniform takes it
    // The music's rate on the picture's clock this frame (sound::motionRate): 0 in silence.
    float musicRate_ = 0.0f;
    // The rate the picture's own clock runs at: musicRate_, or the idle pace a live picture keeps without sound.
    float pictureRate_ = 0.0f;
    // Clock control (viz/clock): the one scale the scene's clocks run at, which responses of kind Clock drive; its
    // signed move this frame (stepped in beginFrame, so a response fired in a frame takes hold on the next).
    sceneclock::SceneClock sceneClock_;
    sceneclock::ClockKind clockKind_{sceneClock_};
    // The picture kinds of the Event Responder (viz/fronts, viz/things, viz/fields: FrontResponse and its siblings),
    // over the three systems above; registered with the resolver in the constructor.
    fronts::FrontKind frontKind_{fronts_};
    things::ThingKind thingKind_{things_};
    fields::FieldKind fieldKind_{fields_};
    float sceneStep_ = 0.0f;
    // While a freeze holds the last frame, the sound the scenes hear (sceneSound).
    bool soundHeld_ = false;
    GeodeSoundFrame heldSound_{};
    GeodeSoundFrame heldTrimmed_{};
    // What a stopped clock holds: the scenes whose targets carry their last frame, and the look and size
    // they were drawn at. redrawFrames_ lets a request the params do not carry through.
    bool frameStill_ = false;
    const Scene* heldScene_ = nullptr;
    // The rig's pose when heldScene_ last drew, so a held scene that draws the rig redraws when it moves.
    CameraPose heldPose_{};
    const Scene* heldLayer_ = nullptr;
    std::array<float, SceneParams::kFieldCount> heldWire_{};
    int heldWidth_ = 0;
    int heldHeight_ = 0;
    int redrawFrames_ = 0;
    // A frame provably equal to the last one drawn (RendererFrame.cpp, stillRepeats) is not drawn. The inputs the
    // last drawn frame saw, and how long (wall seconds) every input has stood the same.
    bool repeatAllowed_ = false;
    bool repeated_ = false;
    bool stillDrawn_ = false;
    float stillSeconds_ = 0.0f;
    GeodeSoundFrame stillSound_{};
    CameraPose stillPose_{};
    float stillYaw_ = 0.0f;
    float stillPitch_ = 0.0f;
    float stillMarch_ = 1.0f;
    bool stillPostFx_ = true;
    // The last drawn frame carried the UI blur, so it is not the picture once the blur is off.
    bool stillBlurred_ = false;
    std::remove_cvref_t<decltype(std::declval<const TouchField&>().points())> stillTouch_{};
    // Hands the scene this frame's clock step and scale, then steps it.
    void updateScene(Scene& scene, const GeodeSoundFrame& sound, float dt);
    bool stillRepeats(const Scene& scene, const SceneParams& p, float wallDt, bool trails, GLuint targetFbo);
    void noteStillDrawn(bool blurred);
    // Seconds (the wall step) a request the params do not carry keeps drawing a stopped clock: a new style's
    // build and first load. redrawFrames_ stays the count for "one more frame".
    static constexpr float kRedrawSeconds = 1.0f;
    float redrawSeconds_ = 0.0f;
    // The id read from stateLock_ each frame: assigned in place, so it keeps its buffer.
    std::string requestedIdScratch_;
    // Latched once per frame in beginFrame, so the
    // rest of the frame (composite(), drawSecondaryTargets(), ...) reads a
    // stable snapshot instead of racing pinLayer()/setTransition() on
    // stateLock_.
    float frameLayerMix_ = 0.5f;
    int frameLayerBlend_ = static_cast<int>(BlendMode::Screen);
    std::string frameTransitionId_ = kFirstTransitionId;
    int64_t frameTransitionDurationMs_ = kFirstTransitionMs;
    // The transition in flight, fixed when its switch happens (core/viz/director/TransitionChoice): the id "random"
    // draws one per change, warmed ahead as nextRandomTransition_, and an automatic change fades longer.
    std::string switchTransitionId_ = kFirstTransitionId;
    int64_t switchTransitionMs_ = kFirstTransitionMs;
    std::string playedTransitionId_;
    int64_t playedTransitionMs_ = 0;
    std::string nextRandomTransition_;
    uint64_t transitionRng_ = 0;
    uint64_t seenAutoMark_ = 0;
    // When Auto's change lands (viz/director/AutoSwitch): its hold, the frame's step and Rhythm's grid on it (the
    // metre held across frames), the params latched with the request, and the picks by hand seen so far.
    auto_switch::Switch autoSwitch_;
    float gateDt_ = 0.0f;
    change_gate::Grid frameGrid_;
    int gateMeter_ = 4;
    SceneParams frameParams_;
    uint64_t handPicksSeen_ = 0;
    // A drop's style warmed during a build (viz/director/DropWarm), and whether the analysis ahead of the speaker
    // (its newest hop, sound/interp/PlayoutClock's latency ahead) already hears the build or the drop.
    drop_warm::Warm dropWarm_;
    bool buildAhead_ = false;
    // A drop's warm builds quietly (readyScene): no error shown, no inline build; whether its build gave up.
    bool quietBuild_ = false;
    bool quietGaveUp_ = false;
    // The styles this context has sent to compile ahead of being asked for (stageAhead), and how long nothing else has
    // been building.
    std::set<std::string> aheadSent_;
    float aheadCalm_ = 0.0f;
    std::string lastError_;
};

}  // namespace geode::viz
