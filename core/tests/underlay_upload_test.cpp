// Host-side checks for the background picture's upload (core/viz/passes/UnderlayLayer.hpp) over a faked GL. The whole
// picture used to go to the driver inside one frame, 10 to 18 MB of it, on every pause of the blur or dim slider.
//
// The real Texture runs; GL is the names alive and the bytes each texture holds. What the fake cannot show is how long
// a real driver takes over a slice.
#include <GLES3/gl3.h>

#include <cstdio>
#include <cstring>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "viz/passes/UnderlayLayer.hpp"

using geode::viz::UnderlayLayer;

namespace {

struct Image {
    int width = 0;
    int height = 0;
    std::vector<uint8_t> bytes;
};

std::map<GLuint, Image> textures;
GLuint nextName = 1;
GLuint bound = 0;
size_t uploaded = 0;  // bytes handed over since it was last set to 0
int strays = 0;       // deletes of a name that is not alive, writes outside a texture

int failures = 0;

void check(bool ok, const std::string& what) {
    if (ok) return;
    std::printf("FAIL: %s\n", what.c_str());
    ++failures;
}

UnderlayLayer::Pixels picture(int width, int height, uint8_t seed) {
    auto out = std::make_shared<std::vector<uint8_t>>(static_cast<size_t>(width) * static_cast<size_t>(height) * 4);
    for (size_t i = 0; i < out->size(); ++i) (*out)[i] = static_cast<uint8_t>(i * 31 + i / 4096 + seed);
    return out;
}

// Steps live frames until the picture comes up; the frames it took, or -1 when it never does.
int framesToCome(UnderlayLayer& layer, GLuint shownMeanwhile, const std::string& what) {
    for (int frame = 1; frame <= 200; ++frame) {
        uploaded = 0;
        const bool cameUp = layer.step(false);
        check(uploaded <= UnderlayLayer::kBytesPerFrame, what + ": no frame uploads more than its slice");
        if (cameUp) return frame;
        check(layer.loading() && layer.texture() == shownMeanwhile, what + ": the picture on screen stays until the next is whole");
    }
    return -1;
}

void aLiveFrameUploadsASlice() {
    UnderlayLayer layer;
    const auto first = picture(1080, 2400, 1);
    check(layer.set(first, 1080, 2400), "a whole picture is taken");
    check(!layer.ok(), "and is not shown before it is uploaded");
    const int frames = framesToCome(layer, 0, "first picture");
    check(frames > 1 && frames <= 12, "a phone's picture takes a few frames (" + std::to_string(frames) + ")");
    check(layer.ok() && !layer.loading() && textures[layer.texture()].bytes == *first, "every row of it arrived");
    check(!layer.step(false), "nothing more to upload");

    const GLuint shown = layer.texture();
    const auto second = picture(1080, 2400, 90);
    check(layer.set(second, 1080, 2400), "the next picture is taken");
    framesToCome(layer, shown, "next picture");
    check(textures[layer.texture()].bytes == *second, "the next picture took its place");
    check(textures.size() == 1, "the old texture is given back");
    layer.release();
    check(textures.empty() && strays == 0, "release gives everything back once");
}

void anExportHasItAtOnce() {
    UnderlayLayer layer;
    const auto pixels = picture(1920, 1080, 7);
    layer.set(pixels, 1920, 1080);
    check(layer.step(true) && textures[layer.texture()].bytes == *pixels, "with `whole` one step brings the picture up");
    layer.release();
}

void aNewerPictureReplacesOneStillLoading() {
    UnderlayLayer layer;
    layer.set(picture(1080, 2400, 1), 1080, 2400);
    layer.step(false);
    layer.step(false);
    const auto same = picture(1080, 2400, 2);
    layer.set(same, 1080, 2400);
    framesToCome(layer, 0, "replaced half way");
    check(textures[layer.texture()].bytes == *same, "no row of the picture it replaced is left");

    // A turned phone: another size.
    layer.set(picture(2400, 1080, 3), 2400, 1080);
    layer.step(false);
    const auto turned = picture(1080, 1080, 4);
    layer.set(turned, 1080, 1080);
    framesToCome(layer, layer.texture(), "replaced by another size");
    check(textures[layer.texture()].bytes == *turned && textures.size() == 1, "another size replaces it too");
    layer.release();
    check(textures.empty() && strays == 0, "and no texture is left");
}

void aBadBufferChangesNothing() {
    UnderlayLayer layer;
    layer.set(picture(64, 64, 1), 64, 64);
    layer.step(true);
    const GLuint shown = layer.texture();
    check(!layer.set(picture(64, 64, 2), 64, 65), "a short buffer is refused");
    check(!layer.set(nullptr, 64, 64) && !layer.set(picture(64, 64, 2), 0, 64), "so are no buffer and no size");
    check(layer.texture() == shown && !layer.loading(), "and the picture on screen stays");
    // A lost context: its names are dropped, not deleted.
    layer.set(picture(1080, 2400, 3), 1080, 2400);
    layer.step(false);
    textures.clear();
    layer.forget();
    check(!layer.ok() && !layer.loading() && strays == 0, "forget deletes nothing");
}

}  // namespace

// ---- GL ---------------------------------------------------------------------------------------------------------
void glGenTextures(GLsizei n, GLuint* names) {
    for (GLsizei i = 0; i < n; ++i) {
        names[i] = nextName++;
        textures[names[i]] = {};
    }
}
void glDeleteTextures(GLsizei n, const GLuint* names) {
    for (GLsizei i = 0; i < n; ++i) {
        if (names[i] != 0 && textures.erase(names[i]) != 1) ++strays;
    }
}
void glBindTexture(GLenum, GLuint name) { bound = name; }
void glActiveTexture(GLenum) {}
void glTexParameteri(GLenum, GLenum, GLint) {}
void glTexImage2D(GLenum, GLint, GLint, GLsizei width, GLsizei height, GLint, GLenum, GLenum, const void*) {
    textures[bound] = {width, height, std::vector<uint8_t>(static_cast<size_t>(width) * static_cast<size_t>(height) * 4)};
}
void glTexSubImage2D(GLenum, GLint, GLint x, GLint y, GLsizei width, GLsizei height, GLenum, GLenum, const void* pixels) {
    Image& image = textures[bound];
    if (x != 0 || width != image.width || y < 0 || y + height > image.height) {
        ++strays;
        return;
    }
    const size_t stride = static_cast<size_t>(width) * 4;
    const size_t bytes = stride * static_cast<size_t>(height);
    std::memcpy(image.bytes.data() + stride * static_cast<size_t>(y), pixels, bytes);
    uploaded += bytes;
}

int main() {
    aLiveFrameUploadsASlice();
    anExportHasItAtOnce();
    aNewerPictureReplacesOneStillLoading();
    aBadBufferChangesNothing();
    if (failures == 0) std::printf("underlay_upload_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
