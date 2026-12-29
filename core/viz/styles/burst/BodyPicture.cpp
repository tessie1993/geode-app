#include "viz/styles/burst/BodyPicture.hpp"

#include <algorithm>
#include <cmath>

#include "viz/gl/Framebuffer.hpp"

namespace geode::viz::burst {

bool BodyPicture::create(std::string* error) {
    program_.reset(loader_.build("burst_composite_vert.glsl", "burst_composite_frag.glsl", error));
    if (program_.program() == 0) return false;
    emptyVao_.reset(gl_gen::vertexArray());
    return true;
}

void BodyPicture::shed() {
    fbo_.reset();
    colour_.reset();
    depth_.reset();
    width_ = 0;
    height_ = 0;
}

void BodyPicture::release() {
    shed();
    program_.release();
    emptyVao_.reset();
}

bool BodyPicture::ensure(int screenWidth, int screenHeight, int shortSide) {
    const float scale = std::min(static_cast<float>(shortSide) / static_cast<float>(std::min(screenWidth, screenHeight)), 1.0f);
    const int w = std::max(static_cast<int>(std::lround(static_cast<float>(screenWidth) * scale)), 1);
    const int h = std::max(static_cast<int>(std::lround(static_cast<float>(screenHeight) * scale)), 1);
    if (fbo_ && w == width_ && h == height_) return true;
    shed();
    const auto texture = [&](GlTexture& tex, GLint internal, GLenum format, GLenum type, GLint filter) {
        tex.reset(gl_gen::texture());
        glBindTexture(GL_TEXTURE_2D, tex.get());
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glTexImage2D(GL_TEXTURE_2D, 0, internal, w, h, 0, format, type, nullptr);
    };
    glActiveTexture(GL_TEXTURE0);
    texture(colour_, GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE, GL_LINEAR);
    texture(depth_, GL_DEPTH_COMPONENT24, GL_DEPTH_COMPONENT, GL_UNSIGNED_INT, GL_NEAREST);
    glBindTexture(GL_TEXTURE_2D, 0);
    fbo_.reset(gl_gen::framebuffer());
    glBindFramebuffer(GL_FRAMEBUFFER, fbo_.get());
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, colour_.get(), 0);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, depth_.get(), 0);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
        shed();
        return false;
    }
    width_ = w;
    height_ = h;
    return true;
}

void BodyPicture::begin() const {
    glBindFramebuffer(GL_FRAMEBUFFER, fbo_.get());
    glViewport(0, 0, width_, height_);
    glDisable(GL_BLEND);
    glEnable(GL_DEPTH_TEST);
    glDepthFunc(GL_LESS);
    glDepthMask(GL_TRUE);
    glClearColor(0.0f, 0.0f, 0.0f, 0.0f);
    glClearDepthf(1.0f);
    glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
}

void BodyPicture::end() {
    glDisable(GL_DEPTH_TEST);
    glClearColor(0.0f, 0.0f, 0.0f, 1.0f);
}

void BodyPicture::composite(const PaletteTerms& palette, float aspect) {
    if (!fbo_) return;
    glDisable(GL_BLEND);
    glUseProgram(program_.program());
    palette.upload(program_);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, colour_.get());
    program_.set1i(Uniform::uTex, 0);
    program_.set2f(Uniform::uTexel, 1.0f / static_cast<float>(width_), 1.0f / static_cast<float>(height_));
    program_.set1f(Uniform::uAspect, aspect);
    glBindVertexArray(emptyVao_.get());
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
}

}  // namespace geode::viz::burst
