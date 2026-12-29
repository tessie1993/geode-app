#include "viz/frame/ExportPasses.hpp"

#include <algorithm>
#include <cmath>

#include "viz/frame/ExportPassMath.hpp"

namespace geode::viz::frame {

namespace {

// Builds vertex + fragment from the APK's shaders/; 0 with the reason in `error`. No binary cache: an
// export builds each program once, and its context is not the live renderer's.
GLuint buildFrom(const ShaderSource& assets, const char* vert, const char* frag, std::string* error) {
    const auto vs = assets.load(vert, error);
    if (!vs) return 0;
    const auto fs = assets.load(frag, error);
    if (!fs) return 0;
    return program::build(*vs, *fs, nullptr, error);
}

// The triangle's VAO is made once; its buffer is unbound again at once, so a caller that draws from
// client-side arrays on the same context afterwards does not have its pointers read as offsets.
void createTriangle(FullscreenTriangle& triangle) {
    triangle.create();
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

// One tile over the frame as export_watermark_*.glsl lays it down: repeated, or once at its origin (clip).
struct TileDraw {
    float originU = 0.0f;
    float originV = 0.0f;
    float tilesU = 0.0f;
    float tilesV = 0.0f;
    float clip = 0.0f;
    float dim = 0.0f;
    float alpha = 1.0f;
};

void drawTile(UniformCache& uniforms, const Texture& tile, const TileDraw& at, FullscreenTriangle& triangle) {
    tile.bind(0);
    glUniform1i(uniforms.loc("uTexture"), 0);
    glUniform2f(uniforms.loc("uTiles"), at.tilesU, at.tilesV);
    glUniform2f(uniforms.loc("uOrigin"), at.originU, at.originV);
    glUniform1f(uniforms.loc("uClip"), at.clip);
    glUniform1f(uniforms.loc("uDim"), at.dim);
    glUniform1f(uniforms.loc("uAlpha"), at.alpha);
    triangle.draw();
    glBindTexture(GL_TEXTURE_2D, 0);
}

// Premultiplied blending with `program` over the target while it lives; what the caller had is put back after it.
class TileBlend {
public:
    TileBlend(GLuint program, const PassTarget& target) : blendWasOn_(glIsEnabled(GL_BLEND)) {
        glGetIntegerv(GL_CURRENT_PROGRAM, &previousProgram_);
        glBindFramebuffer(GL_FRAMEBUFFER, target.fbo);
        glViewport(0, 0, target.width, target.height);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_SCISSOR_TEST);
        glEnable(GL_BLEND);
        // The tile is premultiplied (an Android bitmap), so ONE rather than SRC_ALPHA for the source.
        glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        glUseProgram(program);
    }
    ~TileBlend() {
        glUseProgram(static_cast<GLuint>(previousProgram_));
        if (!blendWasOn_) glDisable(GL_BLEND);
    }
    TileBlend(const TileBlend&) = delete;
    TileBlend& operator=(const TileBlend&) = delete;

private:
    const GLboolean blendWasOn_;
    GLint previousProgram_ = 0;
};

void drainErrors() {
    for (int guard = 0; guard < 32 && glGetError() != GL_NO_ERROR; guard++) {
    }
}

}  // namespace

// ---- WatermarkPass ----------------------------------------------------------------------------------

bool WatermarkPass::create(const ShaderSource& assets, const void* rgba, int tileWidth, int tileHeight, int placement,
                           int corner, int64_t lengthMs, std::string* error) {
    release();
    placement_ = placement;
    corner_ = corner;
    lengthMs_ = lengthMs;
    if (!rgba || tileWidth <= 0 || tileHeight <= 0) {
        if (error) *error = "watermark tile is empty";
        return false;
    }
    program_ = buildFrom(assets, "export_watermark_vert.glsl", "export_watermark_frag.glsl", error);
    if (program_ == 0) return false;
    uniforms_ = UniformCache(program_);
    // The tiled pattern's tile is a power of two (exportmath::watermark::tileWidth), so GL_REPEAT is legal on any
    // GLES; a single mark's is clipped in the shader, so its repeat is never seen.
    tile_.createImage(GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE, tileWidth, tileHeight, GL_LINEAR, GL_REPEAT);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    tile_.upload(GL_RGBA, GL_UNSIGNED_BYTE, rgba, tileWidth, tileHeight);
    glBindTexture(GL_TEXTURE_2D, 0);
    createTriangle(triangle_);
    tileWidth_ = tileWidth;
    tileHeight_ = tileHeight;
    return true;
}

bool WatermarkPass::wants(const FrameCtx& ctx) const {
    return ctx.surface == Surface::Export && program_ != 0 && tile_.ok() && ctx.width > 0 && ctx.height > 0 &&
           exportmath::watermark::opacity(placement_, static_cast<int64_t>(std::llround(ctx.seconds * 1000.0)), lengthMs_) > 0.0f;
}

void WatermarkPass::prepare(const FrameCtx& ctx) {
    const auto at = exportmath::watermark::layout(placement_, corner_, ctx.width, ctx.height, tileWidth_, tileHeight_);
    originU_ = at.originU;
    originV_ = at.originV;
    tilesU_ = at.tilesU;
    tilesV_ = at.tilesV;
    clip_ = at.clip ? 1.0f : 0.0f;
    opacity_ = exportmath::watermark::opacity(placement_, static_cast<int64_t>(std::llround(ctx.seconds * 1000.0)), lengthMs_);
}

void WatermarkPass::draw(const PassInputs&, const PassTarget& target) {
    const TileBlend blend(program_, target);
    drawTile(uniforms_, tile_, {originU_, originV_, tilesU_, tilesV_, clip_, exportmath::watermark::dim(placement_), opacity_},
             triangle_);
}

void WatermarkPass::release() {
    if (program_ != 0) glDeleteProgram(program_);
    program_ = 0;
    uniforms_ = UniformCache(0);
    tile_.release();
    triangle_.release();
}

// ---- LyricsPass -------------------------------------------------------------------------------------

bool LyricsPass::create(const ShaderSource& assets, std::string* error) {
    release();
    program_ = buildFrom(assets, "export_watermark_vert.glsl", "export_watermark_frag.glsl", error);
    if (program_ == 0) return false;
    uniforms_ = UniformCache(program_);
    createTriangle(triangle_);
    return true;
}

bool LyricsPass::has(int line) const { return line >= 0 && (slots_[0].line == line || slots_[1].line == line); }

LyricsPass::Slot* LyricsPass::slotOf(int line) {
    for (Slot& slot : slots_) {
        if (line >= 0 && slot.line == line && slot.tile.ok()) return &slot;
    }
    return nullptr;
}

void LyricsPass::put(int line, int keep, const void* rgba, int tileWidth, int tileHeight) {
    Slot& slot = keep >= 0 && slots_[0].line == keep ? slots_[1] : slots_[0];
    slot.line = line;
    slot.tile.release();
    if (!rgba || tileWidth <= 0 || tileHeight <= 0) return;
    glActiveTexture(GL_TEXTURE0);
    slot.tile.createImage(GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE, tileWidth, tileHeight, GL_LINEAR, GL_CLAMP_TO_EDGE);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    slot.tile.upload(GL_RGBA, GL_UNSIGNED_BYTE, rgba, tileWidth, tileHeight);
    glBindTexture(GL_TEXTURE_2D, 0);
}

bool LyricsPass::wants(const FrameCtx& ctx) const {
    return ctx.surface == Surface::Export && program_ != 0 && ctx.width > 0 && ctx.height > 0 &&
           ((cue_.line >= 0 && cue_.alpha > 0.0f) || (cue_.previous >= 0 && cue_.previousAlpha > 0.0f));
}

void LyricsPass::prepare(const FrameCtx& ctx) {
    const auto width = static_cast<float>(ctx.width);
    const auto height = static_cast<float>(ctx.height);
    for (Slot& slot : slots_) {
        if (!slot.tile.ok()) continue;
        const auto at = library::lyricsPlace(ctx.width, ctx.height, slot.tile.width(), slot.tile.height(), 0);
        slot.originU = static_cast<float>(at.x) / width;
        slot.originV = static_cast<float>(at.y) / height;
        slot.tilesU = width / static_cast<float>(slot.tile.width());
        slot.tilesV = height / static_cast<float>(slot.tile.height());
    }
}

void LyricsPass::draw(const PassInputs&, const PassTarget& target) {
    const TileBlend blend(program_, target);
    const auto show = [&](int line, float alpha) {
        const Slot* slot = alpha > 0.0f ? slotOf(line) : nullptr;
        if (!slot) return;
        drawTile(uniforms_, slot->tile, {slot->originU, slot->originV, slot->tilesU, slot->tilesV, 1.0f, 0.0f, alpha}, triangle_);
    };
    show(cue_.previous, cue_.previousAlpha);
    show(cue_.line, cue_.alpha);
}

void LyricsPass::release() {
    if (program_ != 0) glDeleteProgram(program_);
    program_ = 0;
    uniforms_ = UniformCache(0);
    triangle_.release();
    for (Slot& slot : slots_) {
        slot.line = -1;
        slot.tile.release();
    }
    cue_ = {};
}

// ---- SeamPass ---------------------------------------------------------------------------------------

bool SeamPass::create(const ShaderSource& assets, int width, int height, std::string* error) {
    release();
    width_ = width;
    height_ = height;
    program_ = buildFrom(assets, "quad_vert.glsl", "export_seam_frag.glsl", error);
    if (program_ == 0) return false;
    uniforms_ = UniformCache(program_);
    createTriangle(triangle_);
    return true;
}

int SeamPass::allocate(int requested) {
    for (GLuint id : textures_) glDeleteTextures(1, &id);
    textures_.clear();
    if (program_ == 0 || requested <= 0 || width_ <= 0 || height_ <= 0) return 0;
    drainErrors();
    std::vector<GLuint> ids(static_cast<size_t>(requested), 0);
    glGenTextures(requested, ids.data());
    int allocated = 0;
    while (allocated < requested && allocateOne(ids[static_cast<size_t>(allocated)])) allocated++;
    if (allocated < requested) glDeleteTextures(requested - allocated, ids.data() + allocated);
    textures_.assign(ids.begin(), ids.begin() + allocated);
    return allocated;
}

bool SeamPass::allocateOne(GLuint id) const {
    glBindTexture(GL_TEXTURE_2D, id);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA8, width_, height_);
    glBindTexture(GL_TEXTURE_2D, 0);
    // A driver that cannot find room says so here rather than by crashing later, so the seam is
    // shortened to whatever did fit.
    return glGetError() == GL_NO_ERROR;
}

void SeamPass::stageCapture(int index) {
    op_ = Op::Capture;
    index_ = index;
}

void SeamPass::stageBlend(int index, int tail, int seamFrames) {
    op_ = Op::Blend;
    index_ = index;
    tail_ = tail;
    seamFrames_ = seamFrames;
}

bool SeamPass::wants(const FrameCtx& ctx) const {
    return ctx.surface == Surface::Export && program_ != 0 && op_ != Op::None && index_ >= 0 && index_ < frames();
}

void SeamPass::prepare(const FrameCtx&) {
    if (op_ == Op::Blend) alpha_ = exportmath::seam::weight(tail_, seamFrames_);
}

void SeamPass::draw(const PassInputs&, const PassTarget& target) {
    const GLuint tex = textures_[static_cast<size_t>(index_)];
    if (op_ == Op::Capture) {
        glBindFramebuffer(GL_READ_FRAMEBUFFER, target.fbo);
        glBindTexture(GL_TEXTURE_2D, tex);
        glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 0, 0, width_, height_);
        glBindTexture(GL_TEXTURE_2D, 0);
    } else if (op_ == Op::Blend) {
        glBindFramebuffer(GL_FRAMEBUFFER, target.fbo);
        glViewport(0, 0, target.width, target.height);
        glUseProgram(program_);
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, tex);
        glUniform1i(uniforms_.loc("uTex"), 0);
        glUniform1f(uniforms_.loc("uAlpha"), alpha_);
        // Source-alpha blending of a constant alpha is exactly a cross-dissolve.
        glEnable(GL_BLEND);
        glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        triangle_.draw();
        glDisable(GL_BLEND);
        glBindTexture(GL_TEXTURE_2D, 0);
    }
    op_ = Op::None;
}

void SeamPass::release() {
    for (GLuint id : textures_) glDeleteTextures(1, &id);
    textures_.clear();
    if (program_ != 0) glDeleteProgram(program_);
    program_ = 0;
    uniforms_ = UniformCache(0);
    triangle_.release();
    op_ = Op::None;
}

}  // namespace geode::viz::frame
