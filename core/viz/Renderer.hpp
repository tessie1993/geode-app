#pragma once
#include <GLES3/gl3.h>
#include <android/asset_manager.h>

#include <array>
#include <type_traits>
#include <utility>
#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "api/geode_api.h"
#include "viz/resolver/Resolver.hpp"
#include "viz/knobs/KnobGraphs.hpp"
#include "sound/PlayerSignals.hpp"
#include "sound/SoundEngine.hpp"
#include "sound/hop/SharedAnalysis.hpp"
#include "sound/interp/FrameBlend.hpp"
#include "sound/interp/Hits.hpp"
#include "sound/interp/Waveform.hpp"
#include "viz/CameraRig.hpp"
#include "viz/passes/CompositePass.hpp"
#include "viz/passes/CompositeTerms.hpp"
#include "viz/director/AutoSwitch.hpp"
#include "viz/director/DropWarm.hpp"
#include "viz/director/Director.hpp"
#include "viz/passes/BloomPass.hpp"
#include "viz/passes/DivePass.hpp"
#include "viz/passes/EndlessZoom.hpp"
#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/GlHandle.hpp"
#include "viz/gl/GlProfile.hpp"
#include "viz/looks/LookSnapshot.hpp"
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
    // How long a change of style by hand fades unless setFadeMs says otherwise; an automatic one is timed from it
    // (core/viz/director/TransitionChoice).
    static constexpr int64_t kFadeMs = 1200;

    Renderer(AAssetManager* assets, std::string cacheDir);
    ~Renderer();

    // Any thread.
    void setParams(const SceneParams& params);
    // The params of a look on `sceneId`, a style asked for but not set yet: live, they are drawn from the frame that
    // sets it (WaitingParams). An export sets its scene itself, so there they count at once.
    void setParams(const SceneParams& params, const std::string& sceneId);
    // The person's knobs of every style, as SavedKnobs' text (viz/knobs); "" while they all rest. Each style is drawn with its
    // own, however it came up, so they wait for none. Reads the graphs at the first text that turns one. Any thread.
    void setStyleKnobs(std::string_view saved);
    // The two at once: no frame draws one without the other.
    void setParams(const SceneParams& params, const std::string* sceneId, std::string_view savedKnobs);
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
    // An export's engine settings (signal::SettingsLatch, #350): pinned once at prepare, after which this
    // renderer never reads the process-wide director again, so a live change and the player moving on never reach
    // a render in progress. The director comes from the user's switch, `entitled` and `durationMs`
    // (director::forExport). Any thread.
    void pinEngineSettings(bool entitled, long long durationMs) { settingsLatch_.pinForExport(entitled, durationMs); }
    // The rest of an export's pinned play, after pinEngineSettings and before the first frame: whether its director is
    // on, the analysed song that plans from, and another play's seed.
    bool pinnedDirector() const { return settingsLatch_.pinnedDirector(); }
    void pinSong(songmap::MapPtr map, long long startMs) { settingsLatch_.pinSong(std::move(map), startMs); }
    void pinSeed(uint64_t seed) { settingsLatch_.pinSeed(seed); }
    void editPin(const std::function<void(signal::EngineSettings&)>& edit) { settingsLatch_.editPin(edit); }
    // The frame just drawn: the style on screen ("" before the first) and the settings it was latched with. Render thread.
    std::string drawnSceneId() const { return activeScene_ ? activeScene_->id() : std::string(); }
    const signal::EngineSettings& drawnSettings() const { return frameSettings_; }
    // How long the last change of style faded, as played rather than as asked: Auto's own length. 0 before the first.
    // Render thread.
    int64_t playedFadeMs() const { return playedFadeMs_; }
    // How long a change of style fades (kFadeMs until set). Any thread.
    void setFadeMs(int64_t ms);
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
    // How many times the director committed a look at a new section or a drop since the last take.
    // The shell's Auto changes style on each (one Auto mode: the director picks the moments). Taking them
    // publishes the director's style intent for Auto's pick (viz/director/DirectorStyle), so the renderer whose
    // moments the shell takes is the one whose director names the next style. Any thread.
    int takeDirectorStyleMoments();
    // Whether a take would find any, without taking: the live frame's event (geode_viz_frame).
    bool directorStyleMomentsPending() const { return directorStyleMoments_.load(std::memory_order_acquire) > 0; }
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
    int width() const { return width_; }
    int height() const { return height_; }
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
        trimScenes({}, SceneResidency::shedFor(MemoryTrim::UiHidden, false));
    }
    // The same pause, with or without a context: a kill while nothing draws is not a style's crash.
    void pauseQuarantine() {
        dropWarm_.clear();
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
    // The turned knobs of a saved text, null for none.
    std::shared_ptr<const knobs::TurnedKnobs> turnedKnobs(std::string_view saved) const;
    void setParamsLocked(const SceneParams& params, const std::string* sceneId);
    Scene* resolveActiveScene();
    void hearRequest(const std::string& requestedId);
    // This frame's engine settings (viz/resolver/EngineSettings): the process globals, or an export's pinned copy.
    signal::EngineSettings latchEngineSettings(double timeSeconds) {
        return settingsLatch_.latch(reducedMotion_.load(std::memory_order_relaxed), timeSeconds);
    }
    // Latches the requested params and configs, steps the resolver, then the device masks.
    SceneParams resolveParams(float dt, float wallDt);
    const GeodeSoundFrame& trimmedSound(const SceneParams& p);
    void stepShapeGraph(const SceneParams& p, float dt, float wallDt);
    bool holds(const Scene& scene, const Scene* held) const;
    void stageDropWarm();
    bool ensureTargets();
    // The style a change leaves, into its own target; returns how far the fade to the new one is, 1 with none running.
    float drawOutgoing(const SceneParams& p, float dt);
    void drawSceneTarget(Scene& scene, const SceneParams& p, float dt);
    void composite(float progress, GLuint targetFbo, GLuint liquidTex);
    // After the composite: the UI blur region, live surfaces only; nothing at strength 0. Its targets go after
    // a short spell without a draw (wallDt, the frame's wall step).
    bool uiBlurWanted(UiBlurRegion& region);
    void deliverPcm(Scene& scene);
    void stepOverlays(Scene& scene, const SceneParams& p, float dt);
    void stepCamera(const SceneParams& p, float dt);
    // Liquid mode (viz/liquid): the gestures, the flow field and the dive, after the touch field steps.
    void stepLiquid(Scene& scene, const SceneParams& p, float dt);
    // The smear: the fingers' kicks into the flow field and this frame's bend (smearWarp_), Liquid off only.
    void stepSmear(float dt);
    // What forms at the vanishing point this frame; the scene target itself for Born = Live.
    GLuint drawBorn(Scene& scene, const SceneParams& p, float dt);
    // Runs the liquid over the scene target; 0 when Liquid is off (the composite then reads the target).
    GLuint drawLiquid(Scene& scene, const SceneParams& p, float dt);
    // A shader style's Trails with Liquid off (length, echo zoom, warp), run through the liquid pass on
    // the wall clock. 0 when its targets are not there.
    GLuint drawTrails(const Scene& scene, const SceneParams& p, float dt, float wallDt);
    // Endless zoom (EndlessZoom.hpp, viz/passes/DivePass): the same stage over every style's finished picture.
    // Returns `shown` (0 = the scene target) when the dive is off, else the dived picture.
    GLuint drawDive(const Scene& scene, const SceneParams& p, float wallDt, GLuint shown);
    // The physics layers (viz/physics) over the finished picture: back fluid | picture | front particles. Returns
    // `shown` untouched when no layer is on (0 = the scene target), else the layered picture; with a transition
    // running it also lays them over the outgoing style (physicsOutgoingTex_), so they hold across the fade.
    GLuint drawPhysics(const SceneParams& p, float dt, float wallDt, GLuint shown);
    bool liquidOn() const { return liveLiquid_ != liquid::Mode::Off; }
    // This frame builds or blends a style (a staged build, a transition), until a moment after the last such frame.
    // GL thread.
    void noteSettling() { settleHoldSeconds_ = kSettleHoldSeconds; }
    bool settling() const { return settleHoldSeconds_ > 0.0f; }
    void applyUnderlayUpload();
    static double monotonicSeconds();
    void fail(const std::string& message);
    void openQuarantine();
    bool applyQuarantine();

    ShaderSource assets_;
    std::string cacheDir_;
    ProgramBinaryCache programCache_;
    DeviceGl deviceGl_;
    GlProfile profile_ = GlProfile::unprobed();
    ProgramLoader loader_{assets_, &programCache_};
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
    // This frame's turn between stager_, stagedPrograms_ and the composite's stager: one blocking compile a frame in all.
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
    // The requested scene is still being staged this frame, so Liquid mode's next style waits its turn.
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
    // The person's knobs, latched with the params; and those of Liquid mode's next style, drawn beside the one on screen.
    std::shared_ptr<const knobs::TurnedKnobs> styleKnobs_;  // guarded by stateLock_
    std::shared_ptr<const knobs::TurnedKnobs> frameKnobs_;
    signal::StyleKnobPlayer bornKnobs_;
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
    // Whether a graph was set; and the look its hops, and the turned style knobs', are heard through.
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
    bool emotionSeeded_ = false;
    Framebuffer fboA_{"sceneA"};
    // The outgoing style's target: made while a transition runs, released when none does (ensureTargets).
    Framebuffer fboB_{"sceneB"};
    // Handles (viz/gl/GlHandle), so a renderer destroyed while its context lives (the cast's fallback, freed and
    // made again during a cast) deletes them, as its targets and passes do; onSurfaceCreated resets them.
    GlVertexArray quadVao_;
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
    int64_t fadeMs_ = kFadeMs;
    std::atomic<bool> reducedMotion_{false};
    std::atomic<float> marchScale_{1.0f};
    std::atomic<bool> userPostFx_{true};
    // SceneRegistry::spinRate of the requested scene, set by setScene so the
    // frame never compares ids.
    std::atomic<float> sceneSpin_{0.0f};
    // beginParamMorph's latest request, handed to the resolver at the next frame latch (stateLock_).
    bool morphRequested_ = false;
    float morphRequestSec_ = 0.0f;
    // The routes last set, handed to the resolver at the next frame latch (stateLock_).
    std::array<ReactRoute, ReactionEngine::kRoutes> reactionRoutes_{};
    bool reactionRoutesDirty_ = false;
    PcmHandoff pcm_;
    // Whether writeAudio keeps the PCM tail: a built scene reads it, or one is being built. Set at the end of each frame.
    std::atomic<bool> pcmWanted_{true};
    int framePcmCount_ = 0;  // GL thread: samples of pcmDeliverScratch_ this frame's scenes get.
    std::vector<float> pcmDeliverScratch_;
    std::vector<float> pcmSideScratch_;
    // W00: the underlay layer. Retained (not just "pending") so a surface recreation can
    // re-arm the dirty flag and re-upload; see onSurfaceCreated() and applyUnderlayUpload(). Null =
    // cleared. Kept as the RGBA8 bytes GL takes and shared, never copied, with the upload (#999: a
    // 1080p image was held once here and copied twice more on every upload, as ints and again as bytes).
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
    bool liquidWasOn_ = false;
    bool trailsWereOn_ = false;
    DivePass divePass_;
    BloomPass bloomPass_;
    // The physics layers (viz/physics): nothing made until a layer's param turns it on.
    physics::PhysicsLayers physicsLayers_{loader_, stagedPrograms_};
    // The outgoing style with this frame's physics layers over it; 0 when the composite reads fboB_ as it is.
    GLuint physicsOutgoingTex_ = 0;
    endless::Follow diveFollow_;
    float divePhase_ = 0.0f;
    // 0 the plain picture .. 1 the dive: the switch fades over kDiveFadeSeconds, never cuts.
    float diveMix_ = 0.0f;
    // Seconds (the wall step) since the feedback pass last drew; its targets are freed once this reaches kFeedbackIdleSeconds.
    float feedbackIdleSeconds_ = 0.0f;

    SceneParams lastFinalParams_;
    // The rate params' phases (viz/params/RatePhases), stepped once a frame on the drawn params: the post pass's
    // rotation angle reads Rotation's, and Life's births (a clock Speed-integrated like a scene's uTime, wrapping
    // with it) read Speed's.
    RatePhases ratePhases_;
    speedclock::DriftClock drift_{composite::kDriftPeriod};  // the composite's Drift, for a style that does not draw its own
    Scene* activeScene_ = nullptr;
    Scene* outgoingScene_ = nullptr;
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
    // How far the picture's clock moves this frame: the frame's step at pictureRate_ (beginFrame).
    float sceneStep_ = 0.0f;
    // What a stopped clock holds: the scenes whose targets carry their last frame, and the look and size
    // they were drawn at. redrawFrames_ lets a request the params do not carry through.
    bool frameStill_ = false;
    const Scene* heldScene_ = nullptr;
    // The rig's pose when heldScene_ last drew, so a held scene that draws the rig redraws when it moves.
    CameraPose heldPose_{};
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
    float stillMarch_ = 1.0f;
    bool stillPostFx_ = true;
    std::remove_cvref_t<decltype(std::declval<const TouchField&>().points())> stillTouch_{};
    // Hands the scene this frame's clock step, then steps it.
    void updateScene(Scene& scene, const GeodeSoundFrame& sound, float dt);
    bool stillRepeats(const Scene& scene, const SceneParams& p, float wallDt, bool trails, GLuint targetFbo);
    void noteStillDrawn();
    // Seconds (the wall step) a request the params do not carry keeps drawing a stopped clock: a new style's
    // build and first load. redrawFrames_ stays the count for "one more frame".
    static constexpr float kRedrawSeconds = 1.0f;
    float redrawSeconds_ = 0.0f;
    // The id read from stateLock_ each frame: assigned in place, so it keeps its buffer.
    std::string requestedIdScratch_;
    // The fade in flight, fixed when its switch happens (core/viz/director/TransitionChoice): an automatic change
    // fades longer.
    int64_t playedFadeMs_ = 0;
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
    std::string lastError_;
};

}  // namespace geode::viz
