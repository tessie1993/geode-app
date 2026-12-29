#include "viz/styles/mycelium/MycoScene.hpp"

#include <algorithm>
#include <cmath>

#include "viz/styles/shared/LiveSignal.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/gl/SceneTarget.hpp"

namespace geode::viz {

namespace {

// The materials of the living cords and of the ground they grow on (lib_field3d's uFieldLook):
// a = diffuse, specular, shininess, rim; b = sky reflection, emission, contour lines, sheen.
constexpr present::Material kCord{{0.55f, 0.6f, 48.0f, 0.9f}, {0.25f, 0.8f, 0.0f, 0.45f}};
constexpr present::Material kGround{{0.8f, 0.25f, 18.0f, 0.2f}, {0.05f, 0.0f, 0.0f, 0.15f}};

// The trail level (both species) where a cord starts to rise; MycoStyle::full is where it stands full.
constexpr float kCordFoot = 0.0f;
// The species' trails on their way to the present, where only their ratio is read: a trunk's level runs well over 1.
constexpr float kShareScale = 1.0f / 32.0f;

}  // namespace

void MycoScene::init() {
    for (UniformCache* c : {&agent_, &deposit_, &blur_}) *c = UniformCache(0);
    vao_ = 0;
    programOk_ = false;
    formats_.reset();
    agents_.reset();
    trail_.reset();
    agentsSeeded_ = false;
    ticks_ = {};
    std::string error;
    const std::string quad = loader_.source("quad_vert.glsl", &error);
    const auto fail = [&](const char* what) { host_.onShaderError(std::string("Mycelium ") + what + " unavailable: " + error); };
    const GLuint agent = loader_.buildSource(quad, loader_.source("myco_agent_frag.glsl", &error), &error);
    if (agent == 0) fail("agents");
    const GLuint deposit = loader_.build("myco_deposit_vert.glsl", "myco_deposit_frag.glsl", &error);
    if (deposit == 0) fail("deposit");
    const GLuint blur = loader_.buildSource(quad, loader_.source("myco_blur_frag.glsl", &error), &error);
    if (blur == 0) fail("trail");
    agent_ = UniformCache(agent);
    deposit_ = UniformCache(deposit);
    blur_ = UniformCache(blur);
    if (agent == 0 || deposit == 0 || blur == 0) return;
    if (!present_.init(id_, loader_, host_, "myco_show_frag.glsl")) return;
    present_.resize(width_, height_);
    present_.setLook(present::Surface::Terrain, 1.0f, kCord, kGround, style_.hueOffset, style_.hueSpan,
                     {static_cast<float>(style_.body), style_.thick, style_.split, 0.0f});
    glGenVertexArrays(1, &vao_);
    programOk_ = true;
}

void MycoScene::resize(int width, int height) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
    if (trail_) trail_->release();
    trail_.reset();
    present_.resize(width_, height_);
}

void MycoScene::update(const GeodeSoundFrame& features, float dt) {
    time_ = std::fmod(time_ + dt, kSceneTimeWrapSeconds);
    lastDt_ = dt;
    pcmStrike_ = pcmPulse_.tick(dt);
    present_.update(features, dt);
    pending_ = features;
    hasPending_ = true;
}

bool MycoScene::ensureBuffers() {
    if (!formats_) formats_ = fluid::probeFormats();
    const fluid::Formats& fmt = *formats_;
    if (!agents_) {
        const fluid::TexFormat agentFmt = fmt.hasRgba32 ? fmt.rgba32 : (fmt.ok ? fmt.rgba : fluid::kRgba8);
        agents_.emplace(style_.agentRes, style_.agentRes, agentFmt, false);
        agents_->create();
        if (agents_->ok()) {
            agentsSeeded_ = false;
        } else {
            agents_->release();
            agents_.reset();
        }
    }
    if (agents_ && !trail_) {
        const auto [w, h] = fluid::resolution(kTrailRes, width_, height_);
        byteTrail_ = !fmt.ok;
        trail_.emplace(w, h, byteTrail_ ? fluid::kRgba8 : fmt.rg, true);
        trail_->create();
        if (!trail_->ok()) {
            trail_->release();
            trail_.reset();
        }
    }
    return agents_.has_value() && trail_.has_value();
}

void MycoScene::simulate() {
    if (!programOk_) return;
    resetFrameState();
    simulated_ = true;
    if (!ensureBuffers() || !agents_->ensureWrite() || !trail_->ensureWrite()) return;
    fluid::DoubleFbo& colony = *agents_;
    fluid::DoubleFbo& field = *trail_;
    const SceneParams& p = params_;
    const float dt = std::clamp(lastDt_, 0.0f, 1.0f / 15.0f);
    const GeodeSoundFrame f = hasPending_ ? pending_ : GeodeSoundFrame{};
    hasPending_ = false;

    const float speed = std::clamp(p.speed, 0.05f, 4.0f);
    const float drive = safeAudioDrive(p.audioDrive);
    envBass_ = slewEnvelope(envBass_, clampedBand(live::bass(f)), dt, kEnvRisePerSec, kEnvFallPerSec);
    envTreble_ = slewEnvelope(envTreble_, clampedBand(live::treble(f)), dt, kEnvRisePerSec, kEnvFallPerSec);
    // No hit of its own: the sensor breath and the spore re-aim on every hit (the hit times the retired
    // beat-response slot) are gone with the hidden hit reactions.

    // The agents, their deposit and the trail's blur step at a fixed 60 Hz (MycoMath): one tick a frame at 60 Hz,
    // so a 60 fps export is as before, every other frame at 120 Hz, two at 30 Hz, none on a frame with no time.
    const int ticks = ticks_.advance(dt);
    if (ticks == 0) return;
    const float step = myco::stepPerTick(style_.moveStep, speed, envBass_, drive);
    const float jitter = style_.jitter + 0.35f * envTreble_ * drive + std::clamp(p.turbulence, 0.0f, 1.5f) * (0.5f / 1.5f);
    const float birthRate = std::min(kTouchBirthPerSecond * myco::kTick, kTouchBirthPerFrameCap);
    const float decay = std::pow(style_.decay, myco::kTick * 60.0f);

    // The fingers where their rays meet the floor, in the trail's own space.
    std::array<float, TouchField::kMaxPoints * TouchField::kPointStride> touched{};
    const int touchedCount = mapTouch(touched);

    glDisable(GL_DEPTH_TEST);
    glBindVertexArray(vao_);
    for (int tick = 0; tick < ticks; ++tick) {
        glDisable(GL_BLEND);
        glUseProgram(agent_.program());
        glBindFramebuffer(GL_FRAMEBUFFER, colony.write().fbo());
        colony.write().discardContents();
        glViewport(0, 0, colony.width(), colony.height());
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, colony.read().tex());
        glActiveTexture(GL_TEXTURE1);
        glBindTexture(GL_TEXTURE_2D, field.read().tex());
        glUniform1i(agent_.loc("uAgents"), 0);
        glUniform1i(agent_.loc("uTrail"), 1);
        glUniform2f(agent_.loc("uTrailRes"), static_cast<float>(field.width()), static_cast<float>(field.height()));
        glUniform1f(agent_.loc("uInit"), agentsSeeded_ ? 0.0f : 1.0f);
        glUniform1f(agent_.loc("uSpeciesMix"), style_.speciesMix);
        glUniform1f(agent_.loc("uSensorDist"), style_.sensorDist);
        glUniform1f(agent_.loc("uSensorAngle"), style_.sensorAngle);
        glUniform1f(agent_.loc("uTurnAngle"), style_.turnAngle);
        glUniform1f(agent_.loc("uMoveStep"), step);
        glUniform4f(agent_.loc("uMatrix"), style_.selfA, style_.crossAb, style_.crossBa, style_.selfB);
        glUniform1f(agent_.loc("uJitter"), jitter);
        glUniform1f(agent_.loc("uSnap"), style_.snap);
        // The frame's last tick reads the frame's time; an earlier one the time a tick before, for fresh noise.
        glUniform1f(agent_.loc("uTime"), time_ - static_cast<float>(ticks - 1 - tick) * myco::kTick);
        glUniform1f(agent_.loc("uAniso"), style_.aniso);
        glUniform1f(agent_.loc("uTouchBirth"), birthRate * (touch_ ? touch_->anchorStrength() : 0.0f));
        uploadSceneTouch(agent_, touched, touchedCount);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        colony.swap();
        agentsSeeded_ = true;

        glUseProgram(deposit_.program());
        glBindFramebuffer(GL_FRAMEBUFFER, field.read().fbo());
        glViewport(0, 0, field.width(), field.height());
        glEnable(GL_BLEND);
        glBlendFunc(GL_ONE, GL_ONE);
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, colony.read().tex());
        glUniform1i(deposit_.loc("uAgents"), 0);
        glUniform2f(deposit_.loc("uAgentRes"), static_cast<float>(colony.width()), static_cast<float>(colony.height()));
        glUniform1f(deposit_.loc("uDeposit"), style_.deposit * (byteTrail_ ? kByteFallbackDeposit : 1.0f));
        glDrawArrays(GL_POINTS, 0, colony.width() * colony.height());
        glDisable(GL_BLEND);

        glUseProgram(blur_.program());
        glBindFramebuffer(GL_FRAMEBUFFER, field.write().fbo());
        field.write().discardContents();
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, field.read().tex());
        glUniform1i(blur_.loc("uTrail"), 0);
        glUniform2f(blur_.loc("uTrailRes"), static_cast<float>(field.width()), static_cast<float>(field.height()));
        glUniform1f(blur_.loc("uDecay"), decay);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        field.swap();
    }
}

void MycoScene::draw(float timeSeconds) {
    (void) timeSeconds;
    if (!programOk_) return;
    GLint prevFbo = 0;
    GLint prevViewport[4] = {0, 0, 0, 0};
    SceneTarget::read(prevFbo, prevViewport);
    if (!simulated_) simulate();
    simulated_ = false;
    if (!ensureBuffers()) {
        // The allocation bound framebuffer 0: the target this draw was handed is bound again.
        glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(prevFbo));
        glViewport(prevViewport[0], prevViewport[1], prevViewport[2], prevViewport[3]);
        return;
    }
    fluid::DoubleFbo& field = *trail_;
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(prevFbo));
    glViewport(prevViewport[0], prevViewport[1], prevViewport[2], prevViewport[3]);
    // The present: both species' trail is the height, B's share the second hue. The byte fallback deposits less.
    const float level = byteTrail_ ? kByteFallbackDeposit : 1.0f;
    present::Channels ch;
    ch.height = {1.0f, 1.0f, 0.0f, 0.0f};
    ch.low = kCordFoot * level;
    ch.high = style_.full * level;
    // Only the two species' shares are read, so both go in at one scale, low enough that a thick trunk of a float
    // trail stays under the age's ceiling of 1 (a byte trail never passes it).
    const float share = byteTrail_ ? 1.0f : kShareScale;
    ch.tint = {0.0f, share, 0.0f, 0.0f};
    ch.age = {share, 0.0f, 0.0f, 0.0f};
    present_.draw(field.read().tex(), field.width(), field.height(), 0.0f, 0.0f, ch, formats_->ok ? formats_->rgba : fluid::kRgba8);
    glUseProgram(0);
}

int MycoScene::mapTouch(std::array<float, TouchField::kMaxPoints * TouchField::kPointStride>& out) const {
    if (!touch_ || !trail_) return 0;
    const auto& pts = touch_->points();
    int n = 0;
    for (int i = 0; i < std::min(touch_->count(), TouchField::kMaxPoints); ++i) {
        const size_t in = static_cast<size_t>(i * TouchField::kPointStride);
        // A finger on the roof or on the far dark seeds nothing.
        const auto at = present_.touchToState(pts[in], pts[in + 1], trail_->width(), trail_->height(), 0.0f, 0.0f);
        if (!at) continue;
        const size_t o = static_cast<size_t>(n * TouchField::kPointStride);
        out[o] = (*at)[0];
        out[o + 1] = (*at)[1];
        out[o + 2] = pts[in + 2];
        out[o + 3] = pts[in + 3];
        ++n;
    }
    return n;
}

void MycoScene::release() {
    present_.release();
    for (UniformCache* c : {&agent_, &deposit_, &blur_}) {
        if (c->program() != 0) glDeleteProgram(c->program());
        *c = UniformCache(0);
    }
    if (vao_ != 0) glDeleteVertexArrays(1, &vao_);
    if (agents_) agents_->release();
    if (trail_) trail_->release();
    agents_.reset();
    trail_.reset();
    formats_.reset();
    vao_ = 0;
    programOk_ = false;
}

}  // namespace geode::viz
