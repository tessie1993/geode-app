#include "viz/passes/BloomPass.hpp"

#include <algorithm>

namespace geode::viz {

bool BloomPass::create(const ShaderSource& assets, StagedPrograms& programs, const std::string& vert, std::string* error) {
    release();
    const struct {
        const char* file;
        OwnedProgram* into;
    } builds[] = {{"bloom_prefilter_frag.glsl", &prefilter_}, {"bloom_down_frag.glsl", &down_}, {"bloom_up_frag.glsl", &up_}};
    for (const auto& build : builds) {
        const auto frag = assets.load(build.file, error);
        if (!frag) return false;
        programs.request("glow", vert, *frag, [into = build.into](GLuint program, const std::string&) { into->reset(program); });
    }
    return true;
}

void BloomPass::release() {
    releaseTargets();
    prefilter_.release();
    down_.release();
    up_.release();
}

void BloomPass::forget() {
    for (auto& level : levels_) level.forget();
    prefilter_.forget();
    down_.forget();
    up_.forget();
}

void BloomPass::releaseTargets() {
    for (auto& level : levels_) level.release();
}

void BloomPass::releaseIdle(float wallDt, float seconds) {
    if (!levels_[0].ok()) return;
    idle_ += wallDt;
    if (idle_ >= seconds) releaseTargets();
}

GLuint BloomPass::run(const Frame& frame, GLuint quadVao) {
    if (prefilter_.program() == 0 || down_.program() == 0 || up_.program() == 0 || frame.texA == 0) return 0;
    int w = std::max(frame.width / 4, 1);
    int h = std::max(frame.height / 4, 1);
    for (auto& level : levels_) {
        if (!level.ensure(w, h)) return 0;
        w = std::max(w / 2, 1);
        h = std::max(h / 2, 1);
    }
    idle_ = 0.0f;

    // Every pixel is written by the pass that targets it (or blended over what this frame just wrote).
    const auto into = [](const Framebuffer& target, bool keep) {
        glBindFramebuffer(GL_FRAMEBUFFER, target.fbo());
        if (!keep) target.discardContents();
        glViewport(0, 0, target.width(), target.height());
    };
    const auto bind = [](int unit, GLuint tex) {
        glActiveTexture(GL_TEXTURE0 + static_cast<GLenum>(unit));
        glBindTexture(GL_TEXTURE_2D, tex);
    };

    glDisable(GL_BLEND);
    glBindVertexArray(quadVao);

    into(levels_[0], false);
    glUseProgram(prefilter_.program());
    bind(2, frame.layerMix > 0.0f && frame.texL != 0 ? frame.texL : frame.texA);
    bind(1, frame.texB != 0 && frame.progress < 1.0f ? frame.texB : frame.texA);
    bind(0, frame.texA);
    prefilter_.set1i(Uniform::uTexA, 0);
    prefilter_.set1i(Uniform::uTexB, 1);
    prefilter_.set1i(Uniform::uTexL, 2);
    prefilter_.set1f(Uniform::uProgress, std::clamp(frame.progress, 0.0f, 1.0f));
    prefilter_.set1f(Uniform::uLayerMix, frame.texL != 0 ? std::clamp(frame.layerMix, 0.0f, 1.0f) : 0.0f);
    prefilter_.set2f(Uniform::uTexel, 1.0f / static_cast<float>(std::max(frame.width, 1)),
                     1.0f / static_cast<float>(std::max(frame.height, 1)));
    glDrawArrays(GL_TRIANGLES, 0, 3);

    const auto blur = [&](OwnedProgram& program, const Framebuffer& from, const Framebuffer& to, bool keep) {
        into(to, keep);
        glUseProgram(program.program());
        bind(0, from.tex());
        program.set1i(Uniform::uSource, 0);
        program.set2f(Uniform::uTexel, 1.0f / static_cast<float>(from.width()), 1.0f / static_cast<float>(from.height()));
        glDrawArrays(GL_TRIANGLES, 0, 3);
    };
    for (int i = 1; i < kLevels; ++i) blur(down_, levels_[static_cast<size_t>(i - 1)], levels_[static_cast<size_t>(i)], false);
    glEnable(GL_BLEND);
    glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    for (int i = kLevels - 1; i > 0; --i) blur(up_, levels_[static_cast<size_t>(i)], levels_[static_cast<size_t>(i - 1)], true);
    glDisable(GL_BLEND);

    glBindVertexArray(0);
    bind(0, 0);
    return levels_[0].tex();
}

}  // namespace geode::viz
