#include "viz/sparks/SparkLayer.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstddef>
#include <vector>

#include "util/Log.hpp"
#include "viz/gl/SceneTarget.hpp"
#include "viz/styles/shared/SceneCommon.hpp"

namespace geode::viz {

namespace {

constexpr const char* kTag = "SparkLayer";
constexpr float kProbeEvery = 1.0f / 15.0f;   // seconds between two looks at the picture
constexpr double kAway = 0.5;                 // seconds without a frame after which the style was off the screen
constexpr float kFlat = 2.0f;                 // how far away a style without distances is taken to be; the sparks' unit follows it
constexpr float kFull = 0.7f;                 // of the most sparks: from here on fewer come than asked for, until none do

double nowSeconds() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }

}  // namespace

SparkLayer::SparkLayer(const ProgramLoader& loader, SceneHost host, std::vector<sparks::Stream> streams, const std::vector<std::string>& effects,
                       std::shared_ptr<const nodes::StyleLinks> links, bool deep)
    : loader_(loader), host_(std::move(host)), links_(std::move(links)), deep_(deep), bursts_(effects) {
    for (const sparks::Stream& s : streams) sources_.push_back({sparks::JobReader(s, *links_), {}});
    airs_.resize(sources_.size());
    if (!bursts_.ready()) GEODE_LOGW(kTag, "no particle effect can be read, drawing without");
}

void SparkLayer::init() {
    release();
    vao_.reset(gl_gen::vertexArray());
    emptyVao_.reset(gl_gen::vertexArray());
    corners_.reset(gl_gen::buffer());
    glBindVertexArray(vao_.get());
    glBindBuffer(GL_ARRAY_BUFFER, corners_.get());
    using sparks::Corner;
    const auto attribute = [](GLuint at, GLint size, GLenum type, GLboolean normalized, size_t offset) {
        glEnableVertexAttribArray(at);
        glVertexAttribPointer(at, size, type, normalized, sizeof(Corner), reinterpret_cast<const void*>(offset));
    };
    attribute(0, 3, GL_FLOAT, GL_FALSE, offsetof(Corner, pos));
    attribute(1, 3, GL_FLOAT, GL_FALSE, offsetof(Corner, across));
    attribute(2, 4, GL_UNSIGNED_BYTE, GL_TRUE, offsetof(Corner, colour));
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

void SparkLayer::prepare() {
    if (!buildWanted_ || !bursts_.ready()) return;
    buildWanted_ = false;
    std::string error;
    sparkProgram_.reset(loader_.build("spark_vert.glsl", "spark_frag.glsl", &error));
    if (sparkProgram_.program() != 0) probeProgram_.reset(loader_.build("quad_vert.glsl", "spark_probe_frag.glsl", &error));
    // The style itself draws on: this is not its error.
    if (probeProgram_.program() == 0) GEODE_LOGW(kTag, "no sparks on this GPU: %s", error.c_str());
}

void SparkLayer::update(float dt, float clock) {
    const bool wanted = !host_.extraEffects || host_.extraEffects();
    if (!wanted) {
        restart();
        return;
    }
    if (live()) {
        // Back after another style: what was in the air belonged to a picture that is gone.
        const double now = nowSeconds();
        if (lastUpdate_ > 0.0 && now - lastUpdate_ > kAway) restart();
        lastUpdate_ = now;
    }
    due_ = true;
    if (!(clock > 0.0f)) return;
    // Clock control's stutter resumes with a jump of up to seconds, which must not throw all of theirs at once.
    clock = std::min(clock, sparks::SparkBursts::kLongestStep);
    sinceProbe_ += dt;
    throwPuffs(clock);
    bursts_.step(clock, airs_);
    cornersStale_ = true;
}

void SparkLayer::throwPuffs(float clock) {
    using sparks::Job;
    const float filled = static_cast<float>(alive()) / static_cast<float>(sparks::SparkBursts::kMostSparks);
    const float room = std::clamp((1.0f - filled) / (1.0f - kFull), 0.0f, 1.0f);
    for (size_t i = 0; i < sources_.size(); ++i) {
        const sparks::Jobs now = sources_[i].jobs.read(*links_);
        const auto job = [&now](Job j) { return sparks::at(now, j); };
        airs_[i] = {job(Job::Light), job(Job::Flow), job(Job::Lift), job(Job::Wind), job(Job::End)};
        sources_[i].emitter.step(job(Job::Rate) * room, clock, [&](uint32_t number, float ago) {
            const uint32_t seed = (number * static_cast<uint32_t>(sparks::kMostStreams) + static_cast<uint32_t>(i)) * 2654435761u;
            const sparks::Place* place = places_.pick(seed, {job(Job::Across), job(Job::Up), job(Job::Near), job(Job::Spread)});
            if (place == nullptr) return;
            sparks::Puff puff;
            puff.stream = i;
            puff.place = *place;
            // Off the surface, and as far as it leans, that way instead.
            const float side = job(Job::Side), lean = job(Job::Lean), off = 1.0f - std::max(std::abs(side), std::abs(lean));
            puff.way = {place->normal[0] * off + side, place->normal[1] * off + lean, place->normal[2] * off};
            puff.speed = job(Job::Speed);
            puff.life = job(Job::Life);
            puff.size = job(Job::Size);
            puff.white = job(Job::White);
            puff.seed = seed;
            puff.ago = ago;
            bursts_.play(puff);
        });
    }
}

bool SparkLayer::ensureDepth(int width, int height) {
    if (depth_ && width_ == width && height_ == height) return true;
    width_ = width;
    height_ = height;
    depth_.reset(gl_gen::texture());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, depth_.get());
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    // Sixteen bits: a spark is far larger than their step at the distances it lives at, and it is half the memory.
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT16, width, height, 0, GL_DEPTH_COMPONENT, GL_UNSIGNED_SHORT, nullptr);
    glBindTexture(GL_TEXTURE_2D, 0);
    return true;
}

bool SparkLayer::begin() {
    if (host_.extraEffects && !host_.extraEffects()) {
        // Not used for a while: its memory goes back.
        depth_.reset();
        return false;
    }
    if (!due_) return false;
    due_ = false;
    prepare();
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    if (probeProgram_.program() == 0 || fbo == 0 || port[2] <= 0 || port[3] <= 0) return false;
    collect();
    if (!deep_) {
        width_ = port[2];
        height_ = port[3];
        return true;
    }
    ensureDepth(port[2], port[3]);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, depth_.get(), 0);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, 0, 0);
        depth_.reset();   // no memory for it now: asked for again at the next frame
        return false;
    }
    glEnable(GL_DEPTH_TEST);
    glDepthMask(GL_TRUE);
    glDepthFunc(GL_ALWAYS);
    glClearDepthf(1.0f);
    glClear(GL_DEPTH_BUFFER_BIT);
    return true;
}

void SparkLayer::end() {
    if (!deep_) {
        // A simulation's draw may have had targets of its own on the way.
        GLint fbo = 0;
        std::array<GLint, 4> port{};
        SceneTarget::read(fbo, port.data());
        glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
        glViewport(port[0], port[1], port[2], port[3]);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_BLEND);
        if (sinceProbe_ >= kProbeEvery && fence_ == nullptr) look();
        drawSparks();
        return;
    }
    glDepthMask(GL_FALSE);
    // Before the sparks are in the picture, or they would take each other for a bright place to come off.
    if (sinceProbe_ >= kProbeEvery && fence_ == nullptr) look();
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_LEQUAL);
    drawSparks();
    glDisable(GL_DEPTH_TEST);
    glDepthMask(GL_TRUE);
    glDepthFunc(GL_LESS);
    static constexpr GLenum kDepth = GL_DEPTH_ATTACHMENT;
    glInvalidateFramebuffer(GL_FRAMEBUFFER, 1, &kDepth);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, 0, 0);
}

// Takes the small copy of what the style drew and binds the scene's target again.
void SparkLayer::look() {
    GLint picture = 0;
    glGetFramebufferAttachmentParameteriv(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_FRAMEBUFFER_ATTACHMENT_OBJECT_NAME, &picture);
    if (picture == 0) return;
    glDisable(GL_DEPTH_TEST);
    GLint fbo = 0;
    std::array<GLint, 4> port{};
    SceneTarget::read(fbo, port.data());
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, static_cast<GLuint>(picture));
    glActiveTexture(GL_TEXTURE0);
    probe();
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, 0);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, 0);
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(fbo));
    glViewport(port[0], port[1], port[2], port[3]);
}

void SparkLayer::drawSparks() {
    const std::vector<sparks::Corner>& all = bursts_.corners();
    if (all.empty() || !(places_.distance() > 0.0f)) return;
    glBindVertexArray(vao_.get());
    if (cornersStale_) {
        cornersStale_ = false;
        glBindBuffer(GL_ARRAY_BUFFER, corners_.get());
        // A new store each time: the GPU may still read the last one.
        glBufferData(GL_ARRAY_BUFFER, static_cast<GLsizeiptr>(all.size() * sizeof(sparks::Corner)), all.data(), GL_STREAM_DRAW);
        glBindBuffer(GL_ARRAY_BUFFER, 0);
    }
    const sparks::Frame frame = sparks::Frame::of(width_, height_);
    glUseProgram(sparkProgram_.program());
    glUniform2f(sparkProgram_.loc("uSparkLens"), sparks::kLens / frame.halfWidth, sparks::kLens / frame.halfHeight);
    glUniform1f(sparkProgram_.loc("uSparkDistance"), places_.distance());
    glEnable(GL_BLEND);
    glBlendEquation(GL_FUNC_ADD);
    glBlendFunc(GL_ONE, GL_ONE);
    glDrawArrays(GL_TRIANGLES, 0, static_cast<GLsizei>(all.size()));
    glDisable(GL_BLEND);
    glBindVertexArray(0);
}

// The picture is on unit 1. Live the bytes come through a pack buffer when the GPU has them; an export waits, so its
// frames are the same whatever the machine is doing.
void SparkLayer::probe() {
    const sparks::ProbeSize size = sparks::ProbeSize::of(width_, height_);
    if (!smallFbo_ || !(size == size_)) {
        size_ = size;
        small_.reset(gl_gen::texture());
        glBindTexture(GL_TEXTURE_2D, small_.get());
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, size.columns, 2 * size.rows, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
        smallFbo_.reset(gl_gen::framebuffer());
        glBindFramebuffer(GL_FRAMEBUFFER, smallFbo_.get());
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, small_.get(), 0);
        pack_.reset(gl_gen::buffer());
        glBindBuffer(GL_PIXEL_PACK_BUFFER, pack_.get());
        glBufferData(GL_PIXEL_PACK_BUFFER, static_cast<GLsizeiptr>(size.bytes()), nullptr, GL_STREAM_READ);
        glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, smallFbo_.get());
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        smallFbo_.reset();
        return;
    }
    probeDt_ = sinceProbe_;
    sinceProbe_ = 0.0f;
    const sparks::Frame frame = sparks::Frame::of(width_, height_);
    glViewport(0, 0, size.columns, 2 * size.rows);
    glUseProgram(probeProgram_.program());
    // Without a depth picture the unit still has to hold a texture that can be read: the colours again.
    if (deep_) glBindTexture(GL_TEXTURE_2D, depth_.get());
    glUniform1i(probeProgram_.loc("uDepth"), deep_ ? 0 : 1);
    glUniform1f(probeProgram_.loc("uFlat"), deep_ ? 0.0f : kFlat);
    glUniform1i(probeProgram_.loc("uPicture"), 1);
    glUniform2i(probeProgram_.loc("uCells"), size.columns, size.rows);
    glUniform2f(probeProgram_.loc("uSparkLens"), sparks::kLens / frame.halfWidth, sparks::kLens / frame.halfHeight);
    glBindVertexArray(emptyVao_.get());
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
    if (!live()) {
        std::vector<uint8_t> bytes(size.bytes());
        glReadPixels(0, 0, size.columns, 2 * size.rows, GL_RGBA, GL_UNSIGNED_BYTE, bytes.data());
        places_.read(bytes.data(), size, frame, probeDt_);
        return;
    }
    askedSize_ = size;
    askedFrame_ = frame;
    glBindBuffer(GL_PIXEL_PACK_BUFFER, pack_.get());
    glReadPixels(0, 0, size.columns, 2 * size.rows, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
    fence_ = glFenceSync(GL_SYNC_GPU_COMMANDS_COMPLETE, 0);
    fenceContext_ = eglGetCurrentContext();
}

void SparkLayer::collect() {
    if (fence_ == nullptr) return;
    // A zero wait only asks; not there yet, and the next frame asks again.
    const GLenum status = glClientWaitSync(fence_, 0, 0);
    if (status == GL_TIMEOUT_EXPIRED) return;
    dropFence();
    if (status == GL_WAIT_FAILED) return;
    glBindBuffer(GL_PIXEL_PACK_BUFFER, pack_.get());
    const auto bytes = static_cast<GLsizeiptr>(askedSize_.bytes());
    if (const void* mapped = glMapBufferRange(GL_PIXEL_PACK_BUFFER, 0, bytes, GL_MAP_READ_BIT)) {
        places_.read(static_cast<const uint8_t*>(mapped), askedSize_, askedFrame_, probeDt_);
        glUnmapBuffer(GL_PIXEL_PACK_BUFFER);
    }
    glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
}

void SparkLayer::dropFence() {
    // A fence of a lost context is not this one's to delete.
    if (fence_ != nullptr && fenceContext_ == eglGetCurrentContext()) glDeleteSync(fence_);
    fence_ = nullptr;
    fenceContext_ = EGL_NO_CONTEXT;
}

// As if the style had just been opened; the programs stay.
void SparkLayer::restart() {
    dropFence();
    if (alive() > 0) bursts_.clear();
    cornersStale_ = true;
    places_.reset();
    for (Source& source : sources_) source.emitter.reset();
    sinceProbe_ = 1.0f;
    due_ = false;
}

void SparkLayer::shed() {
    restart();
    depth_.reset();
    small_.reset();
    smallFbo_.reset();
    pack_.reset();
    size_ = {};
}

void SparkLayer::release() {
    shed();
    sparkProgram_.release();
    probeProgram_.release();
    buildWanted_ = true;
    vao_.reset();
    emptyVao_.reset();
    corners_.reset();
    width_ = height_ = 0;
    lastUpdate_ = 0.0;
}

}  // namespace geode::viz
