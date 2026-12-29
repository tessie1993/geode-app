#include "viz/flying/FlyPass.hpp"

#include <algorithm>
#include <string>

#include "util/Log.hpp"

namespace geode::viz::flying {

namespace {

constexpr const char* kTag = "FlyPass";

void bindPicture(UniformCache& program, const char* name, GLuint tex) {
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, tex);
    glUniform1i(program.loc(name), 0);
}

void drop(UniformCache& program) {
    if (program.program() != 0) glDeleteProgram(program.program());
    program = UniformCache(0);
}

}  // namespace

void FlyPass::ask() {
    if (asked_) return;
    asked_ = true;
    ticket_ = programs_.requestSet(
        "the flying particles",
        [this] {
            std::string error;
            const GLuint copy = loader_.build("fade_vert.glsl", "fluid_copy_frag.glsl", &error);
            const GLuint fly = loader_.build("flying_vert.glsl", "flying_frag.glsl", &error);
            copy_ = UniformCache(copy);
            fly_ = UniformCache(fly);
            // The picture shows without them on a GPU that refuses one.
            if (copy == 0 || fly == 0) GEODE_LOGW(kTag, "flying particles off on this GPU: %s", error.c_str());
        },
        [this] {
            drop(copy_);
            drop(fly_);
        },
        [this](bool) { ticket_ = 0; });
}

GLuint FlyPass::run(const Plan& plan, const Frame& f) {
    drew_ = false;
    if (!outgoingAsked_) outgoing_.release();
    outgoingAsked_ = false;
    if (!plan.any() || f.picture == 0) {
        idle_ = std::min(idle_ + std::max(f.wallDt, 0.0f), kIdleSeconds);
        if (idle_ >= kIdleSeconds) target_.release();
        return f.picture;
    }
    idle_ = 0.0f;
    ask();
    if (ticket_ != 0 || copy_.program() == 0 || fly_.program() == 0) return f.picture;
    if (!target_.ensure(std::max(f.width, 1), std::max(f.height, 1))) return f.picture;
    clock_.step(plan, f.dt);
    plan_ = plan;
    frame_ = f;
    draw(f.picture, target_);
    drew_ = true;
    return target_.tex();
}

GLuint FlyPass::over(GLuint picture) {
    if (!drew_ || picture == 0) return picture;
    outgoingAsked_ = true;
    if (!outgoing_.ensure(target_.width(), target_.height())) return picture;
    draw(picture, outgoing_);
    return outgoing_.tex();
}

void FlyPass::draw(GLuint picture, Framebuffer& target) {
    glBindFramebuffer(GL_FRAMEBUFFER, target.fbo());
    target.discardContents();
    glViewport(0, 0, target.width(), target.height());
    glDisable(GL_BLEND);
    glBindVertexArray(frame_.quadVao);
    glUseProgram(copy_.program());
    bindPicture(copy_, "uTexture", picture);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    // Screened on, so the frame stops at white however many overlap.
    glEnable(GL_BLEND);
    glBlendFuncSeparate(GL_ONE, GL_ONE_MINUS_SRC_COLOR, GL_ZERO, GL_ONE);
    glUseProgram(fly_.program());
    bindPicture(fly_, "uStyle", picture);
    glUniform2f(fly_.loc("uSize"), static_cast<float>(target.width()), static_cast<float>(target.height()));
    glUniform3f(fly_.loc("uAt"), clock_.travel, clock_.rise, clock_.wind);
    glUniform3f(fly_.loc("uRate"), plan_.travel, plan_.rise, kWindRate);
    glUniform2f(fly_.loc("uPush"), clock_.push, clock_.pushRate);
    // Swirl, the shutter in seconds, the size, the whole effect's mix.
    glUniform4f(fly_.loc("uLook"), plan_.swirl, plan_.shutter, plan_.size, plan_.mix);
    glUniform1f(fly_.loc("uCount"), plan_.exact);
    glDrawArraysInstanced(GL_TRIANGLE_STRIP, 0, 4, plan_.count);
    glDisable(GL_BLEND);
    glBindVertexArray(0);
}

void FlyPass::releaseTargets() {
    target_.release();
    outgoing_.release();
    drew_ = false;
}

void FlyPass::release() {
    programs_.cancel(ticket_);
    ticket_ = 0;
    asked_ = false;
    releaseTargets();
    drop(copy_);
    drop(fly_);
}

}  // namespace geode::viz::flying
