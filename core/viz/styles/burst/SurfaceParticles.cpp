#include "viz/styles/burst/SurfaceParticles.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

namespace geode::viz::burst {

namespace {

void bindTexture(int unit, GLenum target, GLuint texture) {
    glActiveTexture(GL_TEXTURE0 + static_cast<GLenum>(unit));
    glBindTexture(target, texture);
}

GLuint newTexture(GLenum target, GLint filter) {
    GLuint name = 0;
    glGenTextures(1, &name);
    glBindTexture(target, name);
    glTexParameteri(target, GL_TEXTURE_MIN_FILTER, filter);
    glTexParameteri(target, GL_TEXTURE_MAG_FILTER, filter);
    glTexParameteri(target, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(target, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    if (target == GL_TEXTURE_3D) glTexParameteri(target, GL_TEXTURE_WRAP_R, GL_CLAMP_TO_EDGE);
    return name;
}

}  // namespace

View View::around(const CameraPose& c, float yaw, float pitch, float radius, const Vec3& at, float aspect) {
    const float ca = std::cos(yaw), sa = std::sin(yaw);
    const auto turn = [&](const std::array<float, 3>& v) { return Vec3{ca * v[0] + sa * v[2], v[1], -sa * v[0] + ca * v[2]}; };
    const Vec3 right = turn(c.right), up = turn(c.up), fwd = turn(c.fwd);
    const float cp = std::cos(pitch), sp = std::sin(pitch);
    View v;
    v.aspect = aspect;
    v.focal = c.focal;
    for (size_t i = 0; i < 3; ++i) {
        const float ahead = cp * fwd[i] - sp * up[i];
        v.eye[i] = at[i] - ahead * radius;
        v.basis[i] = right[i];
        v.basis[3 + i] = cp * up[i] + sp * fwd[i];
        v.basis[6 + i] = ahead;
    }
    constexpr float n = kNear, f = kFar;
    v.clip[0] = c.focal / aspect;
    v.clip[5] = c.focal;
    v.clip[10] = (f + n) / (f - n);
    v.clip[11] = 1.0f;
    v.clip[14] = -2.0f * f * n / (f - n);
    return v;
}

void View::upload(UniformCache& to) const {
    glUniform3fv(to.loc("uEye"), 1, eye.data());
    glUniformMatrix3fv(to.loc("uBasis"), 1, GL_FALSE, basis.data());
    glUniformMatrix4fv(to.loc("uClip"), 1, GL_FALSE, clip.data());
}

PaletteTerms PaletteTerms::of(const SceneParams& p) {
    PaletteTerms t;
    t.base = p.paletteBase();
    t.range = p.paletteRange();
    t.hueRange = p.hueRange;
    // Hue shift itself is the composite's, which turns the finished picture's hue (Scene::finishesItself).
    t.shift = p.paletteShift;
    t.stopCount = p.paletteStopCount();
    const auto stops = p.paletteStops();
    for (int i = 0; i < t.stopCount; ++i) {
        t.packed[static_cast<size_t>(i)] = stops[static_cast<size_t>(i)];
        const colour::Rgb c = colour::unpack(stops[static_cast<size_t>(i)]);
        t.stops[static_cast<size_t>(3 * i)] = c.r;
        t.stops[static_cast<size_t>(3 * i + 1)] = c.g;
        t.stops[static_cast<size_t>(3 * i + 2)] = c.b;
    }
    return t;
}

void PaletteTerms::upload(UniformCache& to) const {
    to.set1f(Uniform::uPalBase, base);
    to.set1f(Uniform::uPalRange, range);
    to.set1f(Uniform::uHueRange, hueRange);
    to.set1f(Uniform::uColorShift, shift);
    to.set1f(Uniform::uPalStopCount, static_cast<float>(stopCount));
    to.setFloats(Uniform::uPalStops, 3, to.arrayCount(Uniform::uPalStops, colour::kMaxStops), stops.data());
}

colour::Rgb PaletteTerms::at(float t) const {
    const float along = t * hueRange + shift;
    if (stopCount > 0) return colour::ramp(packed.data(), stopCount, along);
    return colour::procedural(base + shift, range * hueRange, t);
}

bool SurfaceParticles::create(std::string* error) {
    release();
    update_.reset(loader_.build("quad_vert.glsl", "burst_particle_update_frag.glsl", error));
    if (update_.program() == 0) return false;
    draw_.reset(loader_.build("burst_particle_vert.glsl", "burst_particle_frag.glsl", error));
    if (draw_.program() == 0) {
        release();
        return false;
    }
    GLuint vao = 0;
    glGenVertexArrays(1, &vao);
    vao_.reset(vao);

    births_.reset(newTexture(GL_TEXTURE_2D, GL_NEAREST));
    glBindTexture(GL_TEXTURE_2D, 0);
    body_.reset(newTexture(GL_TEXTURE_3D, GL_LINEAR));
    glBindTexture(GL_TEXTURE_3D, 0);
    return true;
}

void SurfaceParticles::setSurface(const DotSurface& surface) {
    if (surface.births.empty()) return;
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, births_.get());
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA32F, DotSurface::kBirthSide, 2 * DotSurface::kBirthSide, 0, GL_RGBA, GL_FLOAT, surface.births.data());
    glBindTexture(GL_TEXTURE_2D, 0);
    glBindTexture(GL_TEXTURE_3D, body_.get());
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    glTexImage3D(GL_TEXTURE_3D, 0, GL_R8, DotSurface::kBodyRes, DotSurface::kBodyRes, DotSurface::kBodyRes, 0, GL_RED, GL_UNSIGNED_BYTE,
                 surface.body.data());
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    glBindTexture(GL_TEXTURE_3D, 0);
    surfaced_ = true;
}

bool SurfaceParticles::setSide(int side, const fluid::Formats& formats) {
    if (state_ && side_ == side) return true;
    const fluid::TexFormat format = formats.hasRgba32 ? formats.rgba32 : formats.rgba;
    // Cleared to 0 as it is made, and a lifetime of 0 is a dot never born: there is nothing to seed.
    auto next = std::make_unique<fluid::DoubleMrt>(side, side, format, format);
    next->create();
    if (!next->ok()) {
        next->release();
        return false;
    }
    if (state_) state_->release();
    state_ = std::move(next);
    side_ = side;
    fine_ = formats.hasRgba32;
    owed_ = 0.0;
    return true;
}

void SurfaceParticles::step(float dt, const Levels& levels, const Motion& motion) {
    if (!available() || !(dt > 0.0f)) return;
    std::array<float, 4> lengths{};
    int steps = 0;
    if (fine_) {
        steps = std::clamp(static_cast<int>(std::ceil(dt / kLongestStep - 0.05f)), 1, 4);
        lengths.fill(std::min(dt / static_cast<float>(steps), 2.0f * kLongestStep));
    } else {
        owed_ += static_cast<double>(dt);
        int ticks = static_cast<int>(std::min(owed_ / kTick, 1.0e6));
        owed_ -= ticks * kTick;
        ticks = std::min(ticks, 16);
        steps = std::min((ticks + 1) / 2, 4);
        for (int i = 0; i < steps; ++i) lengths[static_cast<size_t>(i)] = static_cast<float>((ticks + i) / steps * kTick);
    }
    if (steps == 0 || !state_->ensureWrite()) return;

    glDisable(GL_BLEND);
    glDisable(GL_DEPTH_TEST);
    glUseProgram(update_.program());
    glBindVertexArray(vao_.get());
    glViewport(0, 0, side_, side_);
    bindTexture(2, GL_TEXTURE_2D, births_.get());
    bindTexture(3, GL_TEXTURE_3D, body_.get());
    update_.set1i(Uniform::uState, 0);
    update_.set1i(Uniform::uMeta, 1);
    glUniform1i(update_.loc("uBirthTex"), 2);
    glUniform1i(update_.loc("uBodyTex"), 3);
    glUniform2f(update_.loc("uBodyRange"), DotSurface::kBodyLo, DotSurface::kBodyHi);
    glUniform1fv(update_.loc("uLevels"), kBands, levels.data());
    glUniform1f(update_.loc("uReach"), motion.reach);
    glUniform1f(update_.loc("uRate"), std::max(motion.rate, 0.0f));
    update_.set1f(Uniform::uThreshold, std::max(motion.threshold, 1e-3f));
    glUniform1f(update_.loc("uSpeed"), motion.speed);
    update_.set1f(Uniform::uLife, std::clamp(motion.life, 0.2f, 24.0f));
    update_.set1f(Uniform::uDrag, std::max(motion.drag, 0.05f));
    for (int i = 0; i < steps; ++i) {
        const float h = lengths[static_cast<size_t>(i)];
        update_.set1f(Uniform::uDt, h);
        // The stirring noise repeats after 256 of its cells (burst_particle_update_frag's lattice), and so does its drift.
        stirPhase_ = std::fmod(stirPhase_ + static_cast<double>(h) * 0.22, 25600.0);
        ++stepIndex_;
        glUniform1ui(update_.loc("uStepIndex"), stepIndex_);
        glUniform4f(update_.loc("uStir"), motion.stir, motion.stirFrequency, static_cast<float>(stirPhase_), motion.rise);
        // No surface yet, so nothing is alive: the clock alone goes on.
        if (!surfaced_) continue;
        bindTexture(0, GL_TEXTURE_2D, state_->read().texA());
        bindTexture(1, GL_TEXTURE_2D, state_->read().texB());
        glBindFramebuffer(GL_FRAMEBUFFER, state_->write().fbo());
        state_->write().discardContents();
        glDrawArrays(GL_TRIANGLES, 0, 3);
        state_->swap();
    }
    glBindVertexArray(0);
    bindTexture(3, GL_TEXTURE_3D, 0);
    glActiveTexture(GL_TEXTURE0);
}

void SurfaceParticles::draw(const View& view, const PaletteTerms& palette, const Look& look, const Body& body, int width, int height) {
    if (!available() || !surfaced_) return;
    glDisable(GL_DEPTH_TEST);
    glEnable(GL_BLEND);
    glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    glUseProgram(draw_.program());
    glBindVertexArray(vao_.get());
    bindTexture(0, GL_TEXTURE_2D, state_->read().texA());
    bindTexture(1, GL_TEXTURE_2D, state_->read().texB());
    bindTexture(2, GL_TEXTURE_2D, body.depth);
    draw_.set1i(Uniform::uState, 0);
    draw_.set1i(Uniform::uMeta, 1);
    glUniform1i(draw_.loc("uDepthTex"), 2);
    glUniform4f(draw_.loc("uDepthTerms"), View::kNear * View::kFar, View::kFar, View::kFar - View::kNear, body.depth != 0 ? 1.0f : 0.0f);
    glUniform1i(draw_.loc("uSide"), side_);
    glUniform1f(draw_.loc("uOwed"), static_cast<float>(owed_));
    view.upload(draw_);
    palette.upload(draw_);
    draw_.set2f(Uniform::uViewport, static_cast<float>(std::max(width, 1)), static_cast<float>(std::max(height, 1)));
    draw_.set1f(Uniform::uPointScale, look.size * view.focal * 0.5f * static_cast<float>(std::max(height, 1)));
    glUniform1f(draw_.loc("uMaxRadius"), std::max(look.maxRadiusPx, 1.0f));
    draw_.set1f(Uniform::uShape, look.shape);
    draw_.set1f(Uniform::uGlow, look.glow);
    draw_.set1f(Uniform::uBrightness, look.brightness);
    glDrawArrays(GL_POINTS, 0, side_ * side_);
    glBindVertexArray(0);
    bindTexture(2, GL_TEXTURE_2D, 0);
    glActiveTexture(GL_TEXTURE0);
    glDisable(GL_BLEND);
}

void SurfaceParticles::release() {
    if (state_) state_->release();
    state_.reset();
    side_ = 0;
    update_.release();
    draw_.release();
    births_.reset();
    body_.reset();
    surfaced_ = false;
    vao_.reset();
    stepIndex_ = 0;
    owed_ = 0.0;
    stirPhase_ = 0.0;
}

}  // namespace geode::viz::burst
