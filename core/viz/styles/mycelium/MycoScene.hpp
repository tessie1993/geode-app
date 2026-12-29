#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <optional>
#include <string>

#include "viz/gl/Program.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/life/FieldPresent.hpp"
#include "viz/styles/shared/SceneCommon.hpp"
#include "viz/styles/catalogue/StyleCatalog.hpp"
#include "viz/styles/mycelium/MycoMath.hpp"

namespace geode::viz {

// Physarum agents depositing into a blurred trail field, presented in 3D (FieldPresent, myco_show_frag on
// lib_field3d): the trail is a network of living cords over the floor and the roof of a cavern the rig flies
// through, and fruiting bodies stand where the network is dense. A finger seeds the floor where its ray meets it.
class MycoScene : public Scene {
public:
    MycoScene(const styles::MycoStyle& style, ProgramLoader loader, SceneHost host)
        : id_(style.id), style_(style), loader_(loader), host_(std::move(host)) {}
    ~MycoScene() override { release(); }

    const std::string& id() const override { return id_; }
    SceneFamily family() const override { return SceneFamily::Fluid; }
    void init() override;
    void prepare() override { present_.prepare(); }
    bool buildFailed() const override { return !programOk_ || present_.buildFailed(); }
    void setCamera(const CameraPose* pose) override { present_.setCamera(pose); }
    bool drawsCamera() const override { return present_.drawsCamera(); }
    void redrawHeld() override { present_.redraw(); }
    void setParams(const SceneParams& params) override {
        params_ = params;
        present_.setParams(params);
    }
    void resize(int width, int height) override;
    void update(const GeodeSoundFrame& features, float dt) override;
    void simulate() override;
    void draw(float timeSeconds) override;
    void shedScratch() override {
        if (agents_) agents_->shedWrite();
        if (trail_) trail_->shedWrite();
    }
    void release() override;
    void acceptPcm(const float* samples, int count) override { pcmPulse_.accept(samples, count); }
    bool readsPcm() const override { return true; }
    void setTouchField(const TouchField* field) override { touch_ = field; }

private:
    static constexpr int kTrailRes = 384;
    static constexpr float kEnvRisePerSec = 9.0f;
    static constexpr float kEnvFallPerSec = 2.4f;
    static constexpr float kByteFallbackDeposit = 0.125f;
    static constexpr float kTouchBirthPerSecond = 0.35f;
    static constexpr float kTouchBirthPerFrameCap = 0.02f;

    bool ensureBuffers();
    int mapTouch(std::array<float, TouchField::kMaxPoints * TouchField::kPointStride>& out) const;

    std::string id_;
    styles::MycoStyle style_;
    ProgramLoader loader_;
    SceneHost host_;
    SceneParams params_;
    bool hasPending_ = false;
    GeodeSoundFrame pending_{};
    int width_ = 1;
    int height_ = 1;
    float time_ = 0.0f;
    float lastDt_ = 1.0f / 60.0f;
    myco::TickClock ticks_;
    UniformCache agent_{0};
    UniformCache deposit_{0};
    UniformCache blur_{0};
    present::FieldPresent present_;
    bool programOk_ = false;
    bool simulated_ = false;
    GLuint vao_ = 0;
    std::optional<fluid::Formats> formats_;
    std::optional<fluid::DoubleFbo> agents_;
    std::optional<fluid::DoubleFbo> trail_;
    bool byteTrail_ = false;
    bool agentsSeeded_ = false;
    PcmPulse pcmPulse_;
    float pcmStrike_ = 0.0f;
    float envBass_ = 0.0f;
    float envTreble_ = 0.0f;
    const TouchField* touch_ = nullptr;
};

}  // namespace geode::viz
