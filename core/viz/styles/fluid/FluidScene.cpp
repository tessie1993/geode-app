#include "viz/styles/fluid/FluidScene.hpp"

#include <algorithm>
#include <cmath>

#include "viz/styles/shared/LiveSignal.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/styles/fluid/FluidMath.hpp"
#include "viz/styles/fluid/FluidQuality.hpp"

namespace geode::viz {

void FluidScene::init() {
    sim_.onShaderError = [this](const std::string& m) { host_.onShaderError(m); };
    sim_.offscreen = host_.offscreen;
    sim_.setTemperature(style_.buoyancy > 0.0f);
    sim_.create();
    choreography_.reset();
    if (sim_.available()) {
        look_.create(sim_.texFormats(), style_.look);
        appliedTier_ = -1;
        appliedParticleSide_ = 0;
        applyQualityTier();
    } else if (!sim_.texFormats().ok) {
        // Only the format probe failing means half floats. A shader the driver
        // rejected also leaves the sim unavailable, but create() has already
        // reported that error, and this message would overwrite it.
        host_.onShaderError("Fluid style unavailable: this GPU can't render half-float buffers");
    }
}

void FluidScene::resize(int width, int height) {
    if (sim_.resize(width, height)) particles_.invalidateSeed();
    look_.resize(width, height);
}

void FluidScene::onApplyQualityTier(int index, bool userChanged) {
    const auto& tier = fluid::quality::tier(index);
    sim_.applyResolution(tier.simRes, tier.dyeRes);
    sim_.macCormack = tier.macCormack;
    particles_.maxStretch = tier.maxStretch;
    const bool recreateParticles = appliedParticleSide_ == 0 || (userChanged && appliedParticleSide_ != tier.particleSide);
    if (recreateParticles) {
        appliedParticleSide_ = tier.particleSide;
        particles_.create(tier.particleSide * tier.particleSide, sim_.texFormats());
    }
}

GeodeSoundFrame FluidScene::idleFeatures(float dt) {
    idlePhase_ = std::fmod(idlePhase_ + dt, kIdleWrapSeconds);
    const float t = idlePhase_;
    const float bass = 0.18f + 0.12f * std::sin(t * 0.7f);
    const float mid = 0.15f + 0.10f * std::sin(t * 1.1f + 1.7f);
    const float treble = 0.05f + 0.04f * std::sin(t * 1.9f + 3.1f);
    fillIdleBands(t, 0.08f);
    return idleAudioFeatures(bass, mid, treble, 0.2f);
}

void FluidScene::simulate() {
    if (!sim_.available()) return;
    resetFrameState();
    const SceneParams& p = params_;
    const GeodeSoundFrame f = scaledFeatures();

    applyQualityTier();

    const float energy = std::clamp(f.rms, 0.0f, 1.0f);
    const float pcmKick = std::clamp(pcmStrike_, 0.0f, 1.0f);
    sim_.pressureIterations = std::clamp(p.fluidIterations, 8, 40);
    sim_.pressureDamp = std::clamp(p.fluidPressure, 0.0f, 1.0f);
    // The style's multipliers sit on the user's values, inside the same clamps.
    sim_.velocityDissipation = std::clamp(p.fluidVelocityDissipation * style_.velocityDissipation, 0.0f, 4.0f);
    sim_.curlStrength = fluid::math::curlStrength(p.fluidCurl, style_.curl, p.fluidCurlAudio, live::mid(f), pcmKick);
    sim_.densityDissipation =
        std::clamp(p.fluidDensityDissipation * style_.densityDissipation, 0.0f, 4.0f) * (1.0f + p.fluidFadeAudio * (1.0f - energy));
    sim_.chromaticAging = std::clamp(p.fluidChromaticAging, 0.0f, 1.0f);
    sim_.audioBass = live::bass(f);
    sim_.audioMid = live::mid(f);
    sim_.audioTreble = live::treble(f);
    sim_.audioEnergy = energy;
    sim_.audioBeat = live::hit(f);
    sim_.timeSeconds = time_;
    sim_.dyeOn = p.fluidDyeEnabled;
    // The couplings this engine added, each a blend of the sound frame (FluidMath Drives).
    const fluid::math::Drives drive = fluid::math::drives(f);
    // The whole frame's time (#383): the sim splits it into stable steps itself. Live, at most
    // fluid::math::kLiveMaxSubsteps of them, so a slow frame does not cost the sim more.
    const bool exporting = host_.offscreen && host_.offscreen();
    const float simDt = exporting ? fluid::math::frameSimDt(lastDt_) : fluid::math::liveFrameSimDt(lastDt_);
    const float dtDrive = simDt;
    sim_.heat = fluid::math::heatInjection(drive.heat, style_.heat, dtDrive);
    sim_.buoyancy = style_.buoyancy * drive.buoyancy;
    sim_.cooling = style_.cooling;
    particles_.stir = 0.2f * drive.particleStir;
    stirPhase_ = std::fmod(stirPhase_ + dtDrive * (0.4f + 1.6f * drive.stirRate), kIdleWrapSeconds);
    particles_.stirTime = stirPhase_;
    particles_.stretchSeconds = drive.streak / 60.0f;

    configureChoreography();
    emitters_.applyParams(p);
    emitters_.splatRadius = std::clamp(emitters_.splatRadius * style_.splatRadius, 0.02f, 0.4f);
    emitters_.paletteCycleSpeed = hue::paletteCycleSpeed(p.fluidPaletteCycleSpeed);
    emitters_.forceScale = std::clamp(p.fluidSplatForce * style_.splatForce, 0.0f, 3.0f) * (1.0f + pcmKick * 0.5f);
    const float hueBase = hue::base(p.paletteBase()) + style_.hueOffset;
    const float hueSpan = hue::span(p.hueRange, p.paletteRange());
    choreography_.tick(f, simDt, sim_.aspect());
    emitters_.fieldSet = host_.fieldSet ? host_.fieldSet() : nullptr;
    emitters_.tick(f, simDt, sim_.aspect(), hueBase, hueSpan, splats_);
    for (const auto& s : splats_) sim_.queueSplat(s);
    sim_.step(simDt);
    if (particles_.available() && p.fluidParticlesEnabled) {
        applyChoreographyTo(particles_, sim_.aspect());
        particles_.step(simDt, sim_.velocityTex(), sim_.aspect(), sim_.flowScale(), time_);
    }
    look_.bloomIntensity = std::clamp(p.fluidBloomIntensity * style_.bloom, 0.1f, 2.0f) * (0.6f + p.fluidBloomAudio * energy);
    look_.timeSeconds = time_;
    look_.audio = {live::bass(f), live::mid(f), live::treble(f), energy};
    look_.lookHue = hueBase;
    look_.bloomThreshold = std::clamp(p.fluidBloomThreshold, 0.0f, 1.0f);
    look_.sunraysWeight = std::clamp(p.fluidSunraysWeight, 0.3f, 1.0f);
    if (p.fluidDyeEnabled) look_.process(sim_.dyeTex(), p.fluidBloom, p.fluidSunrays);
    hasPending_ = false;
    simulated_ = true;
}

void FluidScene::draw(float timeSeconds) {
    if (!sim_.available()) return;
    saveGlState();
    if (!simulated_) simulate();
    simulated_ = false;
    const SceneParams& p = params_;
    const float hueBase = hue::base(p.paletteBase()) + style_.hueOffset;
    const float hueSpan = hue::span(p.hueRange, p.paletteRange());

    restoreFramebufferAndViewport();
    if (p.fluidDyeEnabled) {
        if (look_.available()) {
            look_.drawDisplay(sim_.dyeTex(), p.fluidShading, p.fluidBloom, p.fluidSunrays, std::max(savedViewportWidth(), 1),
                              std::max(savedViewportHeight(), 1), sim_.temperatureTex());
        } else {
            sim_.drawDisplay();
        }
    }
    if (particles_.available() && p.fluidParticlesEnabled) {
        particles_.draw(sim_.aspect(), savedViewportWidth(), savedViewportHeight(), (1.5f * std::clamp(p.particleSize, 0.2f, 3.0f)) * viewportDpiScale(), hueBase, hueSpan,
                        0.55f * std::clamp(p.fluidParticleBrightness, 0.0f, 2.0f) * (0.3f + std::clamp(p.density, 0.0f, 1.5f)),
                        static_cast<float>(p.particleShape), particle_look::glow(p.bloom), timeSeconds);
    }
    restoreBlend();
}

void FluidScene::release() {
    particles_.release();
    look_.release();
    sim_.release();
    appliedTier_ = -1;
    appliedParticleSide_ = 0;
}

}  // namespace geode::viz
