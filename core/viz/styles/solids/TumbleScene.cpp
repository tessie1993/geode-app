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
constexpr float kCutFrom = 12.0f;                         // units of travel in one frame that no fly speed makes
constexpr float kShadowReach = 1.55f;                     // what the shadow picture holds round the dish's middle
constexpr float kShadowDeep = 2.6f;
constexpr burst::Vec3 kShadowMiddle{0.0f, 0.55f, 0.0f};
constexpr burst::Vec3 kDish{0.0f, 0.10f, 0.0f};           // where the echoes stream away from

// The marble. Its waves are whole tenths a unit and its streaming whole hundredths (lib_dream.glsl), so both can go round.
constexpr float kFieldRound = kTwoPi * 10.0f;
constexpr float kFlowRound = kTwoPi * 100.0f;
constexpr float kFlowSpeed = 0.8f;
constexpr float kDriftSpeed = 0.05f;      // units a second the eye always goes on
constexpr float kDiveSpeed = 1.5f;        // and with a full dive
constexpr float kFewest = 0.15f;          // of a tier's crystals, with nothing sounding
constexpr float kSplitMost = 0.12f;       // how much the glass's bending differs from red to green

// How the light left behind moves and fades, a second.
constexpr float kEchoKeepShort = 0.03f;   // of its light left after a second
constexpr float kEchoKeepLong = 0.40f;    // and with the longest trail
constexpr float kEchoOut = 0.16f;         // how much it grows away from the dish
constexpr float kEchoTurn = 0.75f;        // radians it is wrung with a full bend
constexpr float kEchoHue = 0.55f;         // radians its hue goes on
constexpr float kEchoBend = 0.055f;
constexpr float kEchoLeast = 0.6f / 1023.0f;   // a frame, or ten bits would never get to black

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
    int dreamSide;
    bool split;      // the glass splits its colours, three reads for one
};

const TumbleScene::Tier& TumbleScene::tier() const {
    static constexpr std::array<Tier, fluid::quality::kTierCount> kTiers = {{
        {560, 1200, 1536, 256, true},   // Ultra
        {460, 1080, 1024, 224, true},   // High
        {360, 900, 1024, 192, true},    // Medium
        {240, 720, 768, 160, false},    // Low
        {150, 540, 512, 128, false},    // Min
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
    const auto built = [&](OwnedProgram& to, const char* vert, const char* frag) {
        to.reset(loader_.build(vert, frag, &error));
        return to.program() != 0;
    };
    if (!built(solidProgram_, "solid_vert.glsl", "solid_frag.glsl") || !built(shadowProgram_, "solid_shadow_vert.glsl", "solid_shadow_frag.glsl") ||
        !built(dreamProgram_, "tumble_screen_vert.glsl", "tumble_dream_frag.glsl") || !built(echoProgram_, "tumble_screen_vert.glsl", "tumble_echo_frag.glsl") ||
        !built(compositeProgram_, "tumble_screen_vert.glsl", "tumble_composite_frag.glsl")) {
        fail(error);
        return;
    }
    emptyVao_.reset(gl_gen::vertexArray());
    uploadMeshes();
    world_ = std::make_unique<solids::SolidWorld>(tier().pieces);
    heights_ = {};
    pastRows_ = {};
    pastNew_ = kPastRows;
    pastPart_ = 0.0f;
    dt_ = heard_ = cutAway_ = 0.0f;
    travel_ = camera_ ? camera_->travel : 0.0f;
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

bool TumbleScene::ensureDream(int side) {
    if (dreamFbo_ && dreamSide_ == side) return true;
    dream_.reset(gl_gen::texture());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, dream_.get());
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, side, side, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glBindTexture(GL_TEXTURE_2D, 0);
    dreamFbo_.reset(gl_gen::framebuffer());
    glBindFramebuffer(GL_FRAMEBUFFER, dreamFbo_.get());
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, dream_.get(), 0);
    dreamSide_ = side;
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE) return true;
    // No memory for it now: the glass is clear and dark until there is.
    dreamFbo_.reset();
    dream_.reset();
    dreamSide_ = 0;
    return false;
}

void TumbleScene::dropEcho() {
    for (GlFramebuffer& f : echoFbo_) f.reset();
    for (GlTexture& t : echo_) t.reset();
    echoWidth_ = echoHeight_ = 0;
}

// Both cleared when they are new. Ten bits a colour where a half-faded light would show steps in eight.
bool TumbleScene::ensureEcho() {
    const int w = std::max(body_.width() / 2, 1), h = std::max(body_.height() / 2, 1);
    if (echoFbo_[1] && w == echoWidth_ && h == echoHeight_) return true;
    dropEcho();
    glActiveTexture(GL_TEXTURE0);
    for (size_t i = 0; i < 2; ++i) {
        echo_[i].reset(gl_gen::texture());
        glBindTexture(GL_TEXTURE_2D, echo_[i].get());
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGB10_A2, w, h, 0, GL_RGBA, GL_UNSIGNED_INT_2_10_10_10_REV, nullptr);
        glBindTexture(GL_TEXTURE_2D, 0);
        echoFbo_[i].reset(gl_gen::framebuffer());
        glBindFramebuffer(GL_FRAMEBUFFER, echoFbo_[i].get());
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, echo_[i].get(), 0);
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
            dropEcho();
            return false;
        }
        glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
    }
    echoAt_ = 0;
    echoWidth_ = w;
    echoHeight_ = h;
    return true;
}

void TumbleScene::resize(int width, int height) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
}

// These are drawn whole every time; the light left behind is not, and stays.
void TumbleScene::shedScratch() {
    body_.shed();
    shadowFbo_.reset();
    shadow_.reset();
    shadowSide_ = 0;
    dreamFbo_.reset();
    dream_.reset();
    dreamSide_ = 0;
    stepped_ = false;
}

void TumbleScene::update(const GeodeSoundFrame& sound, float dt) {
    const bool exporting = host_.offscreen && host_.offscreen();
    const float real = exporting ? fluid::math::frameSimDt(dt) : fluid::math::liveFrameSimDt(dt);
    (void) sound;   // all it hears comes through its links
    heard_ = real;
    dt_ = real * fluid::Choreography::sceneSpeed(params_.speed);
    pending_ = true;
}

float TumbleScene::moved(solids::Moved which) const {
    static const std::vector<nodes::Property> kAtRest = solids::tumbleProperties();
    const auto place = static_cast<size_t>(which);
    return links_ && links_->properties().size() == solids::kMoved ? links_->values(place).front() : kAtRest[place].rest;
}

void TumbleScene::hearColumns() {
    heights_ = {};
    if (!links_ || links_->properties().size() != solids::kMoved) return;
    const auto now = links_->values(static_cast<size_t>(solids::Moved::Columns));
    // Audio drive makes the spectrum work harder here, as in every style.
    const float drive = safeAudioDrive(params_.audioDrive);
    std::transform(now.begin(), now.begin() + static_cast<std::ptrdiff_t>(std::min(now.size(), heights_.size())), heights_.begin(),
                   [drive](float height) { return std::clamp(height * drive, 0.0f, 1.0f); });
}

// A row every 1/60 s of the music, whatever the frame rate is.
void TumbleScene::remember(float dt) {
    pastPart_ += std::clamp(dt, 0.0f, 1.0f) * 60.0f;
    while (pastPart_ >= 1.0f) {
        pastPart_ -= 1.0f;
        pastRow_ = (pastRow_ + 1) % kPastRows;
        pastNew_ = std::min(pastNew_ + 1, kPastRows);
        auto& row = pastRows_[static_cast<size_t>(pastRow_)];
        for (size_t i = 0; i < row.size(); ++i) row[i] = static_cast<unsigned char>(std::lround(255.0f * std::clamp(heights_[std::min(i, heights_.size() - 1)], 0.0f, 1.0f)));
    }
}

void TumbleScene::uploadPast() {
    glActiveTexture(GL_TEXTURE0);
    if (!past_) {
        past_.reset(gl_gen::texture());
        glBindTexture(GL_TEXTURE_2D, past_.get());
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_REPEAT);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, kPastWide, kPastRows, 0, GL_RED, GL_UNSIGNED_BYTE, nullptr);
        pastNew_ = kPastRows;
    }
    glBindTexture(GL_TEXTURE_2D, past_.get());
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    for (int i = pastNew_ - 1; i >= 0; --i) {
        const int row = (pastRow_ - i + kPastRows) % kPastRows;
        glTexSubImage2D(GL_TEXTURE_2D, 0, 0, row, kPastWide, 1, GL_RED, GL_UNSIGNED_BYTE, pastRows_[static_cast<size_t>(row)].data());
    }
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    glBindTexture(GL_TEXTURE_2D, 0);
    pastNew_ = 0;
}

// lib_dream's uniforms and lib_palette's; the past stands on unit 1.
void TumbleScene::uploadField(UniformCache& to, const burst::PaletteTerms& palette) const {
    palette.upload(to);
    burst::Vec3 focus{};
    float far = 0.0f;
    for (size_t i = 0; i < 3; ++i) focus[i] = kDish[i] - eye_.eye[i];
    for (const float f : focus) far += f * f;
    far = std::max(std::sqrt(far), 1.0e-4f);
    glUniform3f(to.loc("uFocus"), focus[0] / far, focus[1] / far, focus[2] / far);
    glUniform3f(to.loc("uFieldAt"), fieldAt_[0], fieldAt_[1], fieldAt_[2]);
    glUniform1f(to.loc("uFlow"), flow_);
    glUniform1f(to.loc("uBend"), moved(solids::Moved::Bend));
    glUniform1f(to.loc("uBroad"), moved(solids::Moved::Broad));
    glUniform1f(to.loc("uFine"), moved(solids::Moved::Fine));
    glUniform1f(to.loc("uHue"), moved(solids::Moved::Hue));
    // One row behind, so that there is always a next one to go towards.
    glUniform1f(to.loc("uPastAt"), static_cast<float>(pastRow_) - 0.5f + pastPart_);
    glUniform1i(to.loc("uPast"), 1);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, past_.get());
    glActiveTexture(GL_TEXTURE0);
}

void TumbleScene::beginScreen() const {
    glDisable(GL_BLEND);
    glDisable(GL_DEPTH_TEST);
    glDepthMask(GL_FALSE);
    glBindVertexArray(emptyVao_.get());
}

// The marble in every direction, which the glass bends and mirrors.
void TumbleScene::drawDream(const burst::PaletteTerms& palette) {
    if (!ensureDream(tier().dreamSide)) return;
    glBindFramebuffer(GL_FRAMEBUFFER, dreamFbo_.get());
    glViewport(0, 0, dreamSide_, dreamSide_);
    beginScreen();
    glUseProgram(dreamProgram_.program());
    uploadField(dreamProgram_, palette);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
}

// The light left behind, a frame older, under what is bright in the picture now.
void TumbleScene::stepEcho() {
    if (!body_.ready() || !ensureEcho()) return;
    const float dt = std::clamp(heard_, 0.0f, 0.1f);
    const float keep = kEchoKeepShort + (kEchoKeepLong - kEchoKeepShort) * moved(solids::Moved::Trail);
    burst::Vec3 to{};
    for (size_t i = 0; i < 3; ++i) to[i] = kDish[i] - eye_.eye[i];
    const auto along = [&](size_t axis) { return to[0] * eye_.basis[3 * axis] + to[1] * eye_.basis[3 * axis + 1] + to[2] * eye_.basis[3 * axis + 2]; };
    const float deep = std::max(along(2), 0.1f);
    const int next = 1 - echoAt_;
    glBindFramebuffer(GL_FRAMEBUFFER, echoFbo_[static_cast<size_t>(next)].get());
    glViewport(0, 0, echoWidth_, echoHeight_);
    beginScreen();
    glUseProgram(echoProgram_.program());
    glUniform2f(echoProgram_.loc("uCentre"), 0.5f + 0.5f * along(0) * eye_.focal / (eye_.aspect * deep), 0.5f + 0.5f * along(1) * eye_.focal / deep);
    echoProgram_.set1f(Uniform::uAspect, eye_.aspect);
    const float turn = kEchoTurn * moved(solids::Moved::Bend) * dt;
    glUniform4f(echoProgram_.loc("uMove"), std::cos(turn), std::sin(turn), std::exp(-kEchoOut * dt), kEchoBend * dt);
    glUniform4f(echoProgram_.loc("uFade"), std::pow(keep, dt), std::cos(kEchoHue * dt), std::sin(kEchoHue * dt), dt > 0.0f ? kEchoLeast : 0.0f);
    glUniform1f(echoProgram_.loc("uFlow"), flow_);
    glUniform1i(echoProgram_.loc("uLast"), 0);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, body_.colour());
    echoProgram_.set1i(Uniform::uTex, 1);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, echo_[static_cast<size_t>(echoAt_)].get());
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, 0);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, 0);
    glBindVertexArray(0);
    echoAt_ = next;
}

// The rig cuts to another place on its path at a big moment. Here every place is the same dish from another side, so a cut
// would only turn it round in one frame, away from the light it left behind: the eye goes on from where it was.
void TumbleScene::followCamera() {
    const float now = camera_ ? camera_->travel : 0.0f;
    if (std::fabs(now - travel_) > kCutFrom) cutAway_ = std::fmod(cutAway_ + now - travel_, CameraRig::kTravelWrap);
    travel_ = now;
}

// The eye goes slowly all round the dish with the rig's travel. On an upright screen the dish lies low, and what is
// thrown has the height over it.
burst::View TumbleScene::view(float aspect, float* yaw) const {
    static const CameraPose kStill;
    const CameraPose& c = camera_ ? *camera_ : kStill;
    const float tall = std::max(kHoldY, kHoldX / aspect);
    const float fit = CameraRig::kBaseFocal * tall + 0.55f;
    const float radius = std::max(fit * (1.0f - 0.35f * c.dolly), 1.4f);
    *yaw = (c.travel - cutAway_) * kTurnPerUnit;
    return burst::View::around(c, *yaw, kPitch, radius, {0.0f, 0.12f + 0.24f * tall, 0.0f}, aspect);
}

// Where everything stands now, in the order it is drawn.
void TumbleScene::gather() {
    placed_.clear();
    const auto put = [&](const solids::Placed& p, float extra) {
        placed_.push_back({{p.pos[0], p.pos[1], p.pos[2], p.size}, {p.turn[0], p.turn[1], p.turn[2], p.turn[3]}, {p.tone, p.heat, p.shade, extra}});
    };
    const auto& columns = world_->columns();
    for (size_t i = 0; i < columns.size(); ++i) put(columns[i], columns[i].tone);
    std::array<int, solids::kForms> of{};
    for (const solids::Placed& p : world_->pieces()) {
        put(p, p.tone);
        ++of[static_cast<size_t>(p.form)];
    }
    piecesOf_[0] = solids::kColumns;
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
    eye_ = view(aspect_, &yaw);
    const Tier& t = tier();
    const auto palette = burst::PaletteTerms::of(params_);
    uploadPast();
    drawDream(palette);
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
        drawInstances(kColumnMesh, 0, solids::kColumns);
    }

    body_.begin();
    glUseProgram(solidProgram_.program());
    eye_.upload(solidProgram_);
    uploadField(solidProgram_, palette);
    glUniform4fv(solidProgram_.loc("uLight"), 3, light.data());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, shadowed ? shadow_.get() : 0);
    glUniform1i(solidProgram_.loc("uShadowTex"), 0);
    glUniform1f(solidProgram_.loc("uShadowTexel"), shadowed ? 1.0f / static_cast<float>(shadowSide_) : 0.0f);
    glUniform3f(solidProgram_.loc("uKeyDir"), key[0], key[1], key[2]);
    // White light with a breath of the palette in it, so the pieces keep their own colours.
    const colour::Rgb warm = palette.at(0.08f), rim = palette.at(0.52f);
    glUniform3f(solidProgram_.loc("uKey"), 0.80f + 0.25f * warm.r, 0.80f + 0.25f * warm.g, 0.80f + 0.25f * warm.b);
    glUniform3f(solidProgram_.loc("uRim"), rim.r, rim.g, rim.b);
    solidProgram_.set1f(Uniform::uGlow, particle_look::glow(params_.bloom));
    const float split = kSplitMost * moved(solids::Moved::Split);
    glUniform1f(solidProgram_.loc("uSplit"), t.split && split > 0.004f ? split : 0.0f);
    glUniform1f(solidProgram_.loc("uShine"), moved(solids::Moved::Glow));
    glUniform1f(solidProgram_.loc("uRough"), moved(solids::Moved::Rough));
    glUniform1f(solidProgram_.loc("uSpikes"), moved(solids::Moved::Spikes));
    glUniform1i(solidProgram_.loc("uDream"), 2);
    glActiveTexture(GL_TEXTURE2);
    glBindTexture(GL_TEXTURE_2D, dream_.get());
    glActiveTexture(GL_TEXTURE0);
    // The pieces first: they hide most of the dish.
    glUniform1f(solidProgram_.loc("uStone"), 0.0f);
    drawAll();
    glUniform1f(solidProgram_.loc("uStone"), 1.0f);
    glUniform1f(solidProgram_.loc("uSpikes"), 0.0f);
    drawInstances(kColumnMesh, 0, solids::kColumns);
    for (const GLenum unit : {GL_TEXTURE2, GL_TEXTURE1, GL_TEXTURE0}) {
        glActiveTexture(unit);
        glBindTexture(GL_TEXTURE_2D, 0);
    }
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    burst::BodyPicture::end();
}

void TumbleScene::simulate() {
    if (!available_) return;
    if (pending_) {
        using solids::Moved;
        followCamera();
        hearColumns();
        remember(heard_);
        const float crowd = kFewest + (1.0f - kFewest) * std::clamp(moved(Moved::Crowd), 0.0f, 1.0f);
        world_->setCount(static_cast<int>(std::lround(static_cast<float>(tier().pieces) * crowd)));
        solids::SolidWorld::Motion m;
        m.size = params_.particleSize;
        m.life = params_.fluidParticleLife;
        m.air = params_.fluidParticleDrag;
        m.stir = params_.turbulence;
        m.form = formOf(params_.particleShape);
        m.rise = moved(Moved::Rise);
        m.afloat = moved(Moved::Float);
        // To the eye's right, wherever it stands by now.
        float yaw = 0.0f;
        const burst::View eye = view(static_cast<float>(width_) / static_cast<float>(height_), &yaw);
        m.leanX = moved(Moved::Lean) * eye.basis[0];
        m.leanZ = moved(Moved::Lean) * eye.basis[2];
        world_->step(dt_, heights_, m);
        flow_ = std::fmod(flow_ + kFlowSpeed * dt_, kFlowRound);
        const float on = (kDriftSpeed + kDiveSpeed * moved(Moved::Dive)) * dt_;
        for (size_t i = 0; i < 3; ++i) fieldAt_[i] = std::fmod(fieldAt_[i] + on * eye.basis[6 + i], kFieldRound);
        pending_ = false;
    }
    drawBody();
    stepEcho();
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

// The crystals over the light they left behind, over the marble.
void TumbleScene::present() {
    if (!body_.ready()) return;
    beginScreen();
    glUseProgram(compositeProgram_.program());
    uploadField(compositeProgram_, burst::PaletteTerms::of(params_));
    glUniformMatrix3fv(compositeProgram_.loc("uBasis"), 1, GL_FALSE, eye_.basis.data());
    glUniform2f(compositeProgram_.loc("uSpread"), eye_.aspect / eye_.focal, 1.0f / eye_.focal);
    compositeProgram_.set2f(Uniform::uTexel, 1.0f / static_cast<float>(body_.width()), 1.0f / static_cast<float>(body_.height()));
    glUniform1f(compositeProgram_.loc("uEchoOn"), echoFbo_[1] ? 1.0f : 0.0f);
    glUniform1i(compositeProgram_.loc("uEcho"), 2);
    glActiveTexture(GL_TEXTURE2);
    glBindTexture(GL_TEXTURE_2D, echo_[static_cast<size_t>(echoAt_)].get());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, body_.colour());
    compositeProgram_.set1i(Uniform::uTex, 0);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    for (const GLenum unit : {GL_TEXTURE2, GL_TEXTURE1, GL_TEXTURE0}) {
        glActiveTexture(unit);
        glBindTexture(GL_TEXTURE_2D, 0);
    }
    glBindVertexArray(0);
}

void TumbleScene::release() {
    world_.reset();
    body_.release();
    solidProgram_.release();
    shadowProgram_.release();
    dreamProgram_.release();
    echoProgram_.release();
    compositeProgram_.release();
    shadowFbo_.reset();
    shadow_.reset();
    shadowSide_ = 0;
    dreamFbo_.reset();
    dream_.reset();
    dreamSide_ = 0;
    dropEcho();
    past_.reset();
    emptyVao_.reset();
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
