// Host-side checks for LyricsPass (core/viz/frame/ExportPasses) over a faked GL context: what a frame with no line
// costs (nothing), how many textures a whole song takes, where a line's tile is laid and how it is blended, and that
// no GL name is left behind. Built and run by CI from the repo root.
//
// The real ShaderSource and program::build run on the shipped watermark shaders; only GL and the APK's asset store are
// faked. What the fake cannot show: the pixels.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <map>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "library/LyricsShow.hpp"
#include "viz/frame/ExportPasses.hpp"
#include "viz/gl/GlProber.hpp"
#include "viz/gl/ProgramStager.hpp"

namespace frame = geode::viz::frame;
using geode::library::LyricsCue;

// ---- the APK's asset store, over the repo's assets folder ----------------------------------------------
struct AAssetManager {
    std::string root;
};
struct AAsset {
    std::string bytes;
};

extern "C" AAsset* AAssetManager_open(AAssetManager* manager, const char* filename, int /*mode*/) {
    if (manager == nullptr || filename == nullptr) return nullptr;
    std::ifstream in(manager->root + filename, std::ios::binary);
    if (!in) return nullptr;
    std::ostringstream bytes;
    bytes << in.rdbuf();
    return new AAsset{bytes.str()};
}
extern "C" off_t AAsset_getLength(AAsset* asset) { return static_cast<off_t>(asset->bytes.size()); }
extern "C" int AAsset_read(AAsset* asset, void* buf, size_t count) {
    const size_t n = std::min(count, asset->bytes.size());
    std::memcpy(buf, asset->bytes.data(), n);
    return static_cast<int>(n);
}
extern "C" void AAsset_close(AAsset* asset) { delete asset; }
extern "C" int __android_log_print(int, const char*, const char*, ...) { return 0; }

// ---- our own code's link seams (as in edge_glow_pass_test.cpp) ------------------------------------------
void geode::viz::prober::drainErrors() {}
std::optional<geode::viz::ProgramKey> geode::viz::ProgramBinaryCache::keyFor(const std::string&, const std::string&) {
    std::abort();
}
GLuint geode::viz::ProgramBinaryCache::load(const ProgramKey&) { std::abort(); }
void geode::viz::ProgramBinaryCache::markRetrievable(GLuint) { std::abort(); }
void geode::viz::ProgramBinaryCache::store(const ProgramKey&, GLuint) { std::abort(); }

// ---- GL, as a small context model -----------------------------------------------------------------------
namespace fake {

struct Draw {
    GLuint texture = 0;
    std::map<std::string, std::vector<float>> uniforms;
    bool blending = false;
};

struct Context {
    GLuint next = 1;
    int calls = 0;
    std::set<GLuint> shaders, programs, textures;
    std::map<GLuint, std::string> shaderSource, programSource;
    std::map<GLuint, std::vector<std::string>> locations;
    std::map<std::string, std::vector<float>> uniforms;
    GLuint program = 0, texture = 0;
    std::set<GLenum> enabled;
    GLenum source = 0, destination = 0;
    std::vector<Draw> draws;
    size_t mostTextures = 0;
};

Context gl;

void setUniform(GLint location, std::vector<float> values) {
    const auto& names = gl.locations[gl.program];
    if (location >= 0 && static_cast<size_t>(location) < names.size()) gl.uniforms[names[static_cast<size_t>(location)]] = std::move(values);
}

}  // namespace fake

extern "C" {
GLuint glCreateShader(GLenum) { return *fake::gl.shaders.insert(fake::gl.next++).first; }
void glDeleteShader(GLuint shader) { fake::gl.shaders.erase(shader); }
GLuint glCreateProgram(void) { return *fake::gl.programs.insert(fake::gl.next++).first; }
void glDeleteProgram(GLuint program) { fake::gl.programs.erase(program); }
void glShaderSource(GLuint shader, GLsizei count, const GLchar* const* string, const GLint*) {
    for (GLsizei i = 0; i < count; ++i) fake::gl.shaderSource[shader] += string[i];
}
void glCompileShader(GLuint) {}
void glGetShaderiv(GLuint, GLenum, GLint* params) { *params = 1; }
void glGetShaderInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
void glAttachShader(GLuint program, GLuint shader) { fake::gl.programSource[program] += fake::gl.shaderSource[shader]; }
void glDetachShader(GLuint, GLuint) {}
void glLinkProgram(GLuint) {}
void glGetProgramiv(GLuint, GLenum, GLint* params) { *params = 1; }
void glGetProgramInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
GLint glGetUniformLocation(GLuint program, const GLchar* name) {
    if (fake::gl.programSource[program].find(std::string(" ") + name + ";") == std::string::npos) return -1;
    auto& names = fake::gl.locations[program];
    const auto it = std::find(names.begin(), names.end(), name);
    if (it != names.end()) return static_cast<GLint>(it - names.begin());
    names.emplace_back(name);
    return static_cast<GLint>(names.size() - 1);
}
void glGetUniformIndices(GLuint, GLsizei count, const GLchar* const*, GLuint* indices) {
    for (GLsizei i = 0; i < count; ++i) indices[i] = GL_INVALID_INDEX;
}
void glGetActiveUniformsiv(GLuint, GLsizei, const GLuint*, GLenum, GLint* params) { *params = 1; }
void glUseProgram(GLuint program) {
    ++fake::gl.calls;
    fake::gl.program = program;
}
void glUniform1f(GLint location, GLfloat v0) { fake::setUniform(location, {v0}); }
void glUniform1i(GLint location, GLint v0) { fake::setUniform(location, {static_cast<float>(v0)}); }
void glUniform2f(GLint location, GLfloat v0, GLfloat v1) { fake::setUniform(location, {v0, v1}); }
void glUniform4fv(GLint, GLsizei, const GLfloat*) {}
void glGenTextures(GLsizei n, GLuint* textures) {
    for (GLsizei i = 0; i < n; ++i) textures[i] = *fake::gl.textures.insert(fake::gl.next++).first;
    fake::gl.mostTextures = std::max(fake::gl.mostTextures, fake::gl.textures.size());
}
void glDeleteTextures(GLsizei n, const GLuint* textures) {
    for (GLsizei i = 0; i < n; ++i) fake::gl.textures.erase(textures[i]);
}
void glBindFramebuffer(GLenum, GLuint) { ++fake::gl.calls; }
void glActiveTexture(GLenum) {}
void glBindTexture(GLenum, GLuint texture) {
    ++fake::gl.calls;
    fake::gl.texture = texture;
}
void glTexParameteri(GLenum, GLenum, GLint) {}
void glPixelStorei(GLenum, GLint) {}
void glTexImage2D(GLenum, GLint, GLint, GLsizei, GLsizei, GLint, GLenum, GLenum, const void*) {}
void glTexSubImage2D(GLenum, GLint, GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, const void*) {}
void glTexStorage2D(GLenum, GLsizei, GLenum, GLsizei, GLsizei) {}
void glCopyTexSubImage2D(GLenum, GLint, GLint, GLint, GLint, GLint, GLsizei, GLsizei) {}
void glViewport(GLint, GLint, GLsizei, GLsizei) {}
GLenum glGetError(void) { return 0; }
void glGetIntegerv(GLenum pname, GLint* data) { *data = pname == GL_CURRENT_PROGRAM ? static_cast<GLint>(fake::gl.program) : 0; }
GLboolean glIsEnabled(GLenum cap) {
    ++fake::gl.calls;
    return static_cast<GLboolean>(fake::gl.enabled.count(cap));
}
void glEnable(GLenum cap) { fake::gl.enabled.insert(cap); }
void glDisable(GLenum cap) { fake::gl.enabled.erase(cap); }
void glBlendFunc(GLenum source, GLenum destination) {
    fake::gl.source = source;
    fake::gl.destination = destination;
}
void glBindVertexArray(GLuint) {}
void glDrawArrays(GLenum, GLint, GLsizei) {
    const bool blending = fake::gl.enabled.count(GL_BLEND) && fake::gl.source == GL_ONE && fake::gl.destination == GL_ONE_MINUS_SRC_ALPHA;
    fake::gl.draws.push_back({fake::gl.texture, fake::gl.uniforms, blending});
}
void glBindBuffer(GLenum, GLuint) {}
void glBufferData(GLenum, GLsizeiptr, const void*, GLenum) {}
void glEnableVertexAttribArray(GLuint) {}
void glVertexAttribPointer(GLuint, GLint, GLenum, GLboolean, GLsizei, const void*) {}
void glColorMask(GLboolean, GLboolean, GLboolean, GLboolean) {}
void glDepthMask(GLboolean) {}
void glStencilMask(GLuint) {}
void glBlendEquation(GLenum) {}
void glBindSampler(GLuint, GLuint) {}
void glDeleteBuffers(GLsizei, const GLuint*) {}
void glDeleteFramebuffers(GLsizei, const GLuint*) {}
void glDeleteSamplers(GLsizei, const GLuint*) {}
void glDeleteVertexArrays(GLsizei, const GLuint*) {}
void glGenBuffers(GLsizei, GLuint*) {}
void glGenFramebuffers(GLsizei, GLuint*) {}
void glGenSamplers(GLsizei, GLuint*) {}
void glGenVertexArrays(GLsizei, GLuint*) {}
}  // extern "C"

// ---- the checks -----------------------------------------------------------------------------------------
namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what);
        ++failures;
    }
}

AAssetManager repoAssets{"app/src/main/assets/"};
constexpr int kW = 1080;
constexpr int kH = 1920;
constexpr int kTileW = 400;
constexpr int kTileH = 90;
const std::vector<uint8_t> kTile(static_cast<size_t>(kTileW) * kTileH * 4, 255);

bool build(frame::LyricsPass& pass) {
    fake::gl = fake::Context{};
    std::string error;
    const bool ok = pass.create(geode::viz::ShaderSource(&repoAssets), &error);
    if (!ok) std::printf("build failed: %s\n", error.c_str());
    return ok;
}

// One frame as geode_export_lyrics_draw runs the pass.
void drawFrame(frame::LyricsPass& pass, const LyricsCue& cue) {
    fake::gl.draws.clear();
    fake::gl.calls = 0;
    pass.stage(cue);
    const frame::FrameCtx ctx{kW, kH, 0.0, 0.0f, frame::Surface::Export, nullptr};
    if (!pass.wants(ctx)) return;
    pass.prepare(ctx);
    pass.draw({}, {0u, kW, kH});
}

void put(frame::LyricsPass& pass, int line, int keep) {
    if (!pass.has(line)) pass.put(line, keep, kTile.data(), kTileW, kTileH);
}

void nothingToShow() {
    frame::LyricsPass pass;
    check(build(pass), "the pass builds from the shipped shaders");
    drawFrame(pass, {});
    check(fake::gl.calls == 0 && fake::gl.draws.empty(), "a frame with no line is left alone");
    pass.put(0, -1, nullptr, 0, 0);
    check(pass.has(0) && fake::gl.textures.empty(), "a line with nothing to see takes no texture");
    drawFrame(pass, {0, 1.0f, -1, 0.0f});
    check(fake::gl.draws.empty(), "and draws nothing");
}

void oneLine() {
    frame::LyricsPass pass;
    build(pass);
    put(pass, 3, -1);
    fake::gl.program = 77;
    drawFrame(pass, {3, 1.0f, -1, 0.0f});
    check(fake::gl.draws.size() == 1, "one line is one draw");
    if (fake::gl.draws.size() == 1) {
        auto draw = fake::gl.draws[0];
        const auto at = geode::library::lyricsPlace(kW, kH, kTileW, kTileH, 0);
        check(draw.blending, "premultiplied blending");
        check(std::fabs(draw.uniforms["uOrigin"][0] * kW - static_cast<float>(at.x)) < 0.01f &&
                  std::fabs(draw.uniforms["uOrigin"][1] * kH - static_cast<float>(at.y)) < 0.01f,
              "the tile lies where LyricsShow puts it");
        check(std::fabs(draw.uniforms["uTiles"][0] * kTileW - kW) < 0.01f && std::fabs(draw.uniforms["uTiles"][1] * kTileH - kH) < 0.01f,
              "one tile pixel is one frame pixel");
        check(draw.uniforms["uClip"][0] == 1.0f && draw.uniforms["uDim"][0] == 0.0f && draw.uniforms["uAlpha"][0] == 1.0f,
              "shown once, over an undimmed picture");
    }
    check(fake::gl.program == 77 && !fake::gl.enabled.count(GL_BLEND) && fake::gl.texture == 0, "the caller's GL state is put back");
}

void wholeSong() {
    frame::LyricsPass pass;
    build(pass);
    bool both = true;
    for (int line = 0; line < 300; ++line) {
        const LyricsCue cue{line, 0.25f, line - 1, line > 0 ? 0.75f : 0.0f};
        if (line > 0) put(pass, line - 1, line);
        put(pass, line, line - 1);
        drawFrame(pass, cue);
        if (line == 0) continue;
        both = both && fake::gl.draws.size() == 2 && fake::gl.draws[0].uniforms["uAlpha"][0] == 0.75f &&
               fake::gl.draws[1].uniforms["uAlpha"][0] == 0.25f && fake::gl.draws[0].texture != fake::gl.draws[1].texture;
    }
    check(both, "in a fade both lines are drawn, each at its strength");
    check(fake::gl.mostTextures <= 2, "a song of any length takes two textures");
    pass.release();
    check(fake::gl.textures.empty() && fake::gl.programs.empty() && fake::gl.shaders.empty(), "nothing is left behind");
    check(!pass.has(299), "and a released pass asks for its lines again");
}

}  // namespace

int main() {
    nothingToShow();
    oneLine();
    wholeSong();
    if (failures == 0) std::printf("lyrics_pass_test: all passed\n");
    return failures == 0 ? 0 : 1;
}
