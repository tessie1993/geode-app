// Host-side checks that no feature a user switches on compiles its programs on the frame that needs them: Liquid mode's
// and Smear's flow field (core/viz/passes/Overlays.hpp), the physics layers (core/viz/physics/PhysicsLayers.hpp) and a
// fluid style's quality and injection shaders (core/viz/styles/fluid). A link the frame waits for is the longest thing a
// frame can do, and a slider, a macro or a wave can ask for one at any moment. Also the time Curl Flow and Marble Burst give a
// frame, read from the uniforms they upload.
//
// The real shaders, StagedPrograms, ProgramStager, solver and scenes run; GL is a small context model of the names
// alive, the links, and the link results waited for. The binary cache is a link seam that holds nothing, the slowest
// case (a first run), and the driver has no parallel compile, so every link is one the GL thread waits for.
#include <GLES3/gl31.h>
#include <android/asset_manager.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <map>
#include <memory>
#include <set>
#include <sstream>
#include <string>
#include <vector>

#include "viz/gl/BlueNoise.hpp"
#include "viz/gl/GlProber.hpp"
#include "viz/gl/ScenePrep.hpp"
#include "viz/gl/StagedPrograms.hpp"
#include "viz/passes/Overlays.hpp"
#include "viz/physics/PhysicsLayers.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/burst/BurstScene.hpp"
#include "viz/styles/shader/ShaderScene.hpp"
#include "viz/styles/solids/TumbleScene.hpp"
#include "viz/gl/SceneTarget.hpp"
#include "viz/sparks/SparkLayer.hpp"
#include "viz/sparks/SparkStreams.hpp"
#include "viz/styles/fluid/CurlFlowScene.hpp"
#include "viz/styles/fluid/FluidQuality.hpp"
#include "viz/styles/fluid/FluidScene.hpp"
#include "viz/styles/acid/AcidScene.hpp"
#include "viz/styles/life/LifeScene.hpp"
#include "viz/styles/mycelium/MycoScene.hpp"

using namespace geode::viz;

// ---- the APK's asset store: the repository's own files ----------------------------------------------------
struct AAssetManager {};
struct AAsset {
    std::string bytes;
};

extern "C" {
AAsset* AAssetManager_open(AAssetManager*, const char* name, int) {
    const std::string root = std::string(__FILE__).substr(0, std::string(__FILE__).rfind("core/tests/"));
    std::ifstream in(root + "app/src/main/assets/" + name, std::ios::binary);
    if (!in) return nullptr;
    std::ostringstream text;
    text << in.rdbuf();
    return new AAsset{text.str()};
}
off_t AAsset_getLength(AAsset* asset) { return static_cast<off_t>(asset->bytes.size()); }
int AAsset_read(AAsset* asset, void* to, size_t n) {
    const size_t k = std::min(n, asset->bytes.size());
    std::memcpy(to, asset->bytes.data(), k);
    return static_cast<int>(k);
}
void AAsset_close(AAsset* asset) { delete asset; }
int __android_log_print(int, const char*, const char*, ...) { return 0; }
}

// ---- our own code's link seams --------------------------------------------------------------------------
void prober::drainErrors() {}
GLuint blue_noise::createTexture(const ShaderSource&) {
    GLuint name = 0;
    glGenTextures(1, &name);
    return name;
}
std::optional<ProgramKey> ProgramBinaryCache::keyFor(const std::string&, const std::string&) { return std::nullopt; }
GLuint ProgramBinaryCache::load(const ProgramKey&) { return 0; }
void ProgramBinaryCache::markRetrievable(GLuint) {}
void ProgramBinaryCache::store(const ProgramKey&, GLuint) {}

// ---- GL, as the names alive and what the thread waited for ------------------------------------------------
namespace fake {

struct Context {
    GLuint next = 1;
    std::set<GLuint> programs, shaders, textures, framebuffers, buffers, arrays, samplers;
    int links = 0;
    int waits = 0;  // link results asked for: each holds the thread until the driver is done
    std::string refused;  // a program with a shader holding this text does not link
    bool noTargets = false;  // the driver has no memory for another framebuffer
    GLuint target = 0;       // the framebuffer bound
    GLuint bound = 0;        // the texture bound last
    std::set<GLuint> wrapping;  // the textures that repeat past their edges
    std::vector<uint8_t> picture;  // what a read of just as many bytes finds there
    int draws = 0;
    int drawsNowhere = 0;  // draws with no framebuffer of the scene's own bound: they land on the screen
    std::map<GLuint, std::string> source;
    std::map<GLuint, std::set<GLuint>> attached;
    std::vector<std::string> uniforms;  // by location
    std::map<std::string, std::vector<float>> floats;  // every glUniform1f, by name, in order
    std::map<std::string, std::vector<float>> last;    // the last glUniform1fv, glUniform4f or glUniform1ui, by name

    size_t alive() const {
        return programs.size() + shaders.size() + textures.size() + framebuffers.size() + buffers.size() + arrays.size() + samplers.size();
    }
};
Context gl;

void gen(std::set<GLuint>& into, GLsizei n, GLuint* names) {
    for (GLsizei i = 0; i < n; ++i) into.insert(names[i] = gl.next++);
}
void del(std::set<GLuint>& from, GLsizei n, const GLuint* names) {
    for (GLsizei i = 0; i < n; ++i) from.erase(names[i]);
}
void keep(GLint location, std::vector<float> value) {
    if (location >= 0 && location < static_cast<GLint>(gl.uniforms.size())) gl.last[gl.uniforms[static_cast<size_t>(location)]] = std::move(value);
}

}  // namespace fake

extern "C" {
GLuint glCreateShader(GLenum) {
    GLuint name = 0;
    fake::gen(fake::gl.shaders, 1, &name);
    return name;
}
void glDeleteShader(GLuint shader) { fake::gl.shaders.erase(shader); }
GLuint glCreateProgram(void) {
    GLuint name = 0;
    fake::gen(fake::gl.programs, 1, &name);
    return name;
}
void glDeleteProgram(GLuint program) { fake::gl.programs.erase(program); }
void glShaderSource(GLuint shader, GLsizei count, const GLchar* const* text, const GLint*) {
    for (GLsizei i = 0; i < count; ++i) fake::gl.source[shader] += text[i];
}
void glAttachShader(GLuint program, GLuint shader) { fake::gl.attached[program].insert(shader); }
void glLinkProgram(GLuint) { ++fake::gl.links; }
void glGetShaderiv(GLuint, GLenum, GLint* params) { *params = 1; }
void glGetProgramiv(GLuint program, GLenum pname, GLint* params) {
    *params = 1;
    if (pname != GL_LINK_STATUS) return;
    ++fake::gl.waits;
    for (const GLuint shader : fake::gl.attached[program]) {
        if (!fake::gl.refused.empty() && fake::gl.source[shader].find(fake::gl.refused) != std::string::npos) *params = 0;
    }
}
void glGenTextures(GLsizei n, GLuint* names) { fake::gen(fake::gl.textures, n, names); }
void glDeleteTextures(GLsizei n, const GLuint* names) {
    fake::del(fake::gl.textures, n, names);
    fake::del(fake::gl.wrapping, n, names);
}
void glGenFramebuffers(GLsizei n, GLuint* names) { fake::gen(fake::gl.framebuffers, n, names); }
void glDeleteFramebuffers(GLsizei n, const GLuint* names) { fake::del(fake::gl.framebuffers, n, names); }
void glGenBuffers(GLsizei n, GLuint* names) { fake::gen(fake::gl.buffers, n, names); }
void glDeleteBuffers(GLsizei n, const GLuint* names) { fake::del(fake::gl.buffers, n, names); }
void glGenVertexArrays(GLsizei n, GLuint* names) { fake::gen(fake::gl.arrays, n, names); }
void glDeleteVertexArrays(GLsizei n, const GLuint* names) { fake::del(fake::gl.arrays, n, names); }
void glGenSamplers(GLsizei n, GLuint* names) { fake::gen(fake::gl.samplers, n, names); }
void glDeleteSamplers(GLsizei n, const GLuint* names) { fake::del(fake::gl.samplers, n, names); }
GLenum glCheckFramebufferStatus(GLenum) { return fake::gl.noTargets ? GL_FRAMEBUFFER_UNSUPPORTED : GL_FRAMEBUFFER_COMPLETE; }
GLenum glGetError(void) { return 0; }
const GLubyte* glGetString(GLenum) { return reinterpret_cast<const GLubyte*>(""); }
void glGetIntegerv(GLenum pname, GLint* data) {
    for (int i = 0; i < (pname == GL_VIEWPORT ? 4 : 1); ++i) data[i] = 0;
}
void glGetShaderInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
void glGetProgramInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
GLint glGetUniformLocation(GLuint, const GLchar* name) {
    std::vector<std::string>& known = fake::gl.uniforms;
    const auto at = std::find(known.begin(), known.end(), name);
    if (at != known.end()) return static_cast<GLint>(at - known.begin());
    known.emplace_back(name);
    return static_cast<GLint>(known.size()) - 1;
}
void glGetUniformIndices(GLuint, GLsizei count, const GLchar* const*, GLuint* indices) {
    for (GLsizei i = 0; i < count; ++i) indices[i] = GL_INVALID_INDEX;
}
void glGetActiveUniformsiv(GLuint, GLsizei, const GLuint*, GLenum, GLint* params) { *params = 1; }
void glCompileShader(GLuint) {}
void glDetachShader(GLuint, GLuint) {}
void glUseProgram(GLuint) {}
void glUniform1f(GLint location, GLfloat value) {
    if (location >= 0 && location < static_cast<GLint>(fake::gl.uniforms.size())) fake::gl.floats[fake::gl.uniforms[static_cast<size_t>(location)]].push_back(value);
}
void glUniform1i(GLint, GLint) {}
void glUniform2f(GLint, GLfloat, GLfloat) {}
void glUniform2i(GLint, GLint, GLint) {}
void glUniform3f(GLint, GLfloat, GLfloat, GLfloat) {}
void glUniform3i(GLint, GLint, GLint, GLint) {}
void glUniform4f(GLint location, GLfloat x, GLfloat y, GLfloat z, GLfloat w) { fake::keep(location, {x, y, z, w}); }
void glUniform1ui(GLint location, GLuint value) { fake::keep(location, {static_cast<float>(value)}); }
void glUniform1fv(GLint location, GLsizei count, const GLfloat* values) { fake::keep(location, {values, values + count}); }
void glUniform2fv(GLint, GLsizei, const GLfloat*) {}
void glUniform3fv(GLint, GLsizei, const GLfloat*) {}
void glUniform4fv(GLint, GLsizei, const GLfloat*) {}
void glUniformMatrix3fv(GLint, GLsizei, GLboolean, const GLfloat*) {}
void glUniformMatrix4fv(GLint, GLsizei, GLboolean, const GLfloat*) {}
void glDepthFunc(GLenum) {}
void glReadBuffer(GLenum) {}
void glClearDepthf(GLfloat) {}
void glBindFramebuffer(GLenum, GLuint name) { fake::gl.target = name; }
void glViewport(GLint, GLint, GLsizei, GLsizei) {}
void glEnable(GLenum) {}
void glDisable(GLenum) {}
void glBlendEquation(GLenum) {}
void glBlendFunc(GLenum, GLenum) {}
void glBlendFuncSeparate(GLenum, GLenum, GLenum, GLenum) {}
void glBindVertexArray(GLuint) {}
void glDrawArrays(GLenum, GLint, GLsizei) {
    ++fake::gl.draws;
    if (fake::gl.target == 0) ++fake::gl.drawsNowhere;
}
void glDrawArraysInstanced(GLenum, GLint, GLsizei, GLsizei) {}
void glBindBuffer(GLenum, GLuint) {}
void glBufferData(GLenum, GLsizeiptr, const void*, GLenum) {}
void glEnableVertexAttribArray(GLuint) {}
void glVertexAttribPointer(GLuint, GLint, GLenum, GLboolean, GLsizei, const void*) {}
void glVertexAttribDivisor(GLuint, GLuint) {}
void glColorMask(GLboolean, GLboolean, GLboolean, GLboolean) {}
void glDepthMask(GLboolean) {}
void glStencilMask(GLuint) {}
void glPixelStorei(GLenum, GLint) {}
void glBindSampler(GLuint, GLuint) {}
void glSamplerParameteri(GLuint, GLenum, GLint) {}
void glActiveTexture(GLenum) {}
void glBindTexture(GLenum, GLuint name) { fake::gl.bound = name; }
void glTexParameteri(GLenum, GLenum pname, GLint value) {
    if (pname != GL_TEXTURE_WRAP_S) return;
    if (value == GL_REPEAT) {
        fake::gl.wrapping.insert(fake::gl.bound);
    } else {
        fake::gl.wrapping.erase(fake::gl.bound);
    }
}
void glTexImage2D(GLenum, GLint, GLint, GLsizei, GLsizei, GLint, GLenum, GLenum, const void*) {}
void glTexSubImage2D(GLenum, GLint, GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, const void*) {}
void glFramebufferTexture2D(GLenum, GLenum, GLenum, GLuint, GLint) {}
void glClearColor(GLfloat, GLfloat, GLfloat, GLfloat) {}
void glClear(GLbitfield) {}
void glInvalidateFramebuffer(GLenum, GLsizei, const GLenum*) {}
void glDrawBuffers(GLsizei, const GLenum*) {}
void glGenerateMipmap(GLenum) {}
void glTexImage3D(GLenum, GLint, GLint, GLsizei, GLsizei, GLsizei, GLint, GLenum, GLenum, const void*) {}
// Life's census of its own field: never read back, so it changes nothing here.
// The sparks' small copy of the picture is, by an export.
void glReadPixels(GLint, GLint, GLsizei w, GLsizei h, GLenum, GLenum, void* to) {
    if (to && fake::gl.picture.size() == static_cast<size_t>(w) * static_cast<size_t>(h) * 4) std::memcpy(to, fake::gl.picture.data(), fake::gl.picture.size());
}
void glGetFramebufferAttachmentParameteriv(GLenum, GLenum, GLenum, GLint* params) { *params = 77; }
void* glMapBufferRange(GLenum, GLintptr, GLsizeiptr, GLbitfield) { return nullptr; }
GLboolean glUnmapBuffer(GLenum) { return GL_TRUE; }
GLsync glFenceSync(GLenum, GLbitfield) { return nullptr; }
void glDeleteSync(GLsync) {}
GLenum glClientWaitSync(GLsync, GLbitfield, GLuint64) { return GL_TIMEOUT_EXPIRED; }
EGLContext eglGetCurrentContext(void) { return EGL_NO_CONTEXT; }
}  // extern "C"

// ---- the checks -----------------------------------------------------------------------------------------
namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

constexpr int kWidth = 1080;
constexpr int kHeight = 2400;
constexpr float kFrame = 1.0f / 60.0f;
constexpr GLuint kPicture = 900001;
// Enough frames for every program of both features, one a frame.
constexpr int kEnough = 80;

AAssetManager manager;
const ShaderSource assets(&manager);
const ProgramLoader loader{assets, nullptr};

// The renderer's frame, as far as it builds: the staged programs' turn, then what draws.
struct Frames {
    StagedPrograms programs{nullptr};
    int drawn = 0;
    int mostWaits = 0;

    template <class Draw>
    void run(const Draw& draw) {
        fake::gl.waits = 0;
        if (programs.pending()) programs.step(drawn * kFrame, BuildBudget::kMaxSliceSeconds);
        draw();
        ++drawn;
        mostWaits = std::max(mostWaits, fake::gl.waits);
    }
};

physics::PhysicsLayers::Frame picture(bool blocking = false) {
    physics::PhysicsLayers::Frame f;
    f.styleTex = kPicture;
    f.width = kWidth;
    f.height = kHeight;
    f.dt = kFrame;
    f.wallDt = kFrame;
    f.live = !blocking;
    f.blocking = blocking;
    f.zeroTex = 1;
    f.quadVao = 1;
    return f;
}

physics::Plan layers(float fluid, float particles) {
    SceneParams p;
    p.simFluid = fluid;
    p.simParticles = particles;
    return physics::planFor(p);
}

// Kills Liquid mode's and Smear's first frame: the field's 14 programs used to compile and link inside it.
void theFlowFieldNeverHoldsAFrameUp() {
    fake::gl = {};
    {
        Frames frames;
        Overlays overlays(loader, frames.programs);
        overlays.recreate();
        overlays.resize(kWidth, kHeight);
        check(fake::gl.alive() == 0, "a surface that never pours or smears builds nothing");
        frames.run([&] { check(overlays.useFlow() == nullptr, "the frame that asks draws without the field"); });
        check(fake::gl.links == 0, "and links nothing");
        check(frames.programs.pending(), "the renderer is told a build is on its way");
        while (overlays.useFlow() == nullptr && frames.drawn < kEnough) frames.run([&] { overlays.useFlow(); });
        check(frames.mostWaits == 1, "no frame waits for more than one program, the most was " + std::to_string(frames.mostWaits));
        fluid::FlowField* const field = overlays.useFlow();
        check(field != nullptr && field->available() && field->velocityTex() != 0, "the field is there, sized to the surface");
        const int links = fake::gl.links;
        for (int i = 0; i < 30; ++i) frames.run([&] { overlays.useFlow(); });
        check(fake::gl.links == links && !frames.programs.pending(), "it is built once");
        check(static_cast<int>(fake::gl.programs.size()) == links, "no stand-in is left behind");
    }
    check(fake::gl.alive() == 0, "the field takes every name with it");
}

// Kills a field finished after its surface went, and one never asked for again on the next surface.
void aFieldStillBuildingGoesWithItsSurface() {
    fake::gl = {};
    {
        Frames frames;
        Overlays overlays(loader, frames.programs);
        overlays.recreate();
        overlays.resize(kWidth, kHeight);
        for (int i = 0; i < 5; ++i) frames.run([&] { overlays.useFlow(); });
        overlays.recreate();
        check(!frames.programs.pending(), "the old surface's field is no longer built");
        while (overlays.useFlow() == nullptr && frames.drawn < 2 * kEnough) frames.run([&] { overlays.useFlow(); });
        check(overlays.useFlow() != nullptr && overlays.useFlow()->available(), "the new surface gets its own");
    }
    check(fake::gl.alive() == 0, "nothing of either is left");
}

// Kills an export whose first frames lack the flow because its programs were still on their way.
void anExportHasTheFlowOnItsFirstFrame() {
    fake::gl = {};
    StagedPrograms programs(nullptr);
    programs.setStaged(false);
    Overlays overlays(loader, programs);
    overlays.recreate();
    overlays.resize(kWidth, kHeight);
    check(overlays.useFlow() != nullptr && overlays.useFlow()->velocityTex() != 0, "an export's field is there when it asks");
    physics::PhysicsLayers physicsLayers(loader, programs);
    check(physicsLayers.run(layers(0.5f, 0.5f), picture(true)) != kPicture, "and so are its physics layers, on their first frame");
}

// Kills a refused program asked for again every frame, and a feature that then draws with half a solver.
void aFieldTheDriverRefusesIsTriedOnce() {
    fake::gl = {};
    {
        Frames frames;
        Overlays overlays(loader, frames.programs);
        overlays.recreate();
        overlays.resize(kWidth, kHeight);
        fake::gl.refused = "uCurlStrength";
        for (int i = 0; i < kEnough; ++i) frames.run([&] { overlays.useFlow(); });
        const fluid::FlowField* const field = overlays.useFlow();
        check(field != nullptr && !field->available(), "the field says it is not available");
        check(!frames.programs.pending() && fake::gl.programs.empty(), "it is not asked for again and holds no program");
        check(frames.mostWaits == 1, "a refused program holds no frame up either");
    }
    check(fake::gl.alive() == 0, "and leaves nothing");
}

// Kills the physics layers' 21 programs in three frames, and the same again each time a mix comes back from zero.
void thePhysicsLayersNeverHoldAFrameUp() {
    fake::gl = {};
    {
        Frames frames;
        physics::PhysicsLayers physicsLayers(loader, frames.programs);
        const physics::PhysicsLayers::Frame f = picture();
        const physics::Plan on = layers(0.5f, 0.5f);
        const physics::Plan off = layers(0.0f, 0.0f);
        frames.run([&] { physicsLayers.run(off, f); });
        check(fake::gl.alive() == 0 && !frames.programs.pending(), "with both mixes at zero nothing is asked for");

        GLuint shown = kPicture;
        frames.run([&] { shown = physicsLayers.run(on, f); });
        check(shown == kPicture && fake::gl.links == 0, "the frame that turns them on shows the picture and links nothing");
        for (int i = 0; i < kEnough; ++i) frames.run([&] { shown = physicsLayers.run(on, f); });
        check(shown != kPicture, "then the layers are over it");
        check(frames.mostWaits == 1, "no frame waited for more than one program, the most was " + std::to_string(frames.mostWaits));
        const int links = fake::gl.links;
        const size_t drawing = fake::gl.textures.size();

        // PhysicsPlan's idle window is two seconds.
        for (int i = 0; i < 150; ++i) frames.run([&] { physicsLayers.run(off, f); });
        check(fake::gl.textures.empty() && drawing > 0, "after the idle window their memory is freed");
        check(static_cast<int>(fake::gl.programs.size()) == links, "and their programs are kept");
        for (int i = 0; i < 4; ++i) frames.run([&] { shown = physicsLayers.run(on, f); });
        check(fake::gl.links == links, "a mix that comes back links nothing");
        check(shown != kPicture && fake::gl.textures.size() == drawing, "and is drawn again within four frames");

        physicsLayers.releaseTargets();
        check(fake::gl.textures.empty() && static_cast<int>(fake::gl.programs.size()) == links, "a memory trim keeps the programs too");
    }
    check(fake::gl.alive() == 0, "the layers take every name with them");
}

// Kills a style that draws nothing taken for one that built: the renderer keeps the picture it had only when the style
// says that its programs or buffers were refused (Scene::buildFailed).
template <class Make>
void aStyleTheDriverRefusesSaysSo(const std::string& name, const std::string& uniform, const Make& make) {
    for (const bool refuse : {false, true}) {
        fake::gl = {};
        if (refuse) fake::gl.refused = uniform;
        const std::unique_ptr<Scene> scene = make();
        scene->init();
        scene->resize(kWidth, kHeight);
        scene->prepare();
        check(scene->buildFailed() == refuse, name + (refuse ? ": a refused program is a failed build" : ": a whole build is none"));
    }
}

// Kills a fluid style building its particles again, four programs, on the first frame it is seen, and on the frame its
// quality is changed.
template <class Make>
void aFluidStylesQualityLinksNothing(const std::string& name, const Make& make) {
    for (int quality = 0; quality < fluid::quality::kTierCount; ++quality) {
        fake::gl = {};
        const std::string at = name + " at quality " + std::to_string(quality);
        std::unique_ptr<Scene> scene = make();
        SceneParams p;
        p.fluidQuality = quality;
        const auto frame = [&] {
            scene->setParams(p);
            scene->update(GeodeSoundFrame{}, kFrame);
            scene->simulate();
        };
        // As Renderer::buildScene.
        scene->setParams(p);
        scene->init();
        scene->setParams(p);
        scene->resize(kWidth, kHeight);
        scene->prepare();
        const int links = fake::gl.links;
        frame();
        check(fake::gl.links == links, at + ": the first drawn frame links nothing");
        p.fluidQuality = (quality + 1) % fluid::quality::kTierCount;
        frame();
        check(fake::gl.links == links, at + ": another quality picked while it is drawn links nothing");
        scene->release();
        scene.reset();
        check(fake::gl.alive() == 0, at + ": the style takes every name with it");
    }
}

// Kills a hidden or resting fluid that holds the targets its next step writes whole, one that comes back without them or
// without its picture, and one that draws over the screen when the driver has no memory left to give them back.
template <class Make>
void aRestingFluidKeepsOnlyItsPicture(const std::string& name, const Make& make) {
    fake::gl = {};
    std::unique_ptr<Scene> scene = make();
    SceneParams p;
    p.fluidQuality = 0;
    const auto frame = [&] {
        scene->setParams(p);
        scene->update(GeodeSoundFrame{}, kFrame);
        scene->simulate();
    };
    scene->setParams(p);
    scene->init();
    scene->resize(kWidth, kHeight);
    scene->prepare();
    frame();
    frame();
    const size_t playing = fake::gl.textures.size();
    const size_t wrapping = fake::gl.wrapping.size();
    const int links = fake::gl.links;
    scene->shedScratch();
    const size_t resting = fake::gl.textures.size();
    check(resting < playing, name + " at rest gives textures back");
    scene->shedScratch();
    check(fake::gl.textures.size() == resting, name + ": resting twice gives back nothing more");
    frame();
    check(fake::gl.textures.size() == playing && fake::gl.links == links, name + " has them again on its next frame and links nothing");
    check(fake::gl.wrapping.size() == wrapping, name + ": and they meet their edges as they did");

    // A resize copies the picture into the new grids: as many copies after a rest as without one.
    const auto resizeDraws = [&](int height) {
        fake::gl.draws = 0;
        scene->resize(kWidth, height);
        return fake::gl.draws;
    };
    const int copies = resizeDraws(kHeight / 2);
    frame();
    scene->shedScratch();
    check(resizeDraws(kHeight) == copies, name + " resized at rest keeps its picture");
    frame();

    scene->shedScratch();
    fake::gl.noTargets = true;
    fake::gl.target = 0;
    fake::gl.drawsNowhere = 0;
    frame();
    check(fake::gl.drawsNowhere == 0, name + " with no memory to go on draws nothing over the screen");
    check(fake::gl.textures.size() == resting, name + ": and leaves no half-made target");
    fake::gl.noTargets = false;
    frame();
    check(fake::gl.textures.size() == playing, name + " goes on once there is memory");
    scene->release();
    scene.reset();
    check(fake::gl.alive() == 0, name + " takes every name with it after a rest");
}

// Kills both of a fluid's injection shaders compiling on the frame that takes them.
void anInjectionEditNeverHoldsAFrameUp() {
    fake::gl = {};
    {
        bool exporting = false;
        std::string error;
        SceneHost host;
        host.onShaderError = [&error](const std::string& e) { error = e; };
        host.offscreen = [&exporting] { return exporting; };
        FluidScene scene(*styles::fluid("fluid"), loader, host);
        SceneParams p;
        scene.setParams(p);
        scene.init();
        scene.resize(kWidth, kHeight);
        scene.prepare();
        int mostWaits = 0;
        const auto frames = [&](int count) {
            mostWaits = 0;
            for (int i = 0; i < count; ++i) {
                fake::gl.waits = 0;
                scene.setParams(p);
                scene.update(GeodeSoundFrame{}, kFrame);
                scene.simulate();
                mostWaits = std::max(mostWaits, fake::gl.waits);
            }
        };
        const auto kept = [](const std::set<GLuint>& before) {
            return std::count_if(before.begin(), before.end(), [](GLuint program) { return fake::gl.programs.count(program) != 0; });
        };
        frames(2);
        const size_t own = fake::gl.programs.size();

        scene.setInjectionShaders("// force one", "// dye one");
        frames(5);
        check(mostWaits == 1, "no frame waits for more than one injection shader, the most was " + std::to_string(mostWaits));
        check(fake::gl.programs.size() == own + 2 && error.empty(), "both are in use");

        std::set<GLuint> before = fake::gl.programs;
        scene.setInjectionShaders("// force two", "// dye two");
        frames(1);
        check(kept(before) == static_cast<std::ptrdiff_t>(own + 2), "the old pair injects until the new one is whole");
        frames(5);
        check(kept(before) == static_cast<std::ptrdiff_t>(own) && fake::gl.programs.size() == own + 2, "then it is deleted");

        before = fake::gl.programs;
        fake::gl.refused = "broken";
        scene.setInjectionShaders("// force broken", "// dye three");
        const int links = fake::gl.links;
        frames(5);
        check(error.find("Link failed") == 0, "a broken injection shader is reported (" + error + ")");
        check(kept(before) == static_cast<std::ptrdiff_t>(own + 1) && fake::gl.programs.size() == own + 2, "it keeps the one it had, and the other is taken");
        check(fake::gl.links == links + 2, "and is not built again every frame");

        scene.setInjectionShaders("", "");
        frames(1);
        check(fake::gl.programs.size() == own && error.empty(), "cleared, the built-in splat is back at once");

        exporting = true;
        scene.setInjectionShaders("// force four", "// dye four");
        frames(1);
        check(fake::gl.programs.size() == own + 2, "an export has both on the frame that asked");

        exporting = false;
        scene.setInjectionShaders("// force five", "// dye five");
        frames(1);
        scene.release();
        check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "a style that goes while they compile leaves nothing");
    }
    check(fake::gl.alive() == 0, "nor does it once it is gone");
}

// Kills Curl Flow's old cut of every frame to 1/30 s, which ran a 24 fps export at 80 %.
void curlFlowRunsAtTheMusicsPaceAtAnyFrameRate() {
    struct Clocks {
        double particles = 0.0;  // the particles' steps, summed
        double wall = 0.0;
        double noise = 0.0;
    };
    const auto play = [](int fps, bool exporting) {
        fake::gl = {};
        SceneHost host;
        host.onShaderError = [](const std::string& error) { check(false, "Curl Flow reported: " + error); };
        host.offscreen = [exporting] { return exporting; };
        CurlFlowScene scene(loader, host);
        scene.setParams(SceneParams{});
        scene.init();
        scene.resize(kWidth, kHeight);
        scene.prepare();
        Clocks out;
        for (int i = 0; i < 10 * fps; ++i) {
            fake::gl.floats.clear();
            scene.update(GeodeSoundFrame{}, 1.0f / static_cast<float>(fps));
            scene.simulate();
            const std::vector<float>& times = fake::gl.floats["uTime"];  // the field's, then the particles'
            const std::vector<float>& steps = fake::gl.floats["uDt"];
            if (times.size() < 2 || steps.size() != 1) {
                check(false, "Curl Flow uploads its clocks");
                break;
            }
            out.particles += static_cast<double>(steps.front());
            out.noise = static_cast<double>(times.front());
            out.wall = static_cast<double>(times.back());
        }
        return out;
    };
    const auto near = [](double a, double b) { return std::fabs(a - b) < 0.01; };
    const double noise = play(60, true).noise;
    check(noise > 0.1, "the field churns");
    for (const bool exporting : {true, false}) {
        for (const int fps : {24, 25, 30, 60}) {
            const Clocks c = play(fps, exporting);
            check(near(c.particles, 10.0) && near(c.wall, 10.0) && near(c.noise, noise),
                  std::string(exporting ? "an export" : "a live frame") + " at " + std::to_string(fps) + " fps moves Curl Flow ten seconds in ten, it moved " +
                      std::to_string(c.particles));
        }
    }
    check(near(play(10, false).particles, 100.0 / 15.0), "a slow phone's frame steps it 1/15 s at most");
}

// Kills a Marble Burst whose dots fly, whose air churns or whose regions rise and fall by the frame count, one that goes on
// shedding dots into silence, and one that leaves a name behind once it has drawn.
void marbleBurstRunsAtTheMusicsPaceAtAnyFrameRate() {
    struct Clocks {
        double dots = 0.0;           // the dots' steps, summed
        float air = 0.0f;            // how far the stirring noise has drifted
        std::vector<float> rising;   // the regions' levels a tenth of a second into a sound
        std::vector<float> ringing;  // and ten seconds in
        std::vector<float> falling;  // and a tenth of a second after it stops
        std::vector<float> silent;   // and three seconds after
    };
    const auto play = [](int fps, bool exporting) {
        fake::gl = {};
        Clocks out;
        {
            SceneHost host;
            host.onShaderError = [](const std::string& error) { check(false, "Marble Burst reported: " + error); };
            host.offscreen = [exporting] { return exporting; };
            BurstScene scene(loader, host);
            scene.setParams(SceneParams{});
            scene.init();
            scene.resize(kWidth, kHeight);
            scene.prepare();
            GeodeSoundFrame sound{};
            const int links = fake::gl.links;
            float step = 0.0f;  // sent when it changes
            float steps = 0.0f;
            const auto frame = [&] {
                fake::gl.floats.clear();
                scene.update(sound, 1.0f / static_cast<float>(fps));
                scene.simulate();
                scene.draw(0.0f);
                if (const std::vector<float>& sent = fake::gl.floats["uDt"]; !sent.empty()) step = sent.back();
                const std::vector<float>& index = fake::gl.last["uStepIndex"];
                if (index.empty()) return;
                out.dots += static_cast<double>(step) * static_cast<double>(index.front() - steps);
                steps = index.front();
            };
            for (float& v : sound.spectrum) v = 0.6f;
            for (int i = 0; i < 10 * fps; ++i) {
                frame();
                if (i + 1 == fps / 10) out.rising = fake::gl.last["uLevels"];
            }
            out.ringing = fake::gl.last["uLevels"];
            for (float& v : sound.spectrum) v = 0.0f;
            for (int i = 0; i < 3 * fps; ++i) {
                frame();
                if (i + 1 == fps / 10) out.falling = fake::gl.last["uLevels"];
            }
            out.silent = fake::gl.last["uLevels"];
            if (const std::vector<float>& stir = fake::gl.last["uStir"]; stir.size() == 4) out.air = stir[2];
            check(fake::gl.links == links, "Marble Burst links nothing while it plays");
        }
        check(fake::gl.alive() == 0, "Marble Burst takes every name with it, its picture and depth too");
        return out;
    };
    const auto near = [](const std::vector<float>& a, const std::vector<float>& b, float by) {
        bool ok = !a.empty() && a.size() == b.size();
        for (size_t i = 0; ok && i < a.size(); ++i) ok = std::fabs(a[i] - b[i]) < by;
        return ok;
    };
    // 60 against rates a tenth of a second divides evenly.
    const Clocks want = play(60, true);
    check(std::fabs(want.dots - 13.0) < 0.01 && want.air > 0.1f, "Marble Burst's dots move thirteen seconds in thirteen, they moved " + std::to_string(want.dots));
    check(want.ringing.size() == 8 && *std::min_element(want.ringing.begin(), want.ringing.end()) > 0.2f, "a sound in every band wakes every region");
    check(!want.silent.empty() && *std::max_element(want.silent.begin(), want.silent.end()) < 0.01f, "silence puts every region to sleep, so no dot is born");
    for (const bool exporting : {true, false}) {
        for (const int fps : {30, 60, 120}) {
            const Clocks c = play(fps, exporting);
            const std::string at = std::string("Marble Burst, ") + (exporting ? "an export" : "a live frame") + " at " + std::to_string(fps) + " fps: ";
            check(std::fabs(c.dots - want.dots) < 0.01, at + "the dots' time, " + std::to_string(c.dots));
            check(std::fabs(c.air - want.air) < 0.01f, at + "the air's drift, " + std::to_string(c.air));
            check(near(c.rising, want.rising, 0.02f) && near(c.ringing, want.ringing, 0.01f), at + "the regions rise alike");
            check(near(c.falling, want.falling, 0.02f) && near(c.silent, want.silent, 0.01f), at + "and fall alike");
        }
    }
}

// Kills particles that link a program while a style plays, that are drawn with the extra effects off or when the links ask for
// none, that take the style's own picture with them where the device has no memory for their depth, that draw again while the
// clock stands but do not move, and that leave a name behind. In a style with distances of its own and in one without.
void particlesInAStyle() {
    std::string error;
    const std::string quad = loader.source("quad_vert.glsl", &error);
    struct Case {
        const char* name;
        bool asked, extras, memory;
    };
    for (const std::string style : {"shard_splinter", "foam_ember"}) {
        const std::string source = loader.source(style + "_frag.glsl", &error);
        const bool deep = SparkLayer::handsOverDepth(source);
        check(deep == (style == "shard_splinter"), style + ": whether it hands over its distances is read from its source");
        for (const Case& c : {Case{"music", true, true, true}, Case{"none asked for", false, true, true}, Case{"extra effects off", true, false, true},
                              Case{"no memory for the depth", true, true, false}}) {
            if (!deep && !c.memory) continue;
            for (const bool exporting : {true, false}) {
                fake::gl = {};
                {
                    SceneHost host;
                    host.onShaderError = [](const std::string& e) { check(e.empty(), "a style with particles reported: " + e); };
                    host.offscreen = [exporting] { return exporting; };
                    host.extraEffects = [&c] { return c.extras; };
                    std::vector<sparks::Stream> streams =
                        sparks::streamsIn(std::string("{\"particles\":[{\"name\":\"a\",\"effect\":\"motes\",\"rate\":[0,60,") + (c.asked ? "60" : "0") + "]}]}");
                    check(streams.size() == 1, "the stream is read");
                    const std::shared_ptr<const nodes::StyleLinks> links = nodes::StyleLinks::resting(sparks::propertiesOf(streams));
                    ShaderScene scene(style, quad, source, nullptr, host);
                    scene.setLayer(std::make_unique<SparkLayer>(loader, host, streams, std::vector<std::string>{*assets.readAsset("effects/motes.efk")}, links, deep));
                    scene.setLinks(links);
                    scene.setParams(SceneParams{});
                    scene.start();
                    scene.resize(kWidth, kHeight);
                    scene.build();
                    const int linked = fake::gl.links;
                    // A bright wall all over, a middling way off.
                    const auto size = sparks::ProbeSize::of(kWidth, kHeight);
                    fake::gl.picture.assign(size.bytes(), 128);
                    fake::gl.noTargets = !c.memory;
                    const SceneTarget target(5, kWidth, kHeight);
                    int most = 0;
                    for (int i = 0; i < 180; ++i) {
                        scene.step(GeodeSoundFrame{}, 1.0f, kFrame, 1.0f, kFrame);
                        glBindFramebuffer(GL_FRAMEBUFFER, 5);
                        const int before = fake::gl.draws;
                        scene.paint(0.0f);
                        most = std::max(most, fake::gl.draws - before);
                        check(fake::gl.target == 5, "the scene's target is bound again after the particles");
                        const int once = fake::gl.draws;
                        scene.paint(0.0f);
                        check(fake::gl.draws == once + 1, "a second picture of the same frame has the style alone");
                    }
                    const std::string at = style + "'s particles, " + c.name + (exporting ? ", an export" : ", live") + ": ";
                    check(fake::gl.links == linked, at + "nothing links while it plays");
                    // The style, the particles and the small copy; live, this driver never has the copy ready.
                    const bool drawn = c.extras && c.memory;
                    const int want = c.asked && drawn && exporting ? 3 : (drawn ? 2 : 1);
                    check(most == want, at + std::to_string(want) + " draws a frame at most, there were " + std::to_string(most));
                    if (want == 3) {
                        scene.step(GeodeSoundFrame{}, 1.0f, 0.0f, 1.0f, kFrame);
                        const int before = fake::gl.draws;
                        scene.paint(0.0f);
                        check(fake::gl.draws >= before + 2, at + "they stay in the picture while the clock stands");
                        scene.arrive();
                        scene.step(GeodeSoundFrame{}, 1.0f, 0.0f, 1.0f, kFrame);
                        const int back = fake::gl.draws;
                        scene.paint(0.0f);
                        check(fake::gl.draws == back + 2, at + "back after another style it has none of its last visit's, " + std::to_string(fake::gl.draws - back) + " draws");
                    }
                    const size_t held = fake::gl.alive();
                    scene.rest();
                    if (drawn) check(fake::gl.alive() == held - (deep ? 4 : 3), at + "at rest it gives back the depth, the small copy and what reads it");
                    scene.close();
                }
                check(fake::gl.alive() == 0, style + " takes every name of its particles with it");
            }
        }
    }
}

}  // namespace

int main() {
    particlesInAStyle();
    theFlowFieldNeverHoldsAFrameUp();
    aFieldStillBuildingGoesWithItsSurface();
    anExportHasTheFlowOnItsFirstFrame();
    aFieldTheDriverRefusesIsTriedOnce();
    thePhysicsLayersNeverHoldAFrameUp();
    anInjectionEditNeverHoldsAFrameUp();
    SceneHost host;
    host.onShaderError = [](const std::string& error) { check(error.empty(), "a style reported: " + error); };
    aFluidStylesQualityLinksNothing("the fluid", [&] { return std::make_unique<FluidScene>(*styles::fluid("fluid"), loader, host); });
    aFluidStylesQualityLinksNothing("Curl Flow", [&] { return std::make_unique<CurlFlowScene>(loader, host); });
    aFluidStylesQualityLinksNothing("Marble Burst", [&] { return std::make_unique<BurstScene>(loader, host); });
    aFluidStylesQualityLinksNothing("Crystal Tumble", [&] { return std::make_unique<TumbleScene>(loader, host); });
    curlFlowRunsAtTheMusicsPaceAtAnyFrameRate();
    marbleBurstRunsAtTheMusicsPaceAtAnyFrameRate();
    aRestingFluidKeepsOnlyItsPicture("the fluid", [&] { return std::make_unique<FluidScene>(*styles::fluid("fluid"), loader, host); });
    aRestingFluidKeepsOnlyItsPicture("Curl Flow", [&] { return std::make_unique<CurlFlowScene>(loader, host); });
    aRestingFluidKeepsOnlyItsPicture("Marble Burst", [&] { return std::make_unique<BurstScene>(loader, host); });
    aRestingFluidKeepsOnlyItsPicture("Crystal Tumble", [&] { return std::make_unique<TumbleScene>(loader, host); });
    aRestingFluidKeepsOnlyItsPicture("Life", [&] { return std::make_unique<LifeScene>(*styles::life("life_orbium"), loader, host); });
    aRestingFluidKeepsOnlyItsPicture("Acid", [&] { return std::make_unique<AcidScene>(*styles::acid("acid_tv"), loader, host); });
    aRestingFluidKeepsOnlyItsPicture("Mycelium", [&] { return std::make_unique<MycoScene>(*styles::myco("myco_rivals"), loader, host); });
    host.onShaderError = [](const std::string&) {};
    aStyleTheDriverRefusesSaysSo("the fluid", "uCurlStrength",
                                 [&] { return std::make_unique<FluidScene>(*styles::fluid("fluid"), loader, host); });
    aStyleTheDriverRefusesSaysSo("Curl Flow", "uPeriod", [&] { return std::make_unique<CurlFlowScene>(loader, host); });
    // One name from each of its programs: the dots' step, the dots, the bust and the bust over its background.
    for (const char* name : {"uBirthTex", "uDepthTerms", "aRegion", "uTexel"}) {
        aStyleTheDriverRefusesSaysSo(std::string("Marble Burst without ") + name, name, [&] { return std::make_unique<BurstScene>(loader, host); });
    }
    // The pieces, their shadows and the background.
    for (const char* name : {"uStone", "gl_Position = vec4(dot(uLight", "uTexel"}) {
        aStyleTheDriverRefusesSaysSo(std::string("Crystal Tumble without ") + name, name, [&] { return std::make_unique<TumbleScene>(loader, host); });
    }
    if (failures == 0) std::printf("live_builds_test: all checks passed\n");
    return failures == 0 ? 0 : 1;
}
