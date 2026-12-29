#include "viz/passes/UpscalePass.hpp"

#include "util/Log.hpp"

namespace geode::viz {

namespace {

constexpr const char* kTag = "GeodeUpscalePass";

// textureGather is GL ES 3.1's; the app runs on 3.0, where the shader fetches the same texels one by one.
bool hasGather() {
    GLint major = 0;
    GLint minor = 0;
    glGetIntegerv(GL_MAJOR_VERSION, &major);
    glGetIntegerv(GL_MINOR_VERSION, &minor);
    return major > 3 || (major == 3 && minor >= 1);
}

// The same shader as GL ES 3.1. A program's two stages must be of one version.
std::string asEs31(const std::string& source, const char* defines) {
    static const std::string kEs30 = "#version 300 es\n";
    if (source.compare(0, kEs30.size(), kEs30) != 0) return source;
    return std::string("#version 310 es\n") + defines + source.substr(kEs30.size());
}

}  // namespace

void UpscalePass::release() {
    program_.release();
    frame_.release();
    requested_ = false;
}

void UpscalePass::request(const ShaderSource& assets, StagedPrograms& programs) {
    requested_ = true;
    std::string error;
    const auto vert = assets.load("fade_vert.glsl", &error);
    const auto frag = vert ? assets.load("upscale_frag.glsl", &error) : vert;
    if (!vert || !frag) {
        GEODE_LOGW(kTag, "sharper upscaling off: %s", error.c_str());
        return;
    }
    const bool gather = hasGather();
    programs.request("upscale", gather ? asEs31(*vert, "") : *vert, gather ? asEs31(*frag, "#define MV_GATHER 1\n") : *frag,
                     [this](GLuint program, const std::string&) { program_.reset(program); });
}

GLuint UpscalePass::beginFrame(const ShaderSource& assets, StagedPrograms& programs, int width, int height) {
    if (!frame_.ensure(width, height)) return 0;
    if (!requested_) request(assets, programs);
    return frame_.fbo();
}

void UpscalePass::draw(GLuint targetFbo, int windowWidth, int windowHeight, GLuint quadVao) {
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_BLEND);
    glBindFramebuffer(GL_FRAMEBUFFER, targetFbo);
    // Every pixel of the target is written: a tile GPU must not load what it held first.
    if (targetFbo == 0) {
        static constexpr GLenum kSurfaceAttachments[] = {GL_COLOR, GL_DEPTH};
        glInvalidateFramebuffer(GL_FRAMEBUFFER, 2, kSurfaceAttachments);
    } else {
        Framebuffer::discardColorAttachments(GL_FRAMEBUFFER, 1);
    }
    if (!sharp()) {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, frame_.fbo());
        glBlitFramebuffer(0, 0, frame_.width(), frame_.height(), 0, 0, windowWidth, windowHeight, GL_COLOR_BUFFER_BIT, GL_LINEAR);
        glBindFramebuffer(GL_FRAMEBUFFER, targetFbo);
        return;
    }
    glViewport(0, 0, windowWidth, windowHeight);
    glUseProgram(program_.program());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, frame_.tex());
    program_.set1i(Uniform::uSrc, 0);
    program_.set2f(Uniform::uStep, 1.0f / static_cast<float>(frame_.width()), 1.0f / static_cast<float>(frame_.height()));
    glBindVertexArray(quadVao);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
    // The next frame draws into this texture.
    glBindTexture(GL_TEXTURE_2D, 0);
}

}  // namespace geode::viz
