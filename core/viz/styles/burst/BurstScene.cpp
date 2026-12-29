#include "viz/styles/burst/BurstScene.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>

#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/SceneTarget.hpp"
#include "viz/styles/fluid/FluidChoreography.hpp"
#include "viz/styles/fluid/FluidMath.hpp"
#include "viz/styles/fluid/FluidQuality.hpp"
#include "viz/styles/shared/SceneCommon.hpp"

namespace geode::viz {

namespace {

constexpr int kRefSide = 160;           // the population the look was tuned at (Medium)
constexpr float kReach = 0.42f;         // how far a spike stands out, world units (the head is 0.6 across)
// What the frame must hold round the middle of the bust, world units: the bust, its spikes and room for the clouds.
constexpr float kHoldX = 0.80f;
constexpr float kHoldY = 1.10f;
constexpr float kFront = 0.35f;         // the bust's near side stands this much closer than its middle
constexpr float kTurnPerUnit = kTwoPi / 1024.0f * 16.0f;  // whole turns over the travel's wrap (lib_camera's CAM_SPIN_UNIT)
constexpr float kSwing = 0.70f;         // radians the eye goes round to either side

}  // namespace

// What a quality tier buys: how many dots, and how fine the bust is drawn (its picture's short side, at most the
// screen's). The picture and its depth take 8 bytes a pixel, the dots 64 bytes each over both states.
struct BurstScene::Tier {
    int side;
    int bodyShortSide;
};

const BurstScene::Tier& BurstScene::tier() const {
    static constexpr std::array<Tier, fluid::quality::kTierCount> kTiers = {{
        {256, 1200},  // Ultra: 65k
        {220, 1080},  // High: 48k
        {160, 900},   // Medium: 26k
        {112, 720},   // Low: 13k
        {80, 540},    // Min: 6k
    }};
    return kTiers[static_cast<size_t>(std::clamp(params_.fluidQuality, 0, fluid::quality::kTierCount - 1))];
}

void BurstScene::fail(const std::string& why) {
    release();
    if (host_.onShaderError) host_.onShaderError("Marble Burst unavailable: " + why);
}

// The app may drop its assets once no renderer uses them, and a renderer outlives its scenes.
BurstScene::~BurstScene() {
    release();
    burst::BustModel::finishReading();
}

void BurstScene::init() {
    release();
    formats_ = fluid::probeFormats();
    if (!formats_.ok) {
        fail("this GPU can't render half-float buffers");
        return;
    }
    // The asset is read on that thread too; the destructor waits until it has been.
    burst::BustModel::start([assets = loader_.assets] { return assets.readAsset("shaders/world_shapes.bin"); });
    std::string error;
    meshProgram_.reset(loader_.build("burst_mesh_vert.glsl", "burst_mesh_frag.glsl", &error));
    if (meshProgram_.program() != 0) {
        compositeProgram_.reset(loader_.build("burst_composite_vert.glsl", "burst_composite_frag.glsl", &error));
    }
    if (compositeProgram_.program() == 0 || !particles_.create(&error)) {
        fail(error);
        return;
    }
    emptyVao_.reset(gl_gen::vertexArray());
    meshVao_.reset(gl_gen::vertexArray());
    meshVbo_.reset(gl_gen::buffer());
    applyTier();
    if (!particles_.available()) {
        fail("this GPU refused the particle state buffers");
        return;
    }
    levels_.reset();
    dt_ = 0.0f;
    available_ = true;
}

// The bust, once it is built. A live frame never waits for it and draws the background alone until then; it uploads the
// mesh (under a megabyte) in one frame and shows it in the next, with the births. An export's frames may not depend
// on how fast a thread was, so its first one waits and has it all.
void BurstScene::takeModel() {
    if (modelIn_) return;
    const bool exporting = host_.offscreen && host_.offscreen();
    const burst::BustModel* model = exporting ? &burst::BustModel::wait() : burst::BustModel::ready();
    if (!model) return;
    if (!meshUploaded_) {
        uploadMesh(model->vertices);
        meshUploaded_ = true;
        if (!exporting) return;
    }
    particles_.setSurface(model->dots);
    meshVertices_ = static_cast<GLsizei>(model->vertices.size());
    modelIn_ = true;
}

void BurstScene::uploadMesh(const std::vector<burst::BustModel::Vertex>& vertices) {
    using MeshVertex = burst::BustModel::Vertex;
    glBindVertexArray(meshVao_.get());
    glBindBuffer(GL_ARRAY_BUFFER, meshVbo_.get());
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(vertices.size() * sizeof(MeshVertex)), vertices.data(), GL_STATIC_DRAW);
    const auto attribute = [](GLuint at, GLint size, GLenum type, GLboolean normalized, size_t offset) {
        glEnableVertexAttribArray(at);
        glVertexAttribPointer(at, size, type, normalized, sizeof(MeshVertex), reinterpret_cast<const void*>(offset));
    };
    attribute(0, 3, GL_FLOAT, GL_FALSE, offsetof(MeshVertex, pos));
    attribute(1, 4, GL_SHORT, GL_TRUE, offsetof(MeshVertex, normal));
    attribute(2, 4, GL_UNSIGNED_BYTE, GL_TRUE, offsetof(MeshVertex, region));
    attribute(3, 4, GL_UNSIGNED_BYTE, GL_TRUE, offsetof(MeshVertex, tone));
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

void BurstScene::applyTier() {
    if (params_.fluidQuality == refusedQuality_) return;
    refusedQuality_ = -1;
    if (particles_.setSide(tier().side, formats_)) return;
    // Refused: not asked for again every frame. The dots there were stay, or the smallest population rather than none.
    refusedQuality_ = params_.fluidQuality;
    if (!particles_.available()) particles_.setSide(80, formats_);
}

void BurstScene::resize(int width, int height) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
}

// The bust's picture is drawn whole every time, so it can go too.
void BurstScene::shedScratch() {
    particles_.shedScratch();
    releaseBody();
    stepped_ = false;
}

void BurstScene::releaseBody() {
    bodyFbo_.reset();
    bodyColour_.reset();
    bodyDepth_.reset();
    bodyWidth_ = 0;
    bodyHeight_ = 0;
}

bool BurstScene::ensureBody() {
    const float shortSide = static_cast<float>(std::min(width_, height_));
    const float scale = std::min(static_cast<float>(tier().bodyShortSide) / shortSide, 1.0f);
    const int w = std::max(static_cast<int>(std::lround(static_cast<float>(width_) * scale)), 1);
    const int h = std::max(static_cast<int>(std::lround(static_cast<float>(height_) * scale)), 1);
    if (bodyFbo_ && w == bodyWidth_ && h == bodyHeight_) return true;
    releaseBody();
    const auto texture = [&](GlTexture& tex, GLint internal, GLenum format, GLenum type, GLint filter) {
        tex.reset(gl_gen::texture());
        glBindTexture(GL_TEXTURE_2D, tex.get());
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glTexImage2D(GL_TEXTURE_2D, 0, internal, w, h, 0, format, type, nullptr);
    };
    glActiveTexture(GL_TEXTURE0);
    texture(bodyColour_, GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE, GL_LINEAR);
    texture(bodyDepth_, GL_DEPTH_COMPONENT24, GL_DEPTH_COMPONENT, GL_UNSIGNED_INT, GL_NEAREST);
    glBindTexture(GL_TEXTURE_2D, 0);
    bodyFbo_.reset(gl_gen::framebuffer());
    glBindFramebuffer(GL_FRAMEBUFFER, bodyFbo_.get());
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, bodyColour_.get(), 0);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, bodyDepth_.get(), 0);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        releaseBody();
        return false;
    }
    bodyWidth_ = w;
    bodyHeight_ = h;
    return true;
}

void BurstScene::update(const GeodeSoundFrame& sound, float dt) {
    const bool exporting = host_.offscreen && host_.offscreen();
    const float real = exporting ? fluid::math::frameSimDt(dt) : fluid::math::liveFrameSimDt(dt);
    levels_.update(sound, safeAudioDrive(params_.audioDrive), real);
    dt_ = real * fluid::Choreography::sceneSpeed(params_.speed);
    pending_ = true;
}

// lib_camera's camAround() on the CPU: the eye behind the rig's forward way, looking at the middle, going round it
// with the rig's travel. That turn swings to either side of the face instead of going right round: a whole one showed
// the back of a head for half the song. The rig's own way still counts, so the Orbit camera path goes all round it.
// The distance fits the bust and its clouds into the frame's short side.
burst::View BurstScene::view(float aspect) const {
    static const CameraPose kStill;
    const CameraPose& c = camera_ ? *camera_ : kStill;
    const float a = kSwing * std::sin(c.travel * kTurnPerUnit);
    const float ca = std::cos(a), sa = std::sin(a);
    const auto turn = [&](const std::array<float, 3>& v) { return burst::Vec3{ca * v[0] + sa * v[2], v[1], -sa * v[0] + ca * v[2]}; };
    const burst::Vec3 right = turn(c.right), up = turn(c.up), fwd = turn(c.fwd);
    // Fitted at the rig's own focal length, so Field of view still opens and closes the picture.
    const float fit = CameraRig::kBaseFocal * std::max(kHoldY, kHoldX / aspect) + kFront;
    const float radius = std::max(fit * (1.0f - 0.35f * c.dolly), 1.0f);

    burst::View v;
    v.aspect = aspect;
    v.focal = c.focal;
    for (size_t i = 0; i < 3; ++i) {
        v.eye[i] = -fwd[i] * radius;
        v.basis[i] = right[i];
        v.basis[3 + i] = up[i];
        v.basis[6 + i] = fwd[i];
    }
    constexpr float n = burst::View::kNear, f = burst::View::kFar;
    v.clip[0] = c.focal / aspect;
    v.clip[5] = c.focal;
    v.clip[10] = (f + n) / (f - n);
    v.clip[11] = 1.0f;
    v.clip[14] = -2.0f * f * n / (f - n);
    return v;
}

// The bust alone into its own picture and depth, from this frame's pose. Leaves its framebuffer bound.
void BurstScene::drawBody() {
    eye_ = view(static_cast<float>(width_) / static_cast<float>(height_));
    if (!ensureBody()) return;
    const auto palette = burst::PaletteTerms::of(params_, host_.paletteRamp ? host_.paletteRamp() : 0);
    glBindFramebuffer(GL_FRAMEBUFFER, bodyFbo_.get());
    glViewport(0, 0, bodyWidth_, bodyHeight_);
    glDisable(GL_BLEND);
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_LESS);
    glDepthMask(GL_TRUE);
    glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
    glClearDepthf(1.0f);
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
    glUseProgram(meshProgram_.program());
    eye_.upload(meshProgram_);
    // Its few colours are the same all over the bust, so they are worked out here: the key light's, then the bands'.
    std::array<float, 3 * (1 + burst::kBands)> tones{};
    for (size_t i = 0; i * 3 < tones.size(); ++i) {
        const colour::Rgb c = palette.at(i == 0 ? 0.08f : 0.52f + 0.022f * static_cast<float>(i - 1));
        tones[3 * i] = c.r;
        tones[3 * i + 1] = c.g;
        tones[3 * i + 2] = c.b;
    }
    glUniform3fv(meshProgram_.loc("uTones"), 1 + burst::kBands, tones.data());
    meshProgram_.set1f(Uniform::uPalLutMix, palette.ramp != 0 ? 1.0f : 0.0f);
    meshProgram_.set1i(Uniform::uPalLut, 1);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, palette.ramp);
    glUniform1fv(meshProgram_.loc("uLevels"), burst::kBands, levels_.now().data());
    glUniform1f(meshProgram_.loc("uReach"), kReach);
    meshProgram_.set1f(Uniform::uGlow, particle_look::glow(params_.bloom));
    glBindVertexArray(meshVao_.get());
    glDrawArrays(GL_TRIANGLES, 0, meshVertices_);
    glBindVertexArray(0);
    glDisable(GL_DEPTH_TEST);
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
}

void BurstScene::composite(const burst::PaletteTerms& palette) {
    glDisable(GL_BLEND);
    glUseProgram(compositeProgram_.program());
    palette.upload(compositeProgram_, 1);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, bodyColour_.get());
    compositeProgram_.set1i(Uniform::uTex, 0);
    compositeProgram_.set2f(Uniform::uTexel, 1.0f / static_cast<float>(bodyWidth_), 1.0f / static_cast<float>(bodyHeight_));
    compositeProgram_.set1f(Uniform::uAspect, eye_.aspect);
    glBindVertexArray(emptyVao_.get());
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
}

void BurstScene::simulate() {
    if (!available_) return;
    applyTier();
    takeModel();
    if (pending_) {
        burst::SurfaceParticles::Motion m;
        m.reach = kReach;
        m.life = params_.fluidParticleLife;
        // 0.5, the control's default, brakes a dot to half its speed in about a quarter of a second.
        m.drag = 0.6f + 4.2f * std::clamp(params_.fluidParticleDrag, 0.0f, 1.0f);
        m.stir = 0.28f + 0.45f * std::clamp(params_.turbulence, 0.0f, 1.5f);
        particles_.step(dt_, levels_.now(), m);
        pending_ = false;
    }
    drawBody();
    stepped_ = true;
}

void BurstScene::draw(float timeSeconds) {
    (void) timeSeconds;
    if (!available_) return;
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    if (!stepped_) simulate();
    stepped_ = false;
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
    glViewport(port[0], port[1], port[2], port[3]);
    present(port[2], port[3]);
}

// The held bust and dots from the new pose: nothing steps.
void BurstScene::redrawHeld() {
    if (!available_) return;
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    drawBody();
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
    glViewport(port[0], port[1], port[2], port[3]);
    present(port[2], port[3]);
}

// The bust's picture and the dots into the target bound.
void BurstScene::present(int width, int height) {
    const auto palette = burst::PaletteTerms::of(params_, host_.paletteRamp ? host_.paletteRamp() : 0);
    if (bodyFbo_) composite(palette);

    burst::SurfaceParticles::Look look;
    // Fewer dots are drawn larger and brighter, so a tier changes how fine the clouds are, not how bright.
    const float fewer = std::pow(static_cast<float>(kRefSide) / static_cast<float>(std::max(particles_.side(), 1)), 0.8f);
    look.size = 0.0050f * std::clamp(params_.particleSize, 0.3f, 2.5f) * fewer;
    look.maxRadiusPx = 0.03f * static_cast<float>(std::min(width, height));
    look.shape = static_cast<float>(params_.particleShape);
    look.glow = particle_look::glow(params_.bloom);
    particles_.draw(eye_, palette, look, {bodyDepth_.get()}, width, height);
}

void BurstScene::release() {
    particles_.release();
    releaseBody();
    meshProgram_.release();
    compositeProgram_.release();
    meshVbo_.reset();
    meshVao_.reset();
    emptyVao_.reset();
    meshVertices_ = 0;
    meshUploaded_ = false;
    modelIn_ = false;
    refusedQuality_ = -1;
    stepped_ = false;
    pending_ = false;
    available_ = false;
}

}  // namespace geode::viz
