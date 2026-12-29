#include "viz/styles/swirl/SwirlParticles.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

namespace geode::viz::swirl {

namespace {

void bindTexture(int unit, GLuint texture) {
    glActiveTexture(GL_TEXTURE0 + static_cast<GLenum>(unit));
    glBindTexture(GL_TEXTURE_2D, texture);
}

// A number of its own for each seed and use, 0..1, the same on every device.
float chance(int seed, uint32_t use) {
    uint32_t x = static_cast<uint32_t>(seed) * 0x9e3779b9u + use * 0x85ebca6bu;
    x = (x ^ (x >> 16)) * 0x7feb352du;
    x = (x ^ (x >> 15)) * 0x846ca68bu;
    x ^= x >> 16;
    return static_cast<float>(x >> 8) / 16777216.0f;
}

}  // namespace

bool SwirlParticles::create(std::string* error) {
    release();
    field_.reset(loader_.build("quad_vert.glsl", "swirl_field_frag.glsl", error));
    if (field_.program() != 0) update_.reset(loader_.build("quad_vert.glsl", "swirl_update_frag.glsl", error));
    if (update_.program() != 0) draw_.reset(loader_.build("swirl_piece_vert.glsl", "swirl_piece_frag.glsl", error));
    if (draw_.program() == 0) {
        release();
        return false;
    }
    vao_.reset(gl_gen::vertexArray());
    return true;
}

bool SwirlParticles::setSide(int side, const fluid::Formats& formats) {
    if (state_ && side_ == side) return true;
    formats_ = formats;
    const fluid::TexFormat format = formats.hasRgba32 ? formats.rgba32 : formats.rgba;
    auto next = std::make_unique<fluid::DoubleMrt>(side, side, format, format);
    next->create();
    if (!next->ok()) {
        next->release();
        return false;
    }
    if (state_) state_->release();
    state_ = std::move(next);
    side_ = side;
    hand_ = 0;
    birthsOwed_ = 0.0;
    return true;
}

// Half a side of the grid: the changing ball at its largest, and the padding.
float SwirlParticles::gridHalf(const SwirlSetup& s) { return s.field.radius * (1.0f + s.field.bumps) + s.field.padding; }

void SwirlParticles::ballsInto(UniformCache& to, const SwirlSetup& s) const {
    const auto either = [&](uint32_t use) { return 2.0f * chance(heard_.seed, use) - 1.0f; };
    glUniform4f(to.loc("uSource"), s.source.wander * either(1), s.source.wander * either(2), s.source.wander * either(3), s.source.radius);
    glUniform4f(to.loc("uPatches"), s.source.patches, s.source.emptyBelow, s.source.fullAbove, 0.0f);
    glUniform3f(to.loc("uPatchAt"), 200.0f * chance(heard_.seed, 4), 200.0f * chance(heard_.seed, 5), 200.0f * chance(heard_.seed, 6));
    glUniform4f(to.loc("uShell"), s.field.radius, s.field.bumps, s.field.bumpDetail, static_cast<float>(changed_));
}

void SwirlParticles::gridInto(UniformCache& to, const SwirlSetup& s, int unit) const {
    glUniform4f(to.loc("uGrid"), static_cast<float>(cells_), static_cast<float>(tiles_), gridHalf(s), s.field.padding);
    if (unit < 0) return;
    glUniform1i(to.loc("uFlowTex"), unit);
    bindTexture(unit, grid_.tex());
}

// The swirl round the ball as it is now. A few thousand cells: the grid's coarseness is what keeps it cheap and soft.
bool SwirlParticles::drawField(const SwirlSetup& s) {
    const int cells = static_cast<int>(s.field.cells);
    if (cells != cells_ || !grid_.ok()) {
        grid_.release();
        cells_ = cells;
        tiles_ = static_cast<int>(std::ceil(std::sqrt(static_cast<float>(cells))));
        grid_ = fluid::Fbo(cells_ * tiles_, cells_ * ((cells_ + tiles_ - 1) / tiles_), formats_.rgba, true);
        grid_.create();
        if (!grid_.ok()) return false;
    }
    glBindFramebuffer(GL_FRAMEBUFFER, grid_.fbo());
    glViewport(0, 0, grid_.width(), grid_.height());
    glUseProgram(field_.program());
    ballsInto(field_, s);
    gridInto(field_, s, -1);
    glUniform2f(field_.loc("uGather"), s.field.nearby, s.field.even);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    return true;
}

void SwirlParticles::step(float dt, const Heard& heard, const SwirlSetup& s) {
    if (!available() || !(dt > 0.0f)) return;
    heard_ = heard;
    owed_ += static_cast<double>(dt);
    int ticks = static_cast<int>(std::min(owed_ / kTick, 1.0e6));
    owed_ -= ticks * kTick;
    ticks = std::min(ticks, kMostTicks);
    if (ticks == 0 || !state_->ensureWrite()) return;

    glDisable(GL_BLEND);
    glDisable(GL_DEPTH_TEST);
    glBindVertexArray(vao_.get());
    // The noise repeats after 256 of its cells.
    changed_ = std::fmod(changed_ + ticks * kTick * static_cast<double>(s.field.change), 256.0);
    if (!drawField(s)) {
        glBindVertexArray(0);
        return;
    }
    const int all = side_ * side_;
    glUseProgram(update_.program());
    glViewport(0, 0, side_, side_);
    ballsInto(update_, s);
    gridInto(update_, s, 2);
    update_.set1i(Uniform::uState, 0);
    update_.set1i(Uniform::uMeta, 1);
    update_.set1f(Uniform::uDt, static_cast<float>(kTick));
    glUniform4f(update_.loc("uLeave"), s.source.speed, s.source.speedVaries, s.source.bend, s.source.bendDetail);
    glUniform2f(update_.loc("uLives"), s.motion.life, s.motion.lifeVaries);
    glUniform4f(update_.loc("uCarry"), s.motion.drag, s.motion.pull, s.motion.pullAfter, s.motion.pullFull);
    update_.set1f(Uniform::uFlow, s.field.speed * heard_.flow);
    for (int i = 0; i < ticks; ++i) {
        // Births a second x lifetime is how many live at once, so the hand comes round to pieces that are done.
        birthsOwed_ = std::min(birthsOwed_ + kTick * static_cast<double>(s.source.share * heard_.emit) * all, static_cast<double>(all));
        const int births = static_cast<int>(birthsOwed_);
        birthsOwed_ -= births;
        ++stepIndex_;
        glUniform1ui(update_.loc("uStepIndex"), stepIndex_);
        glUniform3i(update_.loc("uBirths"), hand_, births, all);
        hand_ = (hand_ + births) % all;
        bindTexture(0, state_->read().texA());
        bindTexture(1, state_->read().texB());
        glBindFramebuffer(GL_FRAMEBUFFER, state_->write().fbo());
        state_->write().discardContents();
        glDrawArrays(GL_TRIANGLES, 0, 3);
        state_->swap();
    }
    glBindVertexArray(0);
    glActiveTexture(GL_TEXTURE0);
}

void SwirlParticles::draw(const burst::View& view, const burst::PaletteTerms& palette, const SwirlSetup& s, float size, const burst::Vec3& key) {
    if (!available()) return;
    glUseProgram(draw_.program());
    glBindVertexArray(vao_.get());
    bindTexture(0, state_->read().texA());
    bindTexture(1, state_->read().texB());
    draw_.set1i(Uniform::uState, 0);
    draw_.set1i(Uniform::uMeta, 1);
    glUniform1i(draw_.loc("uSide"), side_);
    glUniform1f(draw_.loc("uOwed"), static_cast<float>(owed_));
    view.upload(draw_);
    palette.upload(draw_);
    glUniform4f(draw_.loc("uSize"), s.look.size * size, s.look.sizeVaries, s.look.slab, s.look.bar);
    glUniform4f(draw_.loc("uAges"), s.motion.growTime, s.motion.shrinkFrom, s.look.smear, s.look.colourSpeed);
    glUniform4f(draw_.loc("uTones"), s.look.slowColour, s.look.fastColour, s.look.slowLight, s.look.fastLight);
    glUniform2f(draw_.loc("uDeep"), s.look.inside, s.field.radius);
    glUniform3f(draw_.loc("uKeyDir"), key[0], key[1], key[2]);
    glUniform2f(draw_.loc("uFinish"), s.look.bevel, s.look.fastGlow);
    glDrawArraysInstanced(GL_TRIANGLES, 0, 18, side_ * side_);
    glBindVertexArray(0);
    glActiveTexture(GL_TEXTURE0);
}

void SwirlParticles::show(const burst::View& view, const SwirlSetup& s) {
    if (!available() || s.show.empty() || !grid_.ok()) return;
    if (show_.program() == 0) {
        std::string error;
        show_.reset(loader_.build("swirl_show_vert.glsl", "swirl_show_frag.glsl", &error));
        if (show_.program() == 0) return;
    }
    glUseProgram(show_.program());
    glBindVertexArray(vao_.get());
    view.upload(show_);
    ballsInto(show_, s);
    gridInto(show_, s, 0);
    constexpr int kBall = 48 * 96 * 6;  // swirl_show_vert's ROWS and COLS
    if (s.show == "source") {
        glUniform1i(show_.loc("uWhat"), 0);
        glDrawArrays(GL_TRIANGLES, 0, kBall);
    } else {
        glUniform1i(show_.loc("uWhat"), 1);
        glDrawArrays(GL_TRIANGLES, 0, kBall);
        glUniform1i(show_.loc("uWhat"), 2);
        glDisable(GL_DEPTH_TEST);
        glLineWidth(2.0f);
        glDrawArrays(GL_LINES, 0, 2 * cells_ * cells_ * cells_);
        glLineWidth(1.0f);
        glEnable(GL_DEPTH_TEST);
    }
    glBindVertexArray(0);
    glActiveTexture(GL_TEXTURE0);
}

void SwirlParticles::release() {
    if (state_) state_->release();
    state_.reset();
    grid_.release();
    side_ = 0;
    cells_ = 0;
    field_.release();
    update_.release();
    draw_.release();
    show_.release();
    vao_.reset();
    owed_ = 0.0;
    changed_ = 0.0;
    birthsOwed_ = 0.0;
    hand_ = 0;
    stepIndex_ = 0;
    heard_ = {};
}

}  // namespace geode::viz::swirl
