#pragma once
#include <GLES3/gl3.h>

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <utility>
#include <vector>

#include "viz/gl/Texture.hpp"

namespace geode::viz {

// The background picture's texture. A phone's picture is 10 to 18 MB, and handing the driver all of it is a copy one
// frame waits for, on every pause of the blur or dim slider. So a live frame uploads a slice into a second texture
// (step()), the picture on screen stays until the next one is whole, and the two trade places.
//
// GL thread only (core/tests/underlay_upload_test.cpp).
class UnderlayLayer {
public:
    using Pixels = std::shared_ptr<const std::vector<uint8_t>>;

    // The most one live frame uploads: about a millisecond's copy on a slow phone, a phone's picture in under 20 frames.
    static constexpr size_t kBytesPerFrame = size_t{1} << 20;

    // The next picture, width x height RGBA8 pixels; it replaces one still loading. False when the bytes do not fill it,
    // and nothing changes.
    bool set(Pixels rgba, int width, int height) {
        if (!rgba || width <= 0 || height <= 0) return false;
        if (rgba->size() < static_cast<size_t>(width) * static_cast<size_t>(height) * 4) return false;
        if (!next_.ok() || next_.width() != width || next_.height() != height) {
            next_.createImage(GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE, width, height, GL_LINEAR, GL_CLAMP_TO_EDGE);
        }
        pixels_ = std::move(rgba);
        rows_ = 0;
        return true;
    }

    // Once a frame: uploads the next slice, or all that is left with `whole` (an export, a new surface's first frame).
    // True on the frame the picture comes up.
    bool step(bool whole) {
        if (!pixels_) return false;
        const int width = next_.width();
        const int left = next_.height() - rows_;
        const size_t stride = static_cast<size_t>(width) * 4;
        const int rows = whole ? left : std::min(left, std::max(1, static_cast<int>(kBytesPerFrame / stride)));
        next_.upload(GL_RGBA, GL_UNSIGNED_BYTE, pixels_->data() + stride * static_cast<size_t>(rows_), width, rows, 0, rows_);
        rows_ += rows;
        if (rows < left) return false;
        shown_.swap(next_);
        drop();
        return true;
    }

    bool loading() const { return pixels_ != nullptr; }
    bool ok() const { return shown_.ok(); }
    GLuint texture() const { return shown_.id(); }

    void release() {
        shown_.release();
        drop();
    }
    // The context that made the textures is gone.
    void forget() {
        shown_.forget();
        next_.forget();
        drop();
    }

private:
    void drop() {
        next_.release();
        pixels_.reset();
        rows_ = 0;
    }

    Texture shown_;
    Texture next_;
    Pixels pixels_;
    int rows_ = 0;  // of pixels_, uploaded so far
};

}  // namespace geode::viz
