#pragma once
#include <GLES3/gl3.h>

#include <cstdint>
#include <string>
#include <vector>

#include "library/LyricsShow.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/glsl/ShaderSource.hpp"
#include "viz/gl/Texture.hpp"
#include "viz/frame/Pass.hpp"

// The export post-passes (#442): the non-Pro watermark, a video's lyrics and a loop render's seam. They were Kotlin GL
// (export/WatermarkOverlay.kt, LoopRender's SeamStash); now each is a frame::Pass on Surface::Export,
// driven through geode_export_* in core/api/geode_api.h, and Kotlin keeps only what has to be Android: the
// wordmark's Bitmap raster, MediaCodec and EGL. (A Studio render's GL Transition and its capture pass went
// with the Studio project render.)
//
// Thread: the export thread with EncoderSurface's context current (VideoExporter, LoopRender). Neither
// pass owns the export clock: they draw the frame they are handed, when they are handed it.
//
// GL state: each pass sets what it needs and puts back what the caller relies on (the program, blending,
// the vertex array, texture unit 0), because the encoder's next scene frame draws on after it.
//
// The maths (placement, weights) is ExportPassMath.hpp, tested on the host.
namespace geode::viz::frame {

// The wordmark over the finished scene in the encoder's default framebuffer: tiled diagonally across the
// whole frame, one mark in a corner, or an end card (exportmath::watermark::placement). One tile is uploaded
// once (Kotlin rasterises it: text needs Android's Paint); per frame it is one full-frame draw whose texture
// coordinates repeat that tile, or show it once (exportmath::watermark::layout).
class WatermarkPass final : public Pass {
public:
    ~WatermarkPass() override { release(); }

    // `rgba` is the tile, tileWidth × tileHeight premultiplied RGBA8, top row first (Bitmap order). `lengthMs`
    // is the video's, for the end card; FrameCtx::seconds is the frame's time in it.
    bool create(const ShaderSource& assets, const void* rgba, int tileWidth, int tileHeight, int placement, int corner,
                int64_t lengthMs, std::string* error);

    bool wants(const FrameCtx& ctx) const override;
    void prepare(const FrameCtx& ctx) override;
    void draw(const PassInputs& inputs, const PassTarget& target) override;
    void release() override;

private:
    GLuint program_ = 0;
    UniformCache uniforms_;
    Texture tile_;
    FullscreenTriangle triangle_;
    int tileWidth_ = 0;
    int tileHeight_ = 0;
    int placement_ = 0;
    int corner_ = 0;
    int64_t lengthMs_ = 0;
    float originU_ = 0.0f;
    float originV_ = 0.0f;
    float tilesU_ = 0.0f;
    float tilesV_ = 0.0f;
    float clip_ = 0.0f;
    float opacity_ = 1.0f;
};

// A video's lyrics (library/LyricsShow): the line at the frame's place in the song over the finished scene, under the
// wordmark. A tile is one line as the shell drew it, premultiplied RGBA8, top row first; it is uploaded when its line is
// first shown and laid down pixel for pixel. Two textures at most, whatever the song: the line and the one it fades
// over. WatermarkPass's shader, one draw a line.
class LyricsPass final : public Pass {
public:
    ~LyricsPass() override { release(); }

    bool create(const ShaderSource& assets, std::string* error);

    // Whether `line` is here to be drawn, and its tile when it is not: it takes the place of the line that is not
    // `keep`. No size: a line with nothing to see.
    bool has(int line) const;
    void put(int line, int keep, const void* rgba, int tileWidth, int tileHeight);
    // What the next draw shows.
    void stage(const library::LyricsCue& cue) { cue_ = cue; }

    bool wants(const FrameCtx& ctx) const override;
    void prepare(const FrameCtx& ctx) override;
    void draw(const PassInputs& inputs, const PassTarget& target) override;
    void release() override;

private:
    struct Slot {
        int line = -1;
        Texture tile;
        float originU = 0.0f;
        float originV = 0.0f;
        float tilesU = 0.0f;
        float tilesV = 0.0f;
    };
    Slot* slotOf(int line);

    GLuint program_ = 0;
    UniformCache uniforms_;
    FullscreenTriangle triangle_;
    Slot slots_[2];
    library::LyricsCue cue_;
};

// A loop render's seam: the loop's opening frames copied straight off the encoder surface into textures,
// then laid back over its closing frames at a rising alpha, so the last frame dissolves into the first. No
// pixel crosses to the CPU. One full-resolution texture per seam frame, so the stash takes what the driver
// gives it (allocate) and the render shortens the seam to that.
class SeamPass final : public Pass {
public:
    ~SeamPass() override { release(); }

    bool create(const ShaderSource& assets, int width, int height, std::string* error);
    // Up to `requested` frames of stash; returns how many fitted (0 when none did).
    int allocate(int requested);
    int frames() const { return static_cast<int>(textures_.size()); }

    // What the next draw does: copy the target into stash frame `index`, or lay stash frame `index` over
    // the target at closing frame `tail` of `seamFrames` (the weight is exportmath::seam::weight).
    void stageCapture(int index);
    void stageBlend(int index, int tail, int seamFrames);

    bool wants(const FrameCtx& ctx) const override;
    void prepare(const FrameCtx& ctx) override;
    void draw(const PassInputs& inputs, const PassTarget& target) override;
    void release() override;

private:
    enum class Op { None, Capture, Blend };

    bool allocateOne(GLuint id) const;

    GLuint program_ = 0;
    UniformCache uniforms_;
    FullscreenTriangle triangle_;
    std::vector<GLuint> textures_;
    int width_ = 0;
    int height_ = 0;
    Op op_ = Op::None;
    int index_ = 0;
    int tail_ = 0;
    int seamFrames_ = 0;
    float alpha_ = 0.0f;
};

}  // namespace geode::viz::frame
