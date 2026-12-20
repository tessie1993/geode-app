#include "viz/passes/ThingPass.hpp"

#include <algorithm>
#include <cmath>

namespace geode::viz {

bool ThingPass::create(const ShaderSource& assets, StagedPrograms& programs, const std::string& vert, std::string* error) {
    release();
    const auto frag = assets.load("things_frag.glsl", error);
    if (!frag) return false;
    programs.request("things", vert, *frag, [this](GLuint program, const std::string&) { uniforms_.reset(program); });
    return true;
}

void ThingPass::release() {
    target_.release();
    uniforms_.release();
}

void ThingPass::forget() {
    target_.forget();
    uniforms_.forget();
}

void ThingPass::releaseIdle(float wallDt, float idleSeconds) {
    if (!target_.ok()) return;
    idleSeconds_ += wallDt;
    if (idleSeconds_ >= idleSeconds) target_.release();
}

bool ThingPass::run(GLuint sceneTex, int width, int height, float aspect, const things::Packed& packed,
                    const std::array<float, 3 * things::kMaxThings>& colours, GLuint quadVao) {
    if (uniforms_.program() == 0 || sceneTex == 0 || packed.count <= 0 || !target_.ensure(std::max(width, 1), std::max(height, 1))) {
        return false;
    }
    idleSeconds_ = 0.0f;
    glBindFramebuffer(GL_FRAMEBUFFER, target_.fbo());
    // Every pixel is written below: a tile GPU must not load the old contents back first.
    target_.discardContents();
    glViewport(0, 0, target_.width(), target_.height());
    glDisable(GL_BLEND);
    glUseProgram(uniforms_.program());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, sceneTex);
    glUniform1i(uniforms_.loc("uScene"), 0);
    glUniform1f(uniforms_.loc("uAspect"), std::isfinite(aspect) ? std::clamp(aspect, 0.1f, 10.0f) : 1.0f);
    glUniform1i(uniforms_.loc("uCount"), packed.count);
    glUniform4fv(uniforms_.loc("uThing"), packed.count * 3, packed.data.data());
    glUniform3fv(uniforms_.loc("uTint"), packed.count, colours.data());
    glBindVertexArray(quadVao);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
    glBindTexture(GL_TEXTURE_2D, 0);
    return true;
}

}  // namespace geode::viz
