#pragma once
#include <optional>

#include "viz/gl/Quad.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/styles/shared/FluidParticles.hpp"
#include "viz/styles/fluid/FluidSceneBase.hpp"

namespace geode::viz {

// Particles carried by a curl-noise field re-evaluated every audio frame.
class CurlFlowScene : public FluidSceneBase {
public:
    CurlFlowScene(ProgramLoader loader, SceneHost host)
        : FluidSceneBase("curlflow", kWallWrapSeconds, loader, std::move(host)), particles_(loader_) {}
    ~CurlFlowScene() override { release(); }

    void init() override;
    bool buildFailed() const override { return !available_; }
    void resize(int width, int height) override;
    void update(const GeodeSoundFrame& features, float dt) override;
    void simulate() override;
    void draw(float timeSeconds) override;
    void shedScratch() override { particles_.shedScratch(); }
    void release() override;
    float trailRetention(const SceneParams& params) const override;

protected:
    GeodeSoundFrame idleFeatures(float dt) override { (void) dt; return idleAudioFeatures(0.0f, 0.0f, 0.0f, 0.0f); }
    // The population follows the fluid quality tiers (Tier::curlParticleSide): the tracers are all
    // this style draws, so they are where a fast GPU's budget goes.
    void onApplyQualityTier(int index, bool userChanged) override;

private:
    static constexpr float kNoiseWrapSeconds = 628.31853f;
    static constexpr float kWallWrapSeconds = 7100.0f;

    fluid::Particles particles_;
    fluid::Formats formats_;
    std::optional<fluid::Fbo> field_;
    UniformCache fieldUniforms_{0};
    FullscreenTriangle quad_;
    float noiseTime_ = 0.0f;
    float wallTime_ = 0.0f;
    float pcmKick_ = 0.0f;
    bool simulated_ = false;
    float aspect_ = 1.0f;
    int particleCount_ = 0;
    bool available_ = false;
};

}  // namespace geode::viz
