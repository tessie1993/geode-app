#include "viz/passes/DivePass.hpp"

#include <algorithm>

namespace geode::viz {

bool DivePass::create(const ShaderSource& assets, StagedPrograms& programs, const std::string& vert, std::string* error) {
    release();
    const auto frag = assets.load("dive_frag.glsl", error);
    if (!frag) return false;
    programs.request("endless zoom", vert, *frag, [this](GLuint program, const std::string&) { uniforms_.reset(program); });
    return true;
}

void DivePass::release() {
    target_.release();
    uniforms_.release();
}

void DivePass::forget() {
    target_.forget();
    uniforms_.forget();
}

GLuint DivePass::run(GLuint sceneTex, int srcWidth, int srcHeight, int width, int height, float phase, float mix,
                     const endless::tunnel::Look& look, GLuint quadVao) {
    if (uniforms_.program() == 0 || sceneTex == 0 || !target_.ensure(std::max(width, 1), std::max(height, 1))) return 0;
    glBindFramebuffer(GL_FRAMEBUFFER, target_.fbo());
    // Every pixel is written below: a tile GPU must not load the old contents back first.
    target_.discardContents();
    glViewport(0, 0, target_.width(), target_.height());
    glDisable(GL_BLEND);
    glUseProgram(uniforms_.program());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, sceneTex);
    uniforms_.set1i(Uniform::uScene, 0);
    uniforms_.set2f(Uniform::uTexel, 1.0f / static_cast<float>(std::max(srcWidth, 1)),
                1.0f / static_cast<float>(std::max(srcHeight, 1)));
    uniforms_.set1f(Uniform::uPhase, phase);
    uniforms_.set1f(Uniform::uMix, mix);
    uniforms_.set1f(Uniform::uAspect, look.aspect);
    uniforms_.set1i(Uniform::uInner, look.inner);
    uniforms_.set1i(Uniform::uBase, look.base);
    uniforms_.set1f(Uniform::uStep, look.step);
    uniforms_.set1f(Uniform::uTwist, look.twist);
    uniforms_.set2f(Uniform::uCentre, look.cx, look.cy);
    uniforms_.set1f(Uniform::uShape, look.shape);
    uniforms_.set1f(Uniform::uBlend, look.blend);
    uniforms_.set1f(Uniform::uFog, look.fog);
    uniforms_.set1f(Uniform::uLens, look.lens);
    glBindVertexArray(quadVao);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
    glBindTexture(GL_TEXTURE_2D, 0);
    return target_.tex();
}

}  // namespace geode::viz
