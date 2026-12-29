#pragma once
#include <memory>
#include <string>

#include "viz/gl/ProgramLoader.hpp"
#include "viz/nodes/StyleLinks.hpp"
#include "viz/styles/burst/BodyPicture.hpp"
#include "viz/styles/burst/SurfaceParticles.hpp"
#include "viz/styles/shared/Scene.hpp"
#include "viz/styles/swirl/SwirlParticles.hpp"
#include "viz/styles/swirl/SwirlProperties.hpp"
#include "viz/styles/swirl/SwirlSetup.hpp"

namespace geode::viz {

// Chord Swirl, a trial: the setup of a Houdini tutorial on particles that follow music, built from this app's own parts.
// Each chord opens a gate, small boxes leave a ball from another place each time, and a swirl round a slowly changing
// ball takes them along, faster the louder the music. No sound turns the view.
//
// It hears nothing by itself. Its links (sound_nodes/styles/chord_swirl.json) say which sound moves its three properties,
// its setup (particles/chord_swirl.json) says all the rest.
class SwirlScene : public Scene {
public:
    SwirlScene(ProgramLoader loader, SceneHost host) : loader_(loader), host_(std::move(host)), pieces_(loader_), body_(loader_) {}

    const std::string& id() const override { return id_; }
    SceneFamily family() const override { return SceneFamily::Fluid; }
    void init() override;
    bool buildFailed() const override { return !available_; }
    void setParams(const SceneParams& params) override { params_ = params; }
    void setLinks(std::shared_ptr<const nodes::StyleLinks> links) override { links_ = std::move(links); }
    void resize(int width, int height) override;
    void update(const GeodeSoundFrame& sound, float dt) override;
    void simulate() override;
    void draw(float timeSeconds) override;
    void redrawHeld() override;
    void shedScratch() override;
    void release() override;
    void setCamera(const CameraPose* pose) override { camera_ = pose; }
    bool drawsCamera() const override { return true; }
    bool finishesItself() const override { return false; }

private:
    void fail(const std::string& why);
    void applyTier();
    swirl::Heard heard() const;
    void drawBody();
    void present();

    std::string id_ = swirl::kStyleId;
    ProgramLoader loader_;
    SceneHost host_;
    SceneParams params_;
    const CameraPose* camera_ = nullptr;
    std::shared_ptr<const nodes::StyleLinks> links_;
    swirl::SwirlSetup setup_;
    swirl::SwirlParticles pieces_;
    burst::BodyPicture body_;
    fluid::Formats formats_{};
    int refusedQuality_ = -1;
    int width_ = 1;
    int height_ = 1;
    float aspect_ = 1.0f;
    float dt_ = 0.0f;
    bool stepped_ = false;
    bool pending_ = false;
    bool available_ = false;
};

}  // namespace geode::viz
