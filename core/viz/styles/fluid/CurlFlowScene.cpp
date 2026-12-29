#include "viz/styles/fluid/CurlFlowScene.hpp"

#include <algorithm>
#include <cmath>

#include "viz/styles/shared/LiveSignal.hpp"
#include "viz/styles/fluid/FluidMath.hpp"
#include "viz/styles/fluid/FluidQuality.hpp"

namespace geode::viz {

void CurlFlowScene::init() {
    release();
    formats_ = fluid::probeFormats();
    available_ = formats_.ok;
    if (!available_) {
        host_.onShaderError("Curl Flow unavailable: this GPU can't render half-float buffers");
        return;
    }
    choreography_.reset();
    quad_.create();
    std::string error;
    const GLuint program = loader_.build("fluid_base_vert.glsl", "curl_field_frag.glsl", &error);
    if (program == 0) {
        host_.onShaderError("Curl Flow unavailable on this GPU: " + error);
        release();
        return;
    }
    fieldUniforms_ = UniformCache(program);
    appliedTier_ = -1;
    applyQualityTier();
    if (!particles_.available()) {
        host_.onShaderError("Curl Flow unavailable: this GPU refused the particle state buffers");
        release();
    }
}

void CurlFlowScene::onApplyQualityTier(int index, bool userChanged) {
    (void) userChanged;
    const auto& tier = fluid::quality::tier(index);
    const int count = tier.curlParticleSide * tier.curlParticleSide;
    particles_.maxStretch = tier.maxStretch;
    if (count == particleCount_ && particles_.available()) return;
    particles_.create(count, formats_);
    particleCount_ = count;
    if (!particles_.available() && count > fluid::curl::kRefParticles) {
        // A big state texture refused: fall back to the population this style shipped with.
        particles_.create(fluid::curl::kRefParticles, formats_);
        particleCount_ = fluid::curl::kRefParticles;
    }
}

void CurlFlowScene::resize(int width, int height) {
    if (!available_) return;
    aspect_ = static_cast<float>(width) / static_cast<float>(std::max(height, 1));
    if (field_) field_->release();
    const auto [fw, fh] = fluid::resolution(96, width, height);
    field_.emplace(fw, fh, formats_.rg, true);
    field_->create();
    if (!field_->ok()) {
        field_->release();
        field_.reset();
        host_.onShaderError("Curl Flow unavailable: this GPU refused the flow-field buffer");
    }
    particles_.invalidateSeed();
}

void CurlFlowScene::update(const GeodeSoundFrame& features, float dt) {
    pending_ = features;
    hasPending_ = true;
    // The whole frame's time, as FluidScene takes it (#383), in one step: the field is rebuilt every frame, not solved.
    const bool exporting = host_.offscreen && host_.offscreen();
    lastDt_ = exporting ? fluid::math::frameSimDt(dt) : fluid::math::liveFrameSimDt(dt);
    pcmKick_ = std::clamp(tickPcm(dt), 0.0f, 1.0f);
}

void CurlFlowScene::simulate() {
    if (!available_ || !field_) return;
    const fluid::Fbo& fld = *field_;
    applyQualityTier();
    simulated_ = true;

    if (particles_.available() && hasPending_) {
        const GeodeSoundFrame& f = pending_;
        wallTime_ = std::fmod(wallTime_ + lastDt_, kWallWrapSeconds);
        // No hit of its own: the field's swell and the particles' flare on every hit (the hit times the
        // retired beat-response slot) were hidden hit reactions and are gone.
        noiseTime_ = std::fmod(noiseTime_ + lastDt_ * (0.15f + live::mid(f) * 1.4f) * fluid::Choreography::sceneSpeed(params_.speed), kNoiseWrapSeconds);

        configureChoreography();
        choreography_.tick(f, lastDt_, aspect_);

        glDisable(GL_BLEND);
        quad_.bind();
        glUseProgram(fieldUniforms_.program());
        glUniform2f(fieldUniforms_.loc(Uniform::uInvRes), 1.0f / static_cast<float>(fld.width()), 1.0f / static_cast<float>(fld.height()));
        glUniform1f(fieldUniforms_.loc(Uniform::uAspect), aspect_);
        glUniform1f(fieldUniforms_.loc(Uniform::uTime), noiseTime_);
        glUniform1f(fieldUniforms_.loc(Uniform::uFreq), 1.2f * (0.6f + std::clamp(params_.turbulence, 0.0f, 1.5f) * (1.4f / 1.5f)));
        glUniform1f(fieldUniforms_.loc(Uniform::uDetail), std::clamp(live::treble(f) * 3.0f + pcmKick_ * 0.8f, 0.0f, 1.5f));
        glUniform1f(fieldUniforms_.loc(Uniform::uAmp), fluid::curl::fieldAmp(params_.audioDrive) * (1.0f + pcmKick_ * 0.35f));
        glUniform2f(fieldUniforms_.loc(Uniform::uPeriod), 0.0f, 0.0f);
        glBindFramebuffer(GL_FRAMEBUFFER, fld.fbo());
        // The field is rebuilt from noise every audio frame, so nothing carries over: discard, then fill.
        fld.discardContents();
        glViewport(0, 0, fld.width(), fld.height());
        glDrawArrays(GL_TRIANGLES, 0, 3);
        quad_.unbind();

        applyChoreographyTo(particles_, aspect_);
        particles_.step(lastDt_, fld.tex(), aspect_, 1.0f, wallTime_);
        hasPending_ = false;
    }
}

void CurlFlowScene::draw(float timeSeconds) {
    (void) timeSeconds;
    if (!available_ || !field_) return;
    saveFramebufferAndViewport();
    if (!simulated_) simulate();
    simulated_ = false;
    restoreFramebufferAndViewport();
    // The tier's population and the shipped fallback were both refused: draw nothing, cleanly.
    if (!particles_.available()) return;
    particles_.draw(aspect_, savedViewportWidth(), savedViewportHeight(), std::clamp(params_.particleSize, 0.4f, 4.0f) * viewportDpiScale(), params_.paletteBase(),
                    hue::span(params_.hueRange, params_.paletteRange()),
                    fluid::curl::kBaseBrightness * fluid::math::particleExposure(particleCount_, fluid::curl::kRefParticles),
                    static_cast<float>(params_.particleShape), particle_look::glow(params_.bloom), wallTime_);
}

float CurlFlowScene::trailRetention(const SceneParams& params) const { return fluid::curl::retention(params.trailLength, params.trails); }

void CurlFlowScene::release() {
    particles_.release();
    particleCount_ = 0;
    if (field_) field_->release();
    field_.reset();
    if (fieldUniforms_.program() != 0) glDeleteProgram(fieldUniforms_.program());
    fieldUniforms_ = UniformCache(0);
    quad_.release();
    available_ = false;
}

}  // namespace geode::viz
