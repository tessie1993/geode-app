#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <memory>
#include <string>
#include <vector>

#include "viz/modulation/SpeedClock.hpp"
#include "viz/params/Params.hpp"
#include "viz/sparks/SceneLayer.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/LiveBuild.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/glsl/SoundUniforms.hpp"
#include "viz/gl/Texture.hpp"
#include "viz/styles/shader/PoolMath.hpp"
#include "viz/styles/shader/SceneTerms.hpp"
#include "viz/styles/shader/MorphDriver.hpp"

namespace geode::viz {

// One fragment style on the fullscreen triangle, fed the shared uniform block.
class ShaderScene : public Scene {
public:
    ShaderScene(std::string id, std::string vertexSrc, std::string fragmentSrc, ProgramBinaryCache* cache, SceneHost host);
    ~ShaderScene() override;

    const std::string& id() const override { return id_; }
    SceneFamily family() const override { return SceneFamily::Shader; }
    void init() override;
    // The style's program, which draw() would otherwise compile on the first frame.
    void prepare() override {
        buildIfWanted();
        if (layer_) layer_->prepare();
    }
    bool buildFailed() const override { return program_ == 0; }
    void setParams(const SceneParams& params) override { params_ = params; }
    void resize(int width, int height) override;
    void update(const GeodeSoundFrame& features, float dt) override;
    void setClockStep(float step) override { clockStep_ = step; }
    void draw(float timeSeconds) override;
    void release() override;
    void shedScratch() override {
        if (layer_) layer_->shed();
    }

    void setLinks(std::shared_ptr<const nodes::StyleLinks> links) override;
    void setTouchField(const TouchField* field) override { touchField_ = field; }
    void setCamera(const CameraPose* pose) override { camera_ = pose; }
    bool drawsCamera() const override { return drawsCamera_; }
    // Morph World's baked assets (WorldAssets: world_shapes.bin, world_textures.bin), uploaded on the
    // GL thread at the first draw. The shapes also go to the CPU port, process-wide.
    void setWorldAssets(const std::string& shapes, const std::string& maps);
    // What is drawn into this style's scene, for one whose source hands its distances over (SparkLayer::wantedBy).
    // Before init().
    void setLayer(std::unique_ptr<SceneLayer> layer) { layer_ = std::move(layer); }

    // A simulation's field, for a ShaderScene that draws a simulation's present (core/viz/styles/life/FieldPresent)
    // rather than a style: the field texture as uField on unit 4 (units 1 and 3 are the flow and
    // the sound), its size in texels, and the numbers lib_field3d reads beside the shared block. The present keeps it
    // alive while this scene draws; null (the default) uploads nothing.
    static constexpr int kFieldLooks = 5;
    struct Field {
        GLuint texture = 0;
        std::array<float, 2> size{};
        std::array<float, 4> geom{};
        std::array<float, 4> shape{};
        std::array<float, 4 * kFieldLooks> look{};
    };
    void setField(const Field* field) { field_ = field; }

private:
    static constexpr float kTwoPi = 6.2831853f;

    void buildIfWanted();
    void uploadParams();
    void uploadMotion();
    void uploadTouch();
    void uploadCamera();
    void uploadWorld();
    void uploadPool();
    void uploadField();
    void uploadShapes();
    void uploadLinks();
    pool::Controls poolControls() const;
    void specializeWorld();
    void dropWorldVariant();
    void set1f(Uniform id, float value);
    float marchSteps(float detail);

    std::string id_;
    std::string vertexSrc_;
    std::string fragmentSrc_;
    ProgramBinaryCache* cache_;
    SceneHost host_;

    GLuint program_ = 0;
    UniformCache uniforms_;
    GLuint vao_ = 0;
    int width_ = 1;
    int height_ = 1;

    // This context has not been asked for the program yet.
    bool buildWanted_ = true;

    SceneParams params_;
    float rotationAngle_ = 0.0f;
    // The scene clock's step for this frame (Scene::setClockStep; the renderer sets it before every update).
    float clockStep_ = 0.0f;
    double shaderTime_ = 0.0;  // double: a float clock stalls at a slow Speed late in a session
    // The sound engine's bass, mid and treble clocks at Speed's rate (uSoundTimeSped,
    // viz/modulation/SpeedClock.hpp), beside uTime: integrated,
    // never clock * uSpeed, so moving Speed changes how fast they run, not where they are.
    std::array<speedclock::Follower, 3> soundTimeSped_{};
    // uFlowPhase and uFlowTime: the steady travel clocks (viz/modulation/SpeedClock.hpp), reset with the scene.
    speedclock::FlowClock flow_;
    speedclock::DriftClock drift_{shader::kDriftPeriod};

    std::shared_ptr<const nodes::StyleLinks> links_;
    std::vector<std::string> linkUniforms_;  // by place in its properties
    const TouchField* touchField_ = nullptr;
    const CameraPose* camera_ = nullptr;
    // The frame update() was given (the renderer's, with this scene's band trims) and this scene's own
    // held events from it, uploaded in draw().
    SoundUniforms sound_;
    // True when the compiled program reads uCamBasis (lib_camera): the style
    // marches the rig's pose itself and the composite leaves it alone.
    bool drawsCamera_ = false;
    std::array<float, TouchField::kPointStride> touchAnchor_{};
    std::array<float, TouchField::kMaxPoints * TouchField::kPointStride> touchPoints_{};

    // Morph World (shaders/morph_world_frag, lib_world): the World Genome's driver, built only for that
    // style. Stepped in update() from the sound and the controls, moved along by the camera in draw().
    std::unique_ptr<world::MorphDriver> world_;
    float worldDt_ = 0.0f;
    std::string worldShapes_;
    std::string worldMaps_;
    GLuint worldShapesTex_ = 0;
    GLuint worldMapsTex_ = 0;
    bool worldSeeded_ = false;
    // The lib_world parts (MorphDriver::parts) the program in program_ was built with; 0 while it is
    // the stock source, which has every part.
    uint32_t worldParts_ = 0;
    // The every-part stock program, kept while a variant draws: a retarget that needs parts the variant lacks
    // draws it again until the next variant is built, which a live scene never does on the frame (worldBuild_).
    GLuint stockProgram_ = 0;
    UniformCache stockUniforms_;
    LiveBuild worldBuild_;
    // The parts worldBuild_ is building (0: none).
    uint32_t worldAsked_ = 0;

    // Pool (shaders/pool_frag): the surface's waves, rings and wakes, built only for that style.
    std::unique_ptr<pool::Pool> pool_;
    std::unique_ptr<SceneLayer> layer_;
    const Field* field_ = nullptr;

    float stepsDetail_ = -1.0f;
    float stepsBudget_ = 0.0f;
};

}  // namespace geode::viz
