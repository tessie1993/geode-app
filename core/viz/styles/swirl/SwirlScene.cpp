#include "viz/styles/swirl/SwirlScene.hpp"

#include <algorithm>
#include <array>
#include <cmath>

#include "viz/gl/SceneTarget.hpp"
#include "viz/styles/fluid/FluidChoreography.hpp"
#include "viz/styles/fluid/FluidMath.hpp"
#include "viz/styles/fluid/FluidQuality.hpp"

namespace geode::viz {

namespace {

// What a quality tier buys: its part of the setup's pieces along a side, and the picture's short side.
struct Tier {
    float side;
    int bodyShortSide;
};
constexpr std::array<Tier, fluid::quality::kTierCount> kTiers = {{
    {1.50f, 1200},  // Ultra
    {1.25f, 1080},  // High
    {1.00f, 900},   // Medium
    {0.75f, 720},   // Low
    {0.50f, 540},   // Min
}};

}  // namespace

void SwirlScene::fail(const std::string& why) {
    release();
    if (host_.onShaderError) host_.onShaderError("Chord Swirl unavailable: " + why);
}

void SwirlScene::init() {
    release();
    formats_ = fluid::probeFormats();
    if (!formats_.ok) return fail("this GPU can't render half-float buffers");
    const auto text = loader_.assets.readAsset("particles/" + id_ + ".json");
    std::string error = "no setup";
    const auto setup = text ? swirl::SwirlSetup::read(*text, &error) : std::nullopt;
    if (!setup) return fail(error);
    setup_ = *setup;
    if (!body_.create(&error) || !pieces_.create(&error)) return fail(error);
    applyTier();
    if (!pieces_.available()) return fail("this GPU refused the particle state buffers");
    dt_ = 0.0f;
    available_ = true;
}

void SwirlScene::applyTier() {
    if (params_.fluidQuality == refusedQuality_) return;
    refusedQuality_ = -1;
    const Tier& tier = kTiers[static_cast<size_t>(std::clamp(params_.fluidQuality, 0, fluid::quality::kTierCount - 1))];
    if (pieces_.setSide(static_cast<int>(setup_.look.pieces * tier.side), formats_)) return;
    refusedQuality_ = params_.fluidQuality;
    if (!pieces_.available()) pieces_.setSide(static_cast<int>(setup_.look.pieces * kTiers.back().side), formats_);
}

void SwirlScene::resize(int width, int height) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
}

void SwirlScene::shedScratch() {
    pieces_.shedScratch();
    body_.shed();
    stepped_ = false;
}

swirl::Heard SwirlScene::heard() const {
    swirl::Heard h;
    if (!links_ || links_->properties().size() <= swirl::Flow) return h;
    h.emit = links_->values(swirl::Emit)[0];
    h.seed = static_cast<int>(std::lround(links_->values(swirl::Seed)[0] * setup_.source.seeds));
    h.flow = links_->values(swirl::Flow)[0];
    return h;
}

void SwirlScene::update(const GeodeSoundFrame& sound, float dt) {
    (void) sound;
    const bool exporting = host_.offscreen && host_.offscreen();
    dt_ = (exporting ? fluid::math::frameSimDt(dt) : fluid::math::liveFrameSimDt(dt)) * fluid::Choreography::sceneSpeed(params_.speed);
    pending_ = true;
}

void SwirlScene::simulate() {
    if (!available_) return;
    applyTier();
    if (pending_) pieces_.step(dt_, heard(), setup_);
    pending_ = false;
    drawBody();
    stepped_ = true;
}

// The boxes into a picture of their own with depth, from this frame's pose: solid, so nothing has to be sorted.
void SwirlScene::drawBody() {
    static const CameraPose kStill;
    const CameraPose& c = camera_ ? *camera_ : kStill;
    aspect_ = static_cast<float>(width_) / static_cast<float>(height_);
    const float fit = CameraRig::kBaseFocal * std::max(setup_.look.holdHeight, setup_.look.holdWidth / aspect_) + 0.5f * setup_.field.radius;
    const burst::View eye = burst::View::around(c, 0.0f, 0.0f, std::max(fit * (1.0f - 0.35f * c.dolly), 1.0f), {}, aspect_);
    const Tier& tier = kTiers[static_cast<size_t>(std::clamp(params_.fluidQuality, 0, fluid::quality::kTierCount - 1))];
    if (!body_.ensure(width_, height_, tier.bodyShortSide)) return;
    body_.begin();
    pieces_.show(eye, setup_);
    // The light stands over the eye's left shoulder.
    const auto toLight = [&](size_t i) { return -0.50f * eye.basis[i] + 0.72f * eye.basis[3 + i] - 0.48f * eye.basis[6 + i]; };
    // Fewer pieces are drawn larger, so a tier changes how fine the cloud is, not how full.
    const float fewer = std::pow(setup_.look.pieces / static_cast<float>(std::max(pieces_.side(), 1)), 0.8f);
    if (setup_.show != "field") {
        pieces_.draw(eye, burst::PaletteTerms::of(params_), setup_, std::clamp(params_.particleSize, 0.3f, 2.5f) * fewer, {toLight(0), toLight(1), toLight(2)});
    }
    burst::BodyPicture::end();
}

void SwirlScene::draw(float timeSeconds) {
    (void) timeSeconds;
    if (!available_) return;
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    if (!stepped_) simulate();
    stepped_ = false;
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
    glViewport(port[0], port[1], port[2], port[3]);
    present();
}

void SwirlScene::redrawHeld() {
    if (!available_) return;
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    drawBody();
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
    glViewport(port[0], port[1], port[2], port[3]);
    present();
}

void SwirlScene::present() { body_.composite(burst::PaletteTerms::of(params_), aspect_); }

void SwirlScene::release() {
    pieces_.release();
    body_.release();
    refusedQuality_ = -1;
    stepped_ = false;
    pending_ = false;
    available_ = false;
}

}  // namespace geode::viz
