#pragma once
#include <GLES3/gl3.h>

#include <cstdint>
#include <functional>
#include <memory>
#include <string>
#include <vector>

#include "api/geode_api.h"
#include "viz/CameraRig.hpp"
#include "viz/params/Params.hpp"
#include "viz/sparks/SceneLayer.hpp"
#include "viz/styles/shared/ShapeGraph.hpp"
#include "viz/input/TouchField.hpp"

namespace geode::viz::fields {
class FieldSet;
}

namespace geode::viz {

namespace nodes {
class StyleLinks;
}

enum class SceneFamily { Shader, Fluid };

// A scene, plus the optional hooks the renderer wires by capability rather than by class.
class Scene {
public:
    Scene() = default;
    virtual ~Scene() = default;
    // A scene owns GL names: neither copied nor moved (viz/gl/GlHandle.hpp).
    Scene(const Scene&) = delete;
    Scene& operator=(const Scene&) = delete;
    virtual const std::string& id() const = 0;
    virtual SceneFamily family() const = 0;
    virtual void init() = 0;
    // After init and the renderer's setup: builds whatever the first draw() would otherwise build,
    // so a staged build (ScenePrep) sees every program the scene needs before it is shown.
    virtual void prepare() {}
    // After prepare(): true when the scene has nothing to draw because its program failed to build.
    // The renderer then drops it and keeps the scene it had (ScenePrep::fail).
    virtual bool buildFailed() const { return false; }
    virtual void setParams(const SceneParams& params) = 0;
    virtual void resize(int width, int height) = 0;
    // sound: the renderer's sound frame with this scene's band trims applied (gainAdjusted).
    virtual void update(const GeodeSoundFrame& sound, float dt) = 0;
    // Clock control (viz/clock): this frame's signed move of the scene clock (a jump when a stutter loops) and its
    // scale; set before every update().
    virtual void setClockStep(float step, float rate) { (void) step; (void) rate; }
    // After update(), before the renderer binds the scene target: the scene's offscreen passes (a simulation's steps),
    // so the target's own pass holds only the picture. A scene that overrides it keeps draw() able to run it when the
    // renderer did not (a layer, an outgoing scene).
    virtual void simulate() {}
    virtual void draw(float timeSeconds) = 0;
    // GL thread: the scene is not drawn for a while (the app hidden, a spare gone idle). Frees what its next step
    // writes whole before it reads it, and keeps its picture; that step makes it again. Called more than once.
    virtual void shedScratch() {}
    virtual void release() = 0;

    // True for a scene that overrides acceptPcm / acceptPcmStereo: the renderer hands PCM on only while one is resident.
    virtual bool readsPcm() const { return false; }
    virtual void acceptPcm(const float* samples, int count) { (void) samples; (void) count; }
    // The same block with its side signal ((L - R) / 2, zero for a mono source), for a scene that draws
    // left against right. Every other scene takes the mono mix.
    virtual void acceptPcmStereo(const float* mono, const float* side, int count) {
        (void) side;
        acceptPcm(mono, count);
    }
    virtual void setPaletteLut(GLuint texture) { (void) texture; }
    // Before init: the style's own links, stepped by the renderer before each update(); null for a style without. A scene
    // draws its properties from where they stand (nodes::StyleLinks::values).
    virtual void setLinks(std::shared_ptr<const nodes::StyleLinks> links) { (void) links; }
    virtual void setTouchField(const TouchField* field) { (void) field; }
    // The renderer's camera rig pose, stable for the scene's lifetime; stepped once per frame before draw.
    virtual void setCamera(const CameraPose* pose) { (void) pose; }
    // True when the scene draws the rig's 3D pose itself, so the composite must not also apply its flat projection.
    virtual bool drawsCamera() const { return false; }
    // True when the scene also bends its own shape and grades its own colour by the look's controls, so the composite
    // must do neither a second time (grade::gateFor). A scene that draws the rig through the shared shader block does; one
    // that only projects geometry of its own from the pose says false, and the composite finishes its picture.
    virtual bool finishesItself() const { return drawsCamera(); }
    // A held scene (Renderer::holds) that draws the rig itself, when the rig moved since the frame it holds:
    // draw what it holds again from the new pose without stepping it, so the eye never freezes with the field.
    virtual void redrawHeld() {}
    virtual void setFragmentSource(const std::string& source) { (void) source; }
    // GL thread: a part of the picture is still on its way (a live edit still compiling, or Marble Burst's body, built
    // on a worker) and only drawing on brings it in, so the renderer does not leave the frame undrawn while the picture
    // stands still.
    virtual bool owesPicture() const { return false; }
    // > 0 keeps the previous frame in the scene target (Curl Flow); 0 clears it.
    virtual float trailRetention(const SceneParams& params) const { (void) params; return 0.0f; }
    virtual GLuint velocityTexture() const { return 0; }
    // The fluid scene runs its own flow field.
    virtual bool isFluid() const { return false; }
    virtual void setInjectionShaders(const std::string& forceSrc, const std::string& dyeSrc) { (void) forceSrc; (void) dyeSrc; }

    // What is drawn into this scene's picture beside the scene itself, whatever kind it is; none for most. Set before start().
    void setLayer(std::unique_ptr<SceneLayer> layer) { layer_ = std::move(layer); }

    // The scene with its layer: what the renderer calls in place of init, prepare, update, draw, redrawHeld, shedScratch
    // and release.
    void start() {
        init();
        if (layer_) layer_->init();
    }
    void build() {
        prepare();
        if (layer_) layer_->prepare();
    }
    // clock and rate: setClockStep's.
    void step(const GeodeSoundFrame& sound, float speed, float clock, float rate, float dt) {
        setClockStep(clock, rate);
        update(sound, dt);
        if (layer_) layer_->update(dt, speed * clock);
    }
    void paint(float timeSeconds) {
        const bool layered = layer_ && layer_->begin();
        draw(timeSeconds);
        if (layered) layer_->end();
    }
    void repaintHeld() {
        if (layer_) layer_->update(0.0f, 0.0f);
        const bool layered = layer_ && layer_->begin();
        redrawHeld();
        if (layered) layer_->end();
    }
    // It comes up in place of another scene, having been drawn before. By the renderer's word and not by the time that
    // passed: a picture that stands still is not drawn either, and an export must do as the screen does.
    void arrive() {
        if (layer_) layer_->clear();
    }
    void rest() {
        shedScratch();
        if (layer_) layer_->shed();
    }
    void close() {
        release();
        if (layer_) layer_->release();
    }

private:
    std::unique_ptr<SceneLayer> layer_;
};

struct SceneHost {
    // "" clears the last error, as a successful compile does.
    std::function<void(const std::string&)> onShaderError;
    // Settings › Performance's march-step multiplier (0..1); unset means full budget.
    std::function<float()> marchScale;
    // The play's seed: the auto-director's (viz/director/Director), or the one an export pinned, so a scene
    // that draws its own choices from it (Morph World's worlds) replays the film the screen showed.
    // Unset reads as 0.
    std::function<uint64_t()> playSeed;
    // Whether this renderer draws an export (geode_viz_set_offscreen): its frames are on the render clock,
    // so nothing in a scene may wait on the wall clock. Unset reads as live.
    std::function<bool()> offscreen;
    // The look's palette stack as a kRampSize × 1 texture (viz/colour/Palette), 0 while the look keeps none and
    // its old colour params draw.
    std::function<GLuint()> paletteRamp;
    // The shape graph (viz/styles/shared/ShapeGraph) as this frame uploads it: the renderer ticks one graph once a frame after
    // its params resolve, so every scene it draws (the style, the one leaving, the layer) melts in the same shapes,
    // and live and an export each draw their own renderer's. Unset reads as an empty graph.
    std::function<const shapes::Packed*()> shapeGraph;
    // The live Fields (viz/fields/FieldSet), read only: the fluid takes each as a force on its flow and its
    // particles. Unset reads as none.
    std::function<const fields::FieldSet*()> fieldSet;
    // Settings > Performance's extra effects, which a scene's optional parts (sparks) keep to. Unset reads as on.
    std::function<bool()> extraEffects;
};

}  // namespace geode::viz
