#pragma once
#include <GLES3/gl3.h>

#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/burst/BandLevels.hpp"
#include "viz/styles/burst/BustModel.hpp"
#include "viz/styles/burst/SurfaceParticles.hpp"
#include "viz/styles/shared/Scene.hpp"

namespace geode::viz {

// Marble Burst: a dark low-poly bust. Eight bands of the spectrum each own a few regions of its surface; a region
// that sounds is pushed out into spikes, and the spikes shed glowing dots that fly off along the normal, are braked
// and stirred by the air, bounce off the bust and fade. In silence the bust stands still and nothing is born.
//
// It reads levels only: the spectrum, eased (BandLevels). No hit, no onset, no PCM.
class BurstScene : public Scene {
public:
    BurstScene(ProgramLoader loader, SceneHost host) : loader_(loader), host_(std::move(host)), particles_(loader_) {}
    ~BurstScene() override;

    const std::string& id() const override { return id_; }
    SceneFamily family() const override { return SceneFamily::Fluid; }
    void init() override;
    bool buildFailed() const override { return !available_; }
    void setParams(const SceneParams& params) override { params_ = params; }
    void resize(int width, int height) override;
    void update(const GeodeSoundFrame& sound, float dt) override;
    void simulate() override;
    void draw(float timeSeconds) override;
    void redrawHeld() override;
    void shedScratch() override;
    void release() override;
    // The bust is still being built or uploaded, and only drawing on brings it in.
    bool owesPicture() const override { return available_ && !modelIn_; }
    void setCamera(const CameraPose* pose) override { camera_ = pose; }
    bool drawsCamera() const override { return true; }
    // Its shaders grade nothing and bend nothing: the composite does both to its picture, as to the flat fluids'.
    bool finishesItself() const override { return false; }

private:
    struct Tier;
    const Tier& tier() const;
    void fail(const std::string& why);
    void takeModel();
    void uploadMesh(const std::vector<burst::BustModel::Vertex>& vertices);
    bool ensureBody();
    void releaseBody();
    void applyTier();
    burst::View view(float aspect) const;
    void drawBody();
    void composite(const burst::PaletteTerms& palette);
    void present(int width, int height);

    std::string id_ = "marble_burst";
    ProgramLoader loader_;
    SceneHost host_;
    SceneParams params_;
    const CameraPose* camera_ = nullptr;
    burst::SurfaceParticles particles_;
    fluid::Formats formats_{};
    int refusedQuality_ = -1;   // the fluidQuality whose state the driver would not give
    OwnedProgram meshProgram_;
    OwnedProgram compositeProgram_;
    GlVertexArray meshVao_;
    GlBuffer meshVbo_;
    GlVertexArray emptyVao_;
    GLsizei meshVertices_ = 0;
    // The bust's own picture and depth, at most the tier's size.
    GlFramebuffer bodyFbo_;
    GlTexture bodyColour_;
    GlTexture bodyDepth_;
    int bodyWidth_ = 0;
    int bodyHeight_ = 0;
    int width_ = 1;
    int height_ = 1;
    burst::View eye_;           // of the bust's picture; the dots are drawn from the same one
    burst::BandLevels levels_;
    float dt_ = 0.0f;
    bool stepped_ = false;      // simulate() ran for the frame draw() is about to show
    bool pending_ = false;      // update() came since the last step
    bool meshUploaded_ = false; // not shown before the births are in too
    bool modelIn_ = false;      // the bust and its births are uploaded
    bool available_ = false;
};

}  // namespace geode::viz
