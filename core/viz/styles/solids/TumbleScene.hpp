#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <memory>
#include <string>
#include <vector>

#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/burst/BandLevels.hpp"
#include "viz/styles/burst/BodyPicture.hpp"
#include "viz/styles/burst/SurfaceParticles.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/styles/solids/SolidWorld.hpp"

namespace geode::viz {

// Crystal Tumble: a dish of dark hexagonal columns full of cut crystals. Each band of the spectrum lifts its own
// columns, which throw what lies on them; the crystals collide, tumble, fall and scatter as solid things do (SolidWorld,
// Jolt Physics), and a hard knock lights them in the colour of the band that threw them. In silence all lies still.
//
// It reads levels only: the spectrum, eased (BandLevels). No hit, no onset, no PCM.
class TumbleScene : public Scene {
public:
    TumbleScene(ProgramLoader loader, SceneHost host) : loader_(loader), host_(std::move(host)), body_(loader_) {}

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
    void setCamera(const CameraPose* pose) override { camera_ = pose; }
    bool drawsCamera() const override { return true; }
    // As Marble Burst: it grades nothing and bends nothing itself, the composite does both to its picture.
    bool finishesItself() const override { return false; }

private:
    struct Tier;
    // As the shaders read it (solid_vert.glsl, locations 2 to 4).
    struct Instance {
        float place[4];
        float turn[4];
        float look[4];
    };
    struct Mesh {
        GLint first = 0;
        GLsizei count = 0;
    };
    static constexpr int kColumnMesh = solids::kForms;

    const Tier& tier() const;
    void fail(const std::string& why);
    void uploadMeshes();
    bool ensureShadow(int side);
    burst::View view(float aspect, float* yaw) const;
    void gather();
    void drawInstances(int mesh, int first, int count) const;
    void drawAll() const;
    void drawBody();
    void present();

    std::string id_ = "crystal_tumble";
    ProgramLoader loader_;
    SceneHost host_;
    SceneParams params_;
    const CameraPose* camera_ = nullptr;
    std::unique_ptr<solids::SolidWorld> world_;
    burst::BandLevels levels_;
    burst::BodyPicture body_;
    OwnedProgram solidProgram_;
    OwnedProgram shadowProgram_;
    GlVertexArray vao_;
    GlBuffer meshes_;
    GlBuffer instances_;
    std::array<Mesh, solids::kForms + 1> mesh_{};
    std::vector<Instance> placed_;                       // the columns, then the pieces by form
    std::array<int, solids::kForms + 1> piecesOf_{};     // where each form's pieces begin in placed_, and their end
    GlFramebuffer shadowFbo_;
    GlTexture shadow_;
    int shadowSide_ = 0;
    int width_ = 1;
    int height_ = 1;
    float aspect_ = 1.0f;
    float dt_ = 0.0f;
    bool stepped_ = false;
    bool pending_ = false;
    bool available_ = false;
};

}  // namespace geode::viz
