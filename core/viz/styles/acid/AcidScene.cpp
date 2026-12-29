#include "viz/styles/acid/AcidScene.hpp"

#include <algorithm>
#include <array>
#include <cmath>

#include "viz/styles/shared/LiveSignal.hpp"
#include "viz/styles/shared/LoopStep.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/gl/SceneTarget.hpp"

namespace geode::viz {

namespace {

// lib_relief's looks (RELIEF_* in lib_relief.glsl); the show pass takes them as ints.
enum ReliefLook : int { kSatin = 0, kGlass = 1, kChrome = 2, kNeon = 3, kTerra = 4, kMembrane = 5, kNebula = 6 };

constexpr int kRecipes = 10;

// What a hard cut switches each recipe to: a neighbour that keeps the style's character (the TV's
// liquid fold becomes a mirror room, the well becomes a spiral throat, the two glitch recipes swap)
// so a new section reads as the same style turning a corner, not as a different style.
constexpr std::array<int, kRecipes> kAltMode = {8, 3, 8, 1, 9, 6, 5, 2, 2, 4};
// Each recipe's two materials, alternating on hard cuts (lib_relief's reliefLook, on the same
// parity of the cut count as kAltMode, so the recipe and the material turn together).
constexpr std::array<int, kRecipes> kLookBase = {kNeon, kGlass, kChrome, kMembrane, kGlass, kNeon, kTerra, kChrome, kChrome, kSatin};
constexpr std::array<int, kRecipes> kLookAlt = {kChrome, kMembrane, kNeon, kNebula, kSatin, kTerra, kNeon, kNebula, kGlass, kMembrane};
// Relief thickness in uv: the tunnels (well, droste) carve deepest, the CRT and glitch recipes stay
// shallow so their scanlines and blocks keep their edges.
constexpr std::array<float, kRecipes> kDepth = {0.05f, 0.07f, 0.055f, 0.07f, 0.05f, 0.04f, 0.035f, 0.055f, 0.06f, 0.05f};

size_t recipeIndex(int mode) { return static_cast<size_t>(std::clamp(mode, 0, kRecipes - 1)); }

float finiteOr(float v, float fallback) { return std::isfinite(v) ? v : fallback; }

// Exponential ease toward a target at `rate` per second.
float ease(float current, float target, float rate, float dt) { return current + (target - current) * std::min(rate * dt, 1.0f); }

float hash01(float n) {
    const float x = std::sin(n * 12.9898f) * 43758.5453f;
    return x - std::floor(x);
}

}  // namespace

int AcidScene::altMode(int mode) { return kAltMode[recipeIndex(mode)]; }
int AcidScene::lookBase(int mode) { return kLookBase[recipeIndex(mode)]; }
int AcidScene::lookAlt(int mode) { return kLookAlt[recipeIndex(mode)]; }
float AcidScene::reliefDepth(int mode) { return kDepth[recipeIndex(mode)]; }

void AcidScene::init() {
    step_ = UniformCache(0);
    show_ = UniformCache(0);
    vao_ = 0;
    programOk_ = false;
    state_.reset();
    std::string error;
    const std::string quad = loader_.source("quad_vert.glsl", &error);
    const GLuint step = loader_.buildSource(quad, loader_.source("acid_step_frag.glsl", &error), &error);
    if (step == 0) {
        host_.onShaderError("Morphing unavailable on this GPU: " + error);
        return;
    }
    step_ = UniformCache(step);
    const GLuint show = loader_.buildSource(quad, loader_.source("acid_show_frag.glsl", &error), &error);
    if (show == 0) {
        host_.onShaderError("Morphing unavailable on this GPU: " + error);
        return;
    }
    show_ = UniformCache(show);
    glGenVertexArrays(1, &vao_);
    sound_.init();
    programOk_ = true;
}

void AcidScene::resize(int width, int height) {
    width_ = std::max(width, 1);
    height_ = std::max(height, 1);
    if (state_) state_->release();
    state_.reset();
}

void AcidScene::update(const GeodeSoundFrame& features, float dt) {
    lastDt_ = dt;
    pcmStrike_ = pcmPulse_.tick(dt);
    sound_.step(features, dt);
    conduct(features, std::clamp(dt, 0.0f, 1.0f / 15.0f));
    last_ = features;
}

fluid::DoubleFbo* AcidScene::ensureState() {
    if (state_) return &*state_;
    const auto [w, h] = fluid::resolution(kSimRes, width_, height_);
    state_.emplace(w, h, fluid::kRgba8, true);
    state_->create();
    stepped_ = false;
    if (state_->ok()) return &*state_;
    state_->release();
    state_.reset();
    return nullptr;
}

// The musical state of the loop, stepped once per sound frame. Everything kept here is an eased
// value or a counter, so the draw can read it once per rendered frame without losing a one-frame
// trigger, even when two updates land before a draw.
void AcidScene::conduct(const GeodeSoundFrame& f, float dt) {
    const SceneParams& p = params_;
    const float speed = std::clamp(p.speed, 0.05f, 4.0f);

    envBass_ = slewEnvelope(envBass_, clampedBand(live::bass(f)), dt, kEnvRisePerSec, kEnvFallPerSec);
    envMid_ = slewEnvelope(envMid_, clampedBand(live::mid(f)), dt, kEnvRisePerSec, kEnvFallPerSec);
    envTreble_ = slewEnvelope(envTreble_, clampedBand(live::treble(f)), dt, kEnvRisePerSec, kEnvFallPerSec);
    // No hit of its own: the beat pulse and the hit-fired glitch (the hit times the retired beat-response
    // slot) are gone with the hidden hit reactions; what moves on a hit is the reaction matrix alone.
    fillSpokes(f.spectrum);

    // The sound clock. curvedTime runs at vol_att^2.5 (quiet barely moves it, loud races), so its
    // rate is how hard the music is driving right now. Every term added is >= 0: the spin and the
    // warps' drift speed up and slow down with the song but never run backwards. A wrap or a seek
    // (the clock jumping back) reads as rate 0 for that one frame.
    const float curved = finiteOr(f.curvedTime, 0.0f);
    float rate = 0.0f;
    if (lastCurved_ >= 0.0f && curved >= lastCurved_ && dt > 0.0f) rate = std::min((curved - lastCurved_) / dt, 3.0f);
    lastCurved_ = curved;
    spinRate_ = ease(spinRate_, rate, 3.0f, dt);
    clock_ = std::fmod(clock_ + dt * speed * (0.12f + spinRate_), kSceneTimeWrapSeconds);

    // Silence and a return both settle the echo: presence fades out over ~2 s of silence, and a
    // held "returned" keeps the first seconds of the music back gently instead of slamming in.
    const float returned = std::clamp(sound_.signals().value(ReactSource::Returned), 0.0f, 1.0f);
    const float calmTarget = std::max(1.0f - std::clamp(f.presence, 0.0f, 1.0f), 0.8f * returned);
    calm_ = ease(calm_, calmTarget, 1.5f, dt);
    const float motion = 1.0f - 0.75f * calm_;


    // Counted kicks: every 16th swaps the source recipe and nudges the palette. (The 4th's zoom lunge and
    // the 8th's spin surge were hidden hit reactions scaled by the retired beat-response slot, and are gone.)
    if (f.kick16 > 0.0f) {
        kick16Count_ = (kick16Count_ + 1) % 2;
        hueTarget_ += 0.12f;
    }

    // The vanishing point: each kick's random re-aims it sideways, the melody's height lifts it
    // (weighted by how sure the pitch is), and calm draws it home to the centre.
    const float conf = std::clamp(f.pitchConfidence, 0.0f, 1.0f);
    const float targetX = (std::clamp(f.kickRandom, 0.0f, 1.0f) - 0.5f) * 0.36f * motion;
    const float targetY = (std::clamp(f.pitchHeight, 0.0f, 1.0f) - 0.5f) * 0.45f * conf * motion;
    centreX_ = ease(centreX_, targetX, 2.5f, dt);
    centreY_ = ease(centreY_, targetY, 1.8f, dt);
    melodyAmt_ = ease(melodyAmt_, conf > 0.35f ? conf : 0.0f, 4.0f, dt);

    // Hue: a note change steps it in the interval's direction (bigger leaps step further), a hard
    // cut jumps it a quarter to half a turn, a different jump per section. Both glide.
    if (f.noteChange > 0.0f) {
        const float interval = std::clamp(finiteOr(f.interval, 0.0f), -1.0f, 1.0f);
        hueTarget_ += (interval >= 0.0f ? 1.0f : -1.0f) * (0.035f + 0.1f * std::fabs(interval));
    }
    if (f.hardCut > 0.0f) hueTarget_ += 0.22f + 0.28f * hash01(sound_.signals().cutCount() + 1.0f);
    hue_ = ease(hue_, hueTarget_, 2.5f, dt);
    if (std::fabs(hueTarget_) > 16.0f) {
        // Whole turns: the shader takes fract, so shifting both keeps the glide seamless.
        const float shift = hueTarget_ > 0.0f ? 16.0f : -16.0f;
        hueTarget_ -= shift;
        hue_ -= shift;
    }

    // Echo length follows the energy trend: a build lengthens the tails, a drop-off shortens them.
    const float trend = std::clamp(finiteOr(f.energyTrend, 0.5f), 0.0f, 1.5f);
    feedbackTrim_ = ease(feedbackTrim_, std::clamp((trend - 0.5f) * 0.08f, -0.03f, 0.015f), 1.0f, dt);
    drift_ = ease(drift_, std::clamp(finiteOr(f.stereoPan, 0.0f), -1.0f, 1.0f), 2.0f, dt);
    wobble_ = ease(wobble_, std::clamp(finiteOr(f.glide + f.vibrato, 0.0f), 0.0f, 1.0f), 4.0f, dt);
}

void AcidScene::simulate() {
    if (!programOk_) return;
    resetFrameState();
    simulated_ = true;
    fluid::DoubleFbo* loop = ensureState();
    if (!loop || !loop->ensureWrite()) return;
    const SceneParams& p = params_;
    const float dt = std::clamp(lastDt_, 0.0f, 1.0f / 15.0f);
    const LoopStep turn = loopStep(dt, !stepped_);
    if (!turn.run) return;
    stepped_ = true;
    const GeodeSoundFrame& f = last_;
    const ReactSignals& sig = sound_.signals();

    const float speed = std::clamp(p.speed, 0.05f, 4.0f);
    const float drive = safeAudioDrive(p.audioDrive);
    const float motion = 1.0f - 0.75f * calm_;
    const float surge = std::clamp(sig.value(ReactSource::Surge), 0.0f, 1.0f);
    const float cutHeld = std::clamp(sig.value(ReactSource::HardCut), 0.0f, 1.0f);
    // Odd sections run the recipe's alternate; the show pass's reliefLook reads the same parity.
    const bool altSection = (static_cast<int>(sig.cutCount()) % 2) == 1;
    const int mode = altSection ? altMode(style_.mode) : style_.mode;
    const int source = (style_.source + (kick16Count_ != 0 ? 2 : 0)) % 4;

    // Per-frame moves, scaled by frames so they hold at any refresh rate. A surge pushes the tunnel in
    // and a hard cut throws it. (The kick's punch and the 4th kick's lunge, drum envelopes times the
    // retired beat-response slot, are gone.)
    const float frames = turn.frames;
    const float zoomStep = 1.0f + (style_.zoom - 1.0f) * motion + (0.02f * surge + 0.012f * cutHeld) * motion;
    const float zoom = std::pow(std::clamp(zoomStep, 0.97f, 1.08f), frames);
    // Spin and the local vortex: the style's own rate and direction at Speed, on time alone. No sound
    // turns them (owner 2026-11-12, no style spins to the music): the curved clock's rate and the
    // silence calm used to set the spin, and the kick toggle reversed the vortex; this is the rate
    // the clock gave at a typical level and the vortex's resting direction.
    const float rotate = style_.rotate * speed * frames;
    const float twist = -0.004f * frames;
    const float hueShift = style_.hueRate * dt * speed * (0.5f + 0.5f * std::min(spinRate_, 2.0f));
    const float feedback = std::pow(std::min(style_.feedback + feedbackTrim_, kFeedbackCap), frames);
    const float flux = std::clamp(finiteOr(f.flux, 1.0f), 0.0f, 2.0f);
    const float modulate = style_.modulate * (0.5f + 0.5f * flux);
    const float liquid = style_.liquid + std::clamp(p.turbulence, 0.0f, 1.5f) * (0.6f / 1.5f) + 0.5f * wobble_;
    const float baseHue = hue::base(p.paletteBase()) + style_.hueOffset + hue_;
    const float hueSpan = hue::span(p.hueRange, p.paletteRange()) * style_.hueSpan;
    const float pitchClass = std::clamp(f.pitchClass, 0.0f, 1.0f);

    glDisable(GL_BLEND);
    glDisable(GL_DEPTH_TEST);
    glBindVertexArray(vao_);

    glUseProgram(step_.program());
    glBindFramebuffer(GL_FRAMEBUFFER, loop->write().fbo());
    loop->write().discardContents();
    glViewport(0, 0, loop->width(), loop->height());
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, loop->read().tex());
    glUniform1i(step_.loc("uPrev"), 0);
    glUniform2f(step_.loc("uRes"), static_cast<float>(loop->width()), static_cast<float>(loop->height()));
    glUniform1i(step_.loc("uStyle"), mode);
    glUniform1i(step_.loc("uSource"), source);
    glUniform1f(step_.loc("uFrames"), frames);
    glUniform1f(step_.loc("uZoom"), zoom);
    glUniform1f(step_.loc("uRotate"), rotate);
    glUniform1f(step_.loc("uHueShift"), hueShift);
    glUniform1f(step_.loc("uFeedback"), feedback);
    glUniform1f(step_.loc("uModulate"), modulate);
    glUniform1f(step_.loc("uClock"), clock_);
    glUniform1f(step_.loc("uBass"), envBass_);
    glUniform1f(step_.loc("uMid"), envMid_);
    glUniform1f(step_.loc("uTreble"), envTreble_);
    glUniform1f(step_.loc("uStrike"), std::clamp(pcmStrike_, 0.0f, 1.5f));
    glUniform1f(step_.loc("uDrive"), drive);
    glUniform1fv(step_.loc("uSpokes"), kSpokes, spokes_.data());
    glUniform1f(step_.loc("uBaseHue"), baseHue);
    glUniform1f(step_.loc("uHueSpan"), hueSpan);
    glUniform1f(step_.loc("uLiquid"), liquid);
    glUniform2f(step_.loc("uCentre"), centreX_, centreY_);
    glUniform1f(step_.loc("uTwist"), twist);
    glUniform2f(step_.loc("uDrift"), -drift_ * 0.0025f * frames * motion, 0.0f);
    glUniform1f(step_.loc("uWobble"), wobble_);
    glUniform4f(step_.loc("uMelody"), pitchClass, std::clamp(f.pitchHeight, 0.0f, 1.0f), melodyAmt_ * 0.9f,
                baseHue + pitchClass * hueSpan);
    uploadSceneTouch(step_, touch_);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    loop->swap();
}

void AcidScene::draw(float timeSeconds) {
    (void) timeSeconds;
    if (!programOk_) return;
    GLint prevFbo = 0;
    GLint prevViewport[4] = {0, 0, 0, 0};
    SceneTarget::read(prevFbo, prevViewport);
    if (!simulated_) simulate();
    simulated_ = false;
    fluid::DoubleFbo* loop = ensureState();
    if (!loop) {
        // The allocation bound framebuffer 0: the target this draw was handed is bound again.
        glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(prevFbo));
        glViewport(prevViewport[0], prevViewport[1], prevViewport[2], prevViewport[3]);
        return;
    }
    const SceneParams& p = params_;
    const float drive = safeAudioDrive(p.audioDrive);
    const float baseHue = hue::base(p.paletteBase()) + style_.hueOffset + hue_;
    glDisable(GL_BLEND);
    glDisable(GL_DEPTH_TEST);
    glBindVertexArray(vao_);
    glBindFramebuffer(GL_FRAMEBUFFER, static_cast<GLuint>(prevFbo));
    glViewport(prevViewport[0], prevViewport[1], prevViewport[2], prevViewport[3]);
    glUseProgram(show_.program());
    // The relief reads the whole sound frame (lib_sound) with its texture on unit 3; the state
    // stays on unit 0, bound after the upload so the active unit is ours again.
    sound_.upload(show_, drive, 3);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, loop->read().tex());
    glUniform1i(show_.loc("uState"), 0);
    glUniform2f(show_.loc("uRes"), static_cast<float>(width_), static_cast<float>(height_));
    glUniform1f(show_.loc("uScanline"), style_.scanline);
    glUniform1f(show_.loc("uCurve"), style_.curve);
    glUniform1f(show_.loc("uSat"), style_.saturation);
    glUniform1f(show_.loc("uFloorHue"), baseHue);
    glUniform1f(show_.loc("uOverdrive"), style_.overdrive);
    glUniform1f(show_.loc("uHit"), std::clamp(std::clamp(pcmStrike_, 0.0f, 1.5f) * 0.6f, 0.0f, 1.0f));
    glUniform1f(show_.loc("uDepth"), reliefDepth(style_.mode));
    glUniform1i(show_.loc("uLookBase"), lookBase(style_.mode));
    glUniform1i(show_.loc("uLookAlt"), lookAlt(style_.mode));
    glDrawArrays(GL_TRIANGLES, 0, 3);
    glBindVertexArray(0);
    glUseProgram(0);
}

void AcidScene::fillSpokes(const float* bands) {
    for (int i = 0; i < kSpokes; ++i) {
        const int from = i * GEODE_SOUND_SPECTRUM_POINTS / kSpokes;
        const int to = std::max(std::min((i + 1) * GEODE_SOUND_SPECTRUM_POINTS / kSpokes, GEODE_SOUND_SPECTRUM_POINTS), from + 1);
        float acc = 0.0f;
        for (int b = from; b < to; ++b) acc += bands[b];
        spokes_[static_cast<size_t>(i)] = std::clamp(acc / static_cast<float>(to - from), 0.0f, 1.0f);
    }
}

void AcidScene::release() {
    for (UniformCache* c : {&step_, &show_}) {
        if (c->program() != 0) glDeleteProgram(c->program());
        *c = UniformCache(0);
    }
    if (vao_ != 0) glDeleteVertexArrays(1, &vao_);
    sound_.release();
    if (state_) state_->release();
    state_.reset();
    vao_ = 0;
    programOk_ = false;
}

}  // namespace geode::viz
