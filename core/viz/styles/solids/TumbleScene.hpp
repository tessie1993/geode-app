#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <memory>
#include <string>
#include <vector>

#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/burst/BodyPicture.hpp"
#include "viz/styles/burst/SurfaceParticles.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/styles/solids/SolidWorld.hpp"
#include "viz/styles/solids/TumbleLinks.hpp"

namespace geode::viz {

// Crystal Tumble: a dish of dark hexagonal columns full of cut crystals, in front of a streaming marble of colour.
//
// The columns stand on the spectrum, low in the middle and high at the rim, and throw what lies on them (SolidWorld, Jolt
// Physics). What they heard in the last two seconds runs down their sides and outward through the marble; the crystals
// bend, split and mirror it, and leave light behind them. How they weigh, lean and crowd, how the marble streams, bends
// and folds, and how smooth or sharp the glass is are its properties (TumbleLinks): which sound moves which stands in its
// sound graph and not here. In silence all lies still.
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
    void setLinks(std::shared_ptr<const nodes::StyleLinks> links) override { links_ = std::move(links); }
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
    bool ensureDream(int side);
    bool ensureEcho();
    void dropEcho();
    float moved(solids::Moved which) const;
    void hearColumns();
    void remember(float dt);
    void uploadPast();
    void uploadField(UniformCache& to, const burst::PaletteTerms& palette) const;
    void beginScreen() const;
    void drawDream(const burst::PaletteTerms& palette);
    void stepEcho();
    void followCamera();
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
    std::shared_ptr<const nodes::StyleLinks> links_;
    solids::Heights heights_{};
    burst::BodyPicture body_;
    OwnedProgram solidProgram_;
    OwnedProgram shadowProgram_;
    OwnedProgram dreamProgram_;
    OwnedProgram echoProgram_;
    OwnedProgram compositeProgram_;
    GlVertexArray emptyVao_;
    GlVertexArray vao_;
    GlBuffer meshes_;
    GlBuffer instances_;
    std::array<Mesh, solids::kForms + 1> mesh_{};
    std::vector<Instance> placed_;                       // the columns, then the pieces by form
    std::array<int, solids::kForms + 1> piecesOf_{};     // where each form's pieces begin in placed_, and their end
    GlFramebuffer shadowFbo_;
    GlTexture shadow_;
    int shadowSide_ = 0;
    // The last two seconds of the columns, kPastRows rows of 1/60 s going round.
    static constexpr int kPastRows = 128;
    static constexpr int kPastWide = 64;
    std::array<std::array<unsigned char, kPastWide>, kPastRows> pastRows_{};
    int pastRow_ = 0;            // the newest
    int pastNew_ = kPastRows;    // rows the texture does not have yet
    float pastPart_ = 0.0f;      // of a row since the newest
    GlTexture past_;
    burst::Vec3 fieldAt_{};      // how far in the marble the eye is
    float flow_ = 0.0f;
    GlFramebuffer dreamFbo_;     // the colour field in every direction
    GlTexture dream_;
    int dreamSide_ = 0;
    std::array<GlFramebuffer, 2> echoFbo_;   // the light left behind, half the body picture's size
    std::array<GlTexture, 2> echo_;
    int echoAt_ = 0;             // the one that holds the last picture
    int echoWidth_ = 0;
    int echoHeight_ = 0;
    burst::View eye_;            // of the body picture
    float travel_ = 0.0f;        // the rig's at the last step
    float cutAway_ = 0.0f;       // what its cuts have jumped, taken off again
    int width_ = 1;
    int height_ = 1;
    float aspect_ = 1.0f;
    float dt_ = 0.0f;
    float heard_ = 0.0f;         // the music's own time since the last step: Speed does not change it
    bool stepped_ = false;
    bool pending_ = false;
    bool available_ = false;
};

}  // namespace geode::viz
