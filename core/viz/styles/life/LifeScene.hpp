#pragma once
#include <EGL/egl.h>
#include <GLES3/gl3.h>

#include <array>
#include <optional>
#include <string>

#include "viz/gl/Program.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/glsl/SoundUniforms.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/styles/life/FieldPresent.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/shared/SceneCommon.hpp"
#include "viz/styles/catalogue/StyleCatalog.hpp"

namespace geode::viz {

// Lenia and Gray-Scott cellular fields, reseeded when a census finds them dead.
//
// The sound engine plays the organism, it does not flash it. Every reading is folded in update() (so a
// one-frame trigger is never lost between draws) into a few quantities the solver understands: matter
// to inject (melody buds, hat spores), a rule that breathes (snare and surge widen
// the growth window, kick16 and hard cuts morph to another of the style's four rule presets), a time
// rate (quiet music freezes the colonies into still forms, busy music sets them squirming) and a drift
// on the curved sound clock, which only ever moves forward. The field is presented in 3D (FieldPresent,
// life_show_frag on lib_field3d): the living matter is the relief of a terrain the rig flies over, or of a
// torus or sphere it circles, each style its own, with two materials picked by cell age. A finger seeds the
// field where its ray meets the surface.
class LifeScene : public Scene {
public:
    LifeScene(const styles::LifeStyle& style, ProgramLoader loader, SceneHost host)
        : id_(style.id), style_(style), loader_(loader), host_(std::move(host)) {}
    ~LifeScene() override { release(); }

    const std::string& id() const override { return id_; }
    SceneFamily family() const override { return SceneFamily::Fluid; }
    void init() override;
    void setParams(const SceneParams& params) override {
        params_ = params;
        present_.setParams(params);
    }
    void resize(int width, int height) override;
    void update(const GeodeSoundFrame& features, float dt) override;
    void simulate() override;
    void draw(float timeSeconds) override;
    void shedScratch() override {
        if (state_) state_->shedWrite();
    }
    void release() override;
    void acceptPcm(const float* samples, int count) override { pcmPulse_.accept(samples, count); }
    bool readsPcm() const override { return true; }
    void setTouchField(const TouchField* field) override { touch_ = field; }
    void prepare() override { present_.prepare(); }
    bool buildFailed() const override { return !programOk_ || present_.buildFailed(); }
    void setPaletteLut(GLuint texture) override { present_.setPaletteLut(texture); }
    void setCamera(const CameraPose* pose) override { present_.setCamera(pose); }
    bool drawsCamera() const override { return present_.drawsCamera(); }
    void redrawHeld() override { present_.redraw(); }

private:
    static constexpr int kSimRes = 288;
    static constexpr int kPresets = 4;
    static constexpr float kSeedSeconds = 0.5f;
    static constexpr float kGoldenAngle = 2.399963f;
    static constexpr float kCensusSeconds = 4.0f;
    static constexpr float kStarved = 0.004f;
    static constexpr float kOvergrown = 0.985f;
    // Solver rate in silence: low enough that colonies read as still forms, not zero so they never die of it.
    static constexpr float kStillRate = 0.1f;
    static constexpr float kRateSeconds = 0.8f;
    // A rule preset change morphs over this time constant, so patterns transform instead of snapping.
    static constexpr float kMorphSeconds = 1.6f;
    // Drift in sim texels per unit of the curved clock (~1 per second of typical music).
    static constexpr float kDriftTexelsPerClock = 4.0f;

    // The rule the solver runs: Lenia (mu, sigma) or Gray-Scott (feed, kill).
    struct Rule {
        float mu;
        float sigma;
        float feed;
        float kill;
    };

    fluid::DoubleFbo* ensureState();
    static void wrapAround(const fluid::Fbo& side);
    // The census reads its probes into censusPbo_ and maps them once censusFence_ has passed, a frame or more
    // later, so the GL thread never waits on the GPU for five texels.
    void startCensus(fluid::DoubleFbo& field, GLint restoreFbo);
    void finishCensus();
    void dropCensus();
    Rule preset(int index) const;
    void steer(const GeodeSoundFrame& f, float dt);
    int mapTouch(const fluid::DoubleFbo& field, std::array<float, TouchField::kMaxPoints * TouchField::kPointStride>& out) const;

    std::string id_;
    styles::LifeStyle style_;
    ProgramLoader loader_;
    SceneHost host_;
    SceneParams params_;
    SoundUniforms sound_;
    int width_ = 1;
    int height_ = 1;
    float time_ = 0.0f;
    float lastDt_ = 1.0f / 60.0f;
    static constexpr int kMaxSteps = 8;
    float stepCarry_ = 0.0f;  // steps owed, carried between frames
    GLuint stepProgram_ = 0;
    UniformCache stepLocs_{0};
    present::FieldPresent present_;
    bool simulated_ = false;
    bool programOk_ = false;
    GLuint vao_ = 0;
    std::optional<fluid::Formats> formats_;
    std::optional<fluid::DoubleFbo> state_;
    bool byteState_ = false;
    PcmPulse pcmPulse_;
    float pcmStrike_ = 0.0f;
    float seedRemain_ = 0.0f;
    float seedSalt_ = 0.0f;
    float censusAge_ = 0.0f;
    GLuint censusPbo_ = 0;
    GLsync censusFence_ = nullptr;  // set while a census is in flight
    EGLContext censusContext_ = EGL_NO_CONTEXT;  // the context that made censusFence_
    bool censusBytes_ = false;      // the in-flight census read RGBA8 texels, not float ones
    const TouchField* touch_ = nullptr;

    // Steering, folded from the sound frame in update() and consumed by draw().
    float rate_ = kStillRate;
    float budFeed_ = 0.0f;
    float budX_ = 0.5f;
    float budY_ = 0.5f;
    float ink_ = 0.5f;
    float sprinkle_ = 0.0f;
    Rule rule_{};
    Rule live_{};
    int preset_ = 0;
    float heading_ = 0.0f;
    float headingTarget_ = 0.0f;
    float driftX_ = 0.0f;
    float driftY_ = 0.0f;
    float lastCurved_ = 0.0f;
    bool clockPrimed_ = false;
};

}  // namespace geode::viz
