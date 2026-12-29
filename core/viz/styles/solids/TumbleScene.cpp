#include "viz/styles/solids/TumbleScene.hpp"

#include <algorithm>
#include <cmath>
#include <cstddef>

#include "viz/gl/SceneTarget.hpp"
#include "viz/styles/fluid/FluidChoreography.hpp"
#include "viz/styles/fluid/FluidMath.hpp"
#include "viz/styles/fluid/FluidQuality.hpp"
#include "viz/styles/shared/SceneCommon.hpp"

namespace geode::viz {

namespace {

using solids::Form;

constexpr float kHoldX = 1.16f;     // the dish with a little room, from its middle to either side
constexpr float kHoldY = 1.05f;
constexpr float kPitch = 0.50f;     // radians the eye looks down into the dish
constexpr float kTurnPerUnit = kTwoPi / 1024.0f * 9.0f;   // whole turns over the travel's wrap (lib_camera's CAM_SPIN_UNIT)
constexpr float kShadowReach = 1.55f;                     // what the shadow picture holds round the dish's middle
constexpr float kShadowDeep = 2.6f;
constexpr burst::Vec3 kShadowMiddle{0.0f, 0.55f, 0.0f};

// Particle shape's sprites, as solids: Dot is the mix the style was made with.
int formOf(int particleShape) {
    static constexpr std::array<int, 7> kForms = {
        solids::kMix,                          // Dot
        static_cast<int>(Form::Plate),         // Ring
        static_cast<int>(Form::Gem),           // Star
        static_cast<int>(Form::Cube),          // Square
        static_cast<int>(Form::Splinter),      // Spark
        static_cast<int>(Form::Crystal),       // Hex
        static_cast<int>(Form::Ball),          // Bubble
    };
    return kForms[static_cast<size_t>(std::clamp(particleShape, 0, 6))];
}

}  // namespace

// What a quality tier buys: pieces for the processor, picture and shadow for the GPU.
struct TumbleScene::Tier {
    int pieces;
    int bodyShortSide;
    int shadowSide;
};

const TumbleScene::Tier& TumbleScene::tier() const {
    static constexpr std::array<Tier, fluid::quality::kTierCount> kTiers = {{
        {560, 1200, 1536},  // Ultra
        {460, 1080, 1024},  // High
        {360, 900, 1024},   // Medium
        {240, 720, 768},    // Low
        {150, 540, 512},    // Min
    }};
    return kTiers[static_cast<size_t>(std::clamp(params_.fluidQuality, 0, fluid::quality::kTierCount - 1))];
}

void TumbleScene::fail(const std::string& why) {
    release();
    if (host_.onShaderError) host_.onShaderError("Crystal Tumble unavailable: " + why);
}

void TumbleScene::init() {
    release();
    std::string error;
    solidProgram_.reset(loader_.build("solid_vert.glsl", "solid_frag.glsl", &error));
    if (solidProgram_.program() != 0) shadowProgram_.reset(loader_.build("solid_shadow_vert.glsl", "solid_shadow_frag.glsl", &error));
    if (shadowProgram_.program() == 0 || !body_.create(&error)) {
        fail(error);
        return;
    }
    uploadMeshes();
    world_ = std::make_unique<solids::SolidWorld>(tier().pieces);
    levels_.reset();
    dt_ = 0.0f;
    available_ = true;
}

void TumbleScene::uploadMeshes() {
    std::vector<solids::Corner> all;
    for (int i = 0; i <= solids::kForms; ++i) {
        const std::vector<solids::Corner> one = i == kColumnMesh ? solids::SolidWorld::columnMesh() : solids::SolidWorld::formMesh(static_cast<Form>(i));
        mesh_[static_cast<size_t>(i)] = {static_cast<GLint>(all.size()), static_cast<GLsizei>(one.size())};
        all.insert(all.end(), one.begin(), one.end());
    }
    // solid_vert's aPos carries the rim in its w: position, rim, normal.
    struct Packed {
        float pos[4];
        float normal[3];
    };
    std::vector<Packed> packed;
    packed.reserve(all.size());
    for (const solids::Corner& c : all) packed.push_back({{c.pos[0], c.pos[1], c.pos[2], c.rim}, {c.normal[0], c.normal[1], c.normal[2]}});

    vao_.reset(gl_gen::vertexArray());
    meshes_.reset(gl_gen::buffer());
    instances_.reset(gl_gen::buffer());
    glBindVertexArray(vao_.get());
    glBindBuffer(GL_ARRAY_BUFFER, meshes_.get());
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(packed.size() * sizeof(Packed)), packed.data(), GL_STATIC_DRAW);
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 4, GL_FLOAT, GL_FALSE, sizeof(Packed), reinterpret_cast<const void*>(offsetof(Packed, pos)));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, sizeof(Packed), reinterpret_cast<const void*>(offsetof(Packed, normal)));
    for (GLuint at = 2; at <= 4; ++at) {
        glEnableVertexAttribArray(at);
        glVertexAttribDivisor(at, 1);
    }
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

bool TumbleScene::ensureShadow(int side) {
    if (shadowFbo_ && shadowSide_ == side) return true;
    shadow_.reset(gl_gen::texture());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, shadow_.get());
    // Compared in the sampler, so one read is four texels softened.
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_MODE, GL_COMPARE_REF_TO_TEXTURE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_FUNC, GL_LEQUAL);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT24, side, side, 0, GL_DEPTH_COMPONENT, GL_UNSIGNED_INT, nullptr);
    glBindTexture(GL_TEXTURE_2D, 0);
    shadowFbo_.reset(gl_gen::framebuffer());
    glBindFramebuffer(GL_FRAMEBUFFER, shadowFbo_.get());
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, shadow_.get(), 0);
    const GLenum none = GL_NONE;
    glDrawBuffers(1, &none);
    glReadBuffer(GL_NONE);
    shadowSide_ = side;
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE) return true;
    // No memory for it now: the pieces are drawn without shadows until there is.
    shadowFbo_.reset();
    shadow_.reset();
    shadowSide_ = 0;
    return false;
}

void TumbleScene::resize(int width, int height) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
}

// Both pictures are drawn whole every time.
void TumbleScene::shedScratch() {
    body_.shed();
    shadowFbo_.reset();
    shadow_.reset();
    shadowSide_ = 0;
    stepped_ = false;
}

void TumbleScene::update(const GeodeSoundFrame& sound, float dt) {
    const bool exporting = host_.offscreen && host_.offscreen();
    const float real = exporting ? fluid::math::frameSimDt(dt) : fluid::math::liveFrameSimDt(dt);
    levels_.update(sound, safeAudioDrive(params_.audioDrive), real);
    dt_ = real * fluid::Choreography::sceneSpeed(params_.speed);
    pending_ = true;
}

// The eye goes slowly all round the dish with the rig's travel. On an upright screen the dish lies low, and what is
// thrown has the height over it.
burst::View TumbleScene::view(float aspect, float* yaw) const {
    static const CameraPose kStill;
    const CameraPose& c = camera_ ? *camera_ : kStill;
    const float tall = std::max(kHoldY, kHoldX / aspect);
    const float fit = CameraRig::kBaseFocal * tall + 0.55f;
    const float radius = std::max(fit * (1.0f - 0.35f * c.dolly), 1.4f);
    *yaw = c.travel * kTurnPerUnit;
    return burst::View::around(c, *yaw, kPitch, radius, {0.0f, 0.12f + 0.24f * tall, 0.0f}, aspect);
}

// Where everything stands now, in the order it is drawn.
void TumbleScene::gather() {
    const auto palette = burst::PaletteTerms::of(params_);
    std::array<colour::Rgb, solids::kBands> tones{};
    for (size_t b = 0; b < tones.size(); ++b) tones[b] = palette.at(0.10f + 0.80f * static_cast<float>(b) / static_cast<float>(tones.size()));
    placed_.clear();
    const auto put = [&](const solids::Placed& p) {
        const float t = std::clamp(p.tone, 0.0f, static_cast<float>(solids::kBands - 1));
        const auto low = static_cast<size_t>(t);
        const size_t high = std::min(low + 1, tones.size() - 1);
        const float k = t - static_cast<float>(low);
        const auto mixed = [&](float a, float b) { return (a + (b - a) * k) * p.shade; };
        placed_.push_back({{p.pos[0], p.pos[1], p.pos[2], p.size},
                           {p.turn[0], p.turn[1], p.turn[2], p.turn[3]},
                           {mixed(tones[low].r, tones[high].r), mixed(tones[low].g, tones[high].g), mixed(tones[low].b, tones[high].b), p.heat}});
    };
    for (const solids::Placed& c : world_->columns()) put(c);
    std::array<int, solids::kForms> of{};
    for (const solids::Placed& p : world_->pieces()) {
        put(p);
        ++of[static_cast<size_t>(p.form)];
    }
    piecesOf_[0] = solids::SolidWorld::kColumns;
    for (size_t i = 0; i < of.size(); ++i) piecesOf_[i + 1] = piecesOf_[i] + of[i];
    glBindBuffer(GL_ARRAY_BUFFER, instances_.get());
    // A new store each frame: the GPU may still read the last one.
    glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(placed_.size() * sizeof(Instance)), placed_.data(), GL_STREAM_DRAW);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

void TumbleScene::drawInstances(int mesh, int first, int count) const {
    if (count <= 0) return;
    for (GLuint i = 0; i < 3; ++i) {
        const size_t offset = static_cast<size_t>(first) * sizeof(Instance) + i * 4 * sizeof(float);
        glVertexAttribPointer(2 + i, 4, GL_FLOAT, GL_FALSE, sizeof(Instance), reinterpret_cast<const void*>(offset));
    }
    const Mesh& m = mesh_[static_cast<size_t>(mesh)];
    glDrawArraysInstanced(GL_TRIANGLES, m.first, m.count, count);
}

void TumbleScene::drawAll() const {
    for (int i = 0; i < solids::kForms; ++i) {
        const int first = piecesOf_[static_cast<size_t>(i)];
        drawInstances(i, first, piecesOf_[static_cast<size_t>(i) + 1] - first);
    }
}

// The shadow picture, then the dish and its pieces into theirs, from this frame's pose.
void TumbleScene::drawBody() {
    aspect_ = static_cast<float>(width_) / static_cast<float>(height_);
    float yaw = 0.0f;
    const burst::View eye = view(aspect_, &yaw);
    const Tier& t = tier();
    gather();
    const bool shadowed = ensureShadow(t.shadowSide);
    if (!body_.ensure(width_, height_, t.bodyShortSide)) return;

    // The light stands over the eye's left shoulder and goes round with it, as if the dish turned on a table.
    const float ca = std::cos(yaw), sa = std::sin(yaw);
    const auto turned = [&](float x, float y, float z) { return burst::Vec3{ca * x + sa * z, y, -sa * x + ca * z}; };
    const burst::Vec3 key = turned(-0.5505f, 0.7982f, -0.2443f);
    const burst::Vec3 across = turned(0.4056f, 0.0f, -0.9140f);
    const burst::Vec3 up{key[1] * across[2] - key[2] * across[1], key[2] * across[0] - key[0] * across[2], key[0] * across[1] - key[1] * across[0]};
    std::array<float, 12> light{};
    const auto row = [&](size_t r, const burst::Vec3& d, float scale) {
        for (size_t i = 0; i < 3; ++i) light[4 * r + i] = d[i] * scale;
        light[4 * r + 3] = -(d[0] * kShadowMiddle[0] + d[1] * kShadowMiddle[1] + d[2] * kShadowMiddle[2]) * scale;
    };
    row(0, across, 1.0f / kShadowReach);
    row(1, up, 1.0f / kShadowReach);
    row(2, {-key[0], -key[1], -key[2]}, 1.0f / kShadowDeep);

    glBindVertexArray(vao_.get());
    glBindBuffer(GL_ARRAY_BUFFER, instances_.get());
    if (shadowed) {
        glBindFramebuffer(GL_FRAMEBUFFER, shadowFbo_.get());
        glViewport(0, 0, shadowSide_, shadowSide_);
        glDisable(GL_BLEND);
        glEnable(GL_DEPTH_TEST);
        glDepthFunc(GL_LESS);
        glDepthMask(GL_TRUE);
        glClearDepthf(1.0f);
        glClear(GL_DEPTH_BUFFER_BIT);
        glUseProgram(shadowProgram_.program());
        glUniform4fv(shadowProgram_.loc("uLight"), 3, light.data());
        drawAll();
        drawInstances(kColumnMesh, 0, solids::SolidWorld::kColumns);
    }

    body_.begin();
    glUseProgram(solidProgram_.program());
    eye.upload(solidProgram_);
    glUniform4fv(solidProgram_.loc("uLight"), 3, light.data());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, shadowed ? shadow_.get() : 0);
    glUniform1i(solidProgram_.loc("uShadowTex"), 0);
    glUniform1f(solidProgram_.loc("uShadowTexel"), shadowed ? 1.0f / static_cast<float>(shadowSide_) : 0.0f);
    glUniform3f(solidProgram_.loc("uKeyDir"), key[0], key[1], key[2]);
    // White light with a breath of the palette in it, so the pieces keep their own colours.
    const auto palette = burst::PaletteTerms::of(params_);
    const colour::Rgb warm = palette.at(0.08f), rim = palette.at(0.52f);
    glUniform3f(solidProgram_.loc("uKey"), 0.80f + 0.25f * warm.r, 0.80f + 0.25f * warm.g, 0.80f + 0.25f * warm.b);
    glUniform3f(solidProgram_.loc("uRim"), rim.r, rim.g, rim.b);
    solidProgram_.set1f(Uniform::uGlow, particle_look::glow(params_.bloom));
    // The pieces first: they hide most of the dish.
    glUniform1f(solidProgram_.loc("uStone"), 0.0f);
    drawAll();
    glUniform1f(solidProgram_.loc("uStone"), 1.0f);
    drawInstances(kColumnMesh, 0, solids::SolidWorld::kColumns);
    glBindTexture(GL_TEXTURE_2D, 0);
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    burst::BodyPicture::end();
}

void TumbleScene::simulate() {
    if (!available_) return;
    if (pending_) {
        world_->setCount(tier().pieces);
        solids::SolidWorld::Motion m;
        m.size = params_.particleSize;
        m.life = params_.fluidParticleLife;
        m.air = params_.fluidParticleDrag;
        m.stir = params_.turbulence;
        m.form = formOf(params_.particleShape);
        world_->step(dt_, levels_.now(), m);
        pending_ = false;
    }
    drawBody();
    stepped_ = true;
}

void TumbleScene::draw(float timeSeconds) {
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

// What lies there from the new pose: nothing steps.
void TumbleScene::redrawHeld() {
    if (!available_) return;
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    drawBody();
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
    glViewport(port[0], port[1], port[2], port[3]);
    present();
}

void TumbleScene::present() { body_.composite(burst::PaletteTerms::of(params_), aspect_); }

void TumbleScene::release() {
    world_.reset();
    body_.release();
    solidProgram_.release();
    shadowProgram_.release();
    shadowFbo_.reset();
    shadow_.reset();
    shadowSide_ = 0;
    vao_.reset();
    meshes_.reset();
    instances_.reset();
    mesh_ = {};
    piecesOf_ = {};
    placed_.clear();
    stepped_ = false;
    pending_ = false;
    available_ = false;
}

}  // namespace geode::viz
