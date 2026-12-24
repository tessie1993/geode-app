// Host-side checks for Morph World's part variants (core/viz/styles/shader/ShaderScene.cpp, specializeWorld) over a
// faked GL (core/tests/fakegl): a live scene never waits for a variant's link in draw() while the driver compiles
// in the background, the every-part stock program draws until the variant is whole, an export and a driver without
// parallel compile still draw the variant on the frame that asked, a variant that fails is asked for once, only the
// opening world's variant goes to the binary cache, and every program and shader is deleted. The same for a user's
// edit of the style's shader (compilePendingIfAny): the program on screen draws until the edit is whole, and stays
// when it is broken. Then the silk's drift clock (SilkScene::stepDrift) late in a session, and the wave engine
// (LfoEngine) given a step, a rate or a period that is not a number.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "viz/gl/GlProber.hpp"
#include "viz/gl/LiveBuild.hpp"
#include "viz/gl/Program.hpp"
#include "viz/modulation/Lfo.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/shader/ShaderScene.hpp"
#include "viz/styles/silk/SilkScene.hpp"

using namespace geode::viz;

extern "C" int __android_log_print(int, const char*, const char*, ...) { return 0; }

void geode::viz::prober::drainErrors() {}
// The binary cache is a seam that holds nothing and notes the fragments it was asked for.
std::set<std::string> cachedFragments;
geode::viz::ProgramBinaryCache::ProgramBinaryCache() = default;
geode::viz::ProgramBinaryCache::~ProgramBinaryCache() = default;
std::optional<geode::viz::ProgramKey> geode::viz::ProgramBinaryCache::keyFor(const std::string&, const std::string& fragmentSrc) {
    cachedFragments.insert(fragmentSrc);
    return std::nullopt;
}
GLuint geode::viz::ProgramBinaryCache::load(const ProgramKey&) { std::abort(); }
void geode::viz::ProgramBinaryCache::markRetrievable(GLuint) { std::abort(); }
void geode::viz::ProgramBinaryCache::store(const ProgramKey&, GLuint) { std::abort(); }

#define GL_COMPLETION_STATUS_KHR 0x91B1

namespace fake {

constexpr const char* kPartsDefine = "#define WG_PARTS ";

struct Context {
    bool parallel = true;
    bool variantsBreak = false;
    std::string refused;  // a program with a shader holding this text does not link
    GLuint nextName = 1;
    std::set<GLuint> shaders, programs, textures, vaos;
    std::map<GLuint, std::string> shaderSource;
    std::map<GLuint, std::set<GLuint>> attached;
    std::map<GLuint, bool> variant;
    // Every shader source a program was given, kept once its shaders are gone.
    std::map<GLuint, std::string> text;
    // Linked and still compiling in the driver's background (the parallel extension): done when the test says.
    std::set<GLuint> compiling;
    std::map<GLuint, std::vector<std::string>> locations;
    GLuint program = 0;
    int links = 0;
    // A status the driver could only answer by finishing the compile on this thread.
    int waits = 0;
    int draws = 0;
    GLuint drawn = 0;
};

Context gl;

void finishCompiles() { gl.compiling.clear(); }

bool brokenShader(GLuint shader) {
    return gl.variantsBreak && gl.shaderSource[shader].find(kPartsDefine) != std::string::npos;
}

bool refusedProgram(GLuint program) {
    return !gl.refused.empty() && gl.text[program].find(gl.refused) != std::string::npos;
}

}  // namespace fake

extern "C" {
GLuint glCreateShader(GLenum) {
    const GLuint name = fake::gl.nextName++;
    fake::gl.shaders.insert(name);
    return name;
}
void glDeleteShader(GLuint shader) { fake::gl.shaders.erase(shader); }
GLuint glCreateProgram(void) {
    const GLuint name = fake::gl.nextName++;
    fake::gl.programs.insert(name);
    return name;
}
void glDeleteProgram(GLuint program) {
    fake::gl.programs.erase(program);
    fake::gl.compiling.erase(program);
    if (fake::gl.program == program) fake::gl.program = 0;
}
void glShaderSource(GLuint shader, GLsizei count, const GLchar* const* string, const GLint*) {
    std::string src;
    for (GLsizei i = 0; i < count; ++i) src += string[i];
    fake::gl.shaderSource[shader] = src;
}
void glCompileShader(GLuint) {}
void glGetShaderiv(GLuint shader, GLenum pname, GLint* params) {
    *params = pname == GL_COMPILE_STATUS ? (fake::brokenShader(shader) ? 0 : 1) : 1;
}
void glGetShaderInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
void glAttachShader(GLuint program, GLuint shader) {
    fake::gl.attached[program].insert(shader);
    fake::gl.text[program] += fake::gl.shaderSource[shader];
    if (fake::gl.shaderSource[shader].find(fake::kPartsDefine) != std::string::npos) fake::gl.variant[program] = true;
}
void glDetachShader(GLuint program, GLuint shader) { fake::gl.attached[program].erase(shader); }
void glLinkProgram(GLuint program) {
    ++fake::gl.links;
    if (fake::gl.parallel) fake::gl.compiling.insert(program);
}
void glGetProgramiv(GLuint program, GLenum pname, GLint* params) {
    if (pname == GL_COMPLETION_STATUS_KHR) {
        *params = fake::gl.compiling.count(program) ? GL_FALSE : GL_TRUE;
        return;
    }
    if (pname == GL_LINK_STATUS) {
        if (fake::gl.compiling.erase(program) != 0) ++fake::gl.waits;
        *params = (fake::gl.variantsBreak && fake::gl.variant[program]) || fake::refusedProgram(program) ? 0 : 1;
        return;
    }
    *params = 1;
}
void glGetProgramInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
GLint glGetUniformLocation(GLuint program, const GLchar* name) {
    if (fake::gl.programs.count(program) == 0) return -1;
    auto& names = fake::gl.locations[program];
    for (size_t i = 0; i < names.size(); ++i) {
        if (names[i] == name) return static_cast<GLint>(i);
    }
    names.emplace_back(name);
    return static_cast<GLint>(names.size() - 1);
}
void glGetUniformIndices(GLuint, GLsizei count, const GLchar* const*, GLuint* indices) {
    for (GLsizei i = 0; i < count; ++i) indices[i] = GL_INVALID_INDEX;
}
void glGetActiveUniformsiv(GLuint, GLsizei, const GLuint*, GLenum, GLint* params) { *params = 1; }
void glUseProgram(GLuint program) { fake::gl.program = fake::gl.programs.count(program) ? program : 0; }
void glUniform1f(GLint, GLfloat) {}
void glUniform1i(GLint, GLint) {}
void glUniform2f(GLint, GLfloat, GLfloat) {}
void glUniform3f(GLint, GLfloat, GLfloat, GLfloat) {}
void glUniform4f(GLint, GLfloat, GLfloat, GLfloat, GLfloat) {}
void glUniform1fv(GLint, GLsizei, const GLfloat*) {}
void glUniform2fv(GLint, GLsizei, const GLfloat*) {}
void glUniform3fv(GLint, GLsizei, const GLfloat*) {}
void glUniform4fv(GLint, GLsizei, const GLfloat*) {}
void glUniformMatrix3fv(GLint, GLsizei, GLboolean, const GLfloat*) {}
void glGenVertexArrays(GLsizei n, GLuint* arrays) {
    for (GLsizei i = 0; i < n; ++i) fake::gl.vaos.insert(arrays[i] = fake::gl.nextName++);
}
void glDeleteVertexArrays(GLsizei n, const GLuint* arrays) {
    for (GLsizei i = 0; i < n; ++i) fake::gl.vaos.erase(arrays[i]);
}
void glBindVertexArray(GLuint) {}
void glGenTextures(GLsizei n, GLuint* textures) {
    for (GLsizei i = 0; i < n; ++i) fake::gl.textures.insert(textures[i] = fake::gl.nextName++);
}
void glDeleteTextures(GLsizei n, const GLuint* textures) {
    for (GLsizei i = 0; i < n; ++i) fake::gl.textures.erase(textures[i]);
}
void glActiveTexture(GLenum) {}
void glBindTexture(GLenum, GLuint) {}
void glTexParameteri(GLenum, GLenum, GLint) {}
void glTexImage2D(GLenum, GLint, GLint, GLsizei, GLsizei, GLint, GLenum, GLenum, const void*) {}
void glTexSubImage2D(GLenum, GLint, GLint, GLint, GLsizei, GLsizei, GLenum, GLenum, const void*) {}
void glTexImage3D(GLenum, GLint, GLint, GLsizei, GLsizei, GLsizei, GLint, GLenum, GLenum, const void*) {}
void glGenerateMipmap(GLenum) {}
void glPixelStorei(GLenum, GLint) {}
void glDisable(GLenum) {}
void glGetIntegerv(GLenum, GLint* data) { *data = 2048; }
const GLubyte* glGetString(GLenum name) {
    if (name != GL_EXTENSIONS) return nullptr;
    return reinterpret_cast<const GLubyte*>(fake::gl.parallel ? "GL_OES_one GL_KHR_parallel_shader_compile GL_OES_two" : "GL_OES_one");
}
void glDrawArrays(GLenum, GLint, GLsizei) {
    ++fake::gl.draws;
    fake::gl.drawn = fake::gl.program;
}
}  // extern "C"

namespace {

int failures = 0;

void check(bool ok, const std::string& what) {
    if (!ok) {
        std::printf("FAIL: %s\n", what.c_str());
        ++failures;
    }
}

constexpr float kDt = 1.0f / 60.0f;
const char* const kVert = "#version 300 es\nvoid main() {}\n";
const char* const kFrag = "#version 300 es\n// morph world\nvoid main() {}\n";
const char* const kMine = "#version 300 es\n// mine\nvoid main() {}\n";
const char* const kNewer = "#version 300 es\n// newer\nvoid main() {}\n";
const char* const kBroken = "#version 300 es\n// broken\nvoid main() {}\n";

struct Stage {
    bool offscreen = false;
    std::string shaderError;
    std::unique_ptr<ShaderScene> scene;

    explicit Stage(bool parallel, bool export_ = false, ProgramBinaryCache* cache = nullptr) : offscreen(export_) {
        fake::gl = fake::Context{};
        fake::gl.parallel = parallel;
        SceneHost host;
        host.onShaderError = [this](const std::string& e) { shaderError = e; };
        host.offscreen = [this] { return offscreen; };
        scene = std::make_unique<ShaderScene>(catalogue::kMorphWorld, kVert, kFrag, cache, host);
        scene->init();
        scene->resize(64, 64);
        // The style's own program is built before the first frame (Scene::prepare), as the renderer does.
        scene->prepare();
        fake::finishCompiles();
        fake::gl.waits = 0;
    }

    void frame(bool drop = false) {
        GeodeSoundFrame f{};
        f.loudness = 0.9f;
        f.intensity = 0.9f;
        f.presence = 1.0f;
        f.drop = drop ? 1.0f : 0.0f;
        scene->setClockStep(kDt, 1.0f);
        scene->update(f, kDt);
        scene->draw(0.0f);
    }

    // An edit, its compile finished and the frame that takes it.
    void land(const char* source) {
        scene->setFragmentSource(source);
        frame();
        fake::finishCompiles();
        frame();
    }

    bool drew(const char* source) const { return fake::gl.text[fake::gl.drawn].find(source) != std::string::npos; }
    bool drewVariant() const { return fake::gl.variant[fake::gl.drawn]; }
    bool drewWhole() const { return fake::gl.drawn != 0 && fake::gl.compiling.count(fake::gl.drawn) == 0; }
};

void liveNeverWaitsForAVariant() {
    Stage s(true);
    const int stockLinks = fake::gl.links;
    s.frame();
    check(fake::gl.links == stockLinks + 1, "the first frame hands the variant to the driver (links " + std::to_string(fake::gl.links - stockLinks) + ")");
    check(fake::gl.waits == 0, "the frame that asks for a variant does not wait for its link");
    check(s.drewWhole() && !s.drewVariant(), "the stock program draws while the variant compiles");
    for (int i = 0; i < 5; ++i) s.frame();
    check(fake::gl.links == stockLinks + 1, "a variant still compiling is not asked for again");
    check(fake::gl.waits == 0 && !s.drewVariant() && s.drewWhole(), "nothing waits and the stock program keeps drawing, frame after frame");
    fake::finishCompiles();
    s.frame();
    check(s.drewVariant() && s.drewWhole(), "the variant draws on the first frame after the driver finished it");
    check(fake::gl.waits == 0, "a finished variant is collected without a wait");
    check(fake::gl.programs.size() == 2, "the stock program is kept beside the variant (programs " + std::to_string(fake::gl.programs.size()) + ")");

    // Drops turn the world: each one that needs a part the variant lacks goes back to the stock program until
    // its own variant is whole. The driver finishes a compile six frames after it was handed over.
    int variants = 0;
    int stockWhilePending = 0;
    bool whole = true;
    bool stockWhenLacking = true;
    int pendingFrames = 0;
    for (int i = 0; i < 3000; ++i) {
        const int before = fake::gl.links;
        s.frame(i % 50 == 0);
        if (fake::gl.links != before) {
            ++variants;
            pendingFrames = 0;
        }
        whole = whole && s.drewWhole();
        if (!fake::gl.compiling.empty()) {
            ++stockWhilePending;
            stockWhenLacking = stockWhenLacking && !s.drewVariant();
            if (++pendingFrames == 6) fake::finishCompiles();
        }
    }
    check(variants >= 2, "the drops needed new variants (" + std::to_string(variants) + ")");
    check(whole, "every frame drew a whole program");
    check(stockWhenLacking && stockWhilePending > 0, "while a new variant compiles the every-part program draws");
    check(fake::gl.waits == 0, "no frame in 3000 waited for a link (waits " + std::to_string(fake::gl.waits) + ")");
    check(fake::gl.programs.size() <= 3, "old variants are deleted (programs " + std::to_string(fake::gl.programs.size()) + ")");
    check(s.shaderError.empty(), "no shader error is reported");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty() && fake::gl.vaos.empty() && fake::gl.textures.empty(),
          "release deletes every program, shader, array and texture (programs " + std::to_string(fake::gl.programs.size()) +
              ", shaders " + std::to_string(fake::gl.shaders.size()) + ")");
}

void releaseWhileAVariantCompiles() {
    Stage s(true);
    s.frame();
    check(!fake::gl.compiling.empty(), "a variant is compiling");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes the variant still compiling and its shaders");
}

void anOverrideDropsTheVariant() {
    Stage s(true);
    s.frame();
    fake::finishCompiles();
    s.frame();
    check(s.drewVariant(), "the variant draws");
    s.scene->setFragmentSource(kMine);
    const int links = fake::gl.links;
    for (int i = 0; i < 3; ++i) s.frame(i == 0);
    fake::finishCompiles();
    s.frame();
    check(s.drew(kMine), "the override draws once it is whole");
    check(!s.drewVariant() && fake::gl.programs.size() == 1, "a shader override draws alone: the variant and the stock program are deleted");
    check(fake::gl.links == links + 1, "an override is never specialized");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes it");
}

// Kills an edit compiled and linked inside the frame that takes it.
void aLiveEditNeverWaitsForItsLink() {
    Stage s(true);
    s.land(kMine);
    check(s.drew(kMine), "the first edit draws");
    const GLuint old = fake::gl.drawn;
    const int links = fake::gl.links;
    s.scene->setFragmentSource(kNewer);
    bool oldDrew = true;
    for (int i = 0; i < 5; ++i) {
        s.frame();
        oldDrew = oldDrew && fake::gl.drawn == old && s.drewWhole();
    }
    check(oldDrew, "the old program draws while the edit compiles");
    check(fake::gl.links == links + 1, "an edit still compiling is not asked for again (links " + std::to_string(fake::gl.links - links) + ")");
    fake::finishCompiles();
    s.frame();
    check(s.drew(kNewer) && s.drewWhole(), "the edit draws on the first frame after the driver finished it");
    check(fake::gl.waits == 0, "no frame waited for a link (waits " + std::to_string(fake::gl.waits) + ")");
    check(fake::gl.programs.size() == 1 && fake::gl.shaders.empty(), "the old program is deleted");
    s.scene->release();
    check(fake::gl.programs.empty(), "release deletes the edit");
}

void aNewerEditReplacesOneStillBuilding() {
    Stage s(true);
    s.scene->setFragmentSource(kMine);
    s.frame();
    s.scene->setFragmentSource(kNewer);
    s.frame();
    check(!s.drew(kMine) && !s.drew(kNewer), "the built-in style draws while they compile");
    check(s.scene->owesPicture(), "a still picture is drawn on until the edit is in");
    fake::finishCompiles();
    s.frame();
    check(s.drew(kNewer), "the newer edit is the one that lands");
    check(!s.scene->owesPicture(), "and may stand still again");
    check(fake::gl.programs.size() == 1 && fake::gl.shaders.empty(), "the edit it replaced is deleted");
    check(fake::gl.waits == 0, "neither held a frame up");
}

void aBrokenEditKeepsTheOldProgram() {
    Stage s(true);
    s.land(kMine);
    const GLuint old = fake::gl.drawn;
    fake::gl.refused = kBroken;
    const int links = fake::gl.links;
    s.land(kBroken);
    check(s.shaderError.find("Link failed") == 0, "a broken edit is reported (" + s.shaderError + ")");
    for (int i = 0; i < 5; ++i) s.frame();
    check(fake::gl.drawn == old, "the old program keeps drawing");
    check(fake::gl.links == links + 1 && fake::gl.programs.size() == 1, "a broken edit is built once and deleted");
    s.land(kNewer);
    check(s.drew(kNewer) && s.shaderError.empty(), "an edit that builds clears the error");
}

// Kills an edit given up as stalled because the picture was held, not because the driver was slow.
void onlyTimeSpentDrawingCountsAsAStall() {
    fake::gl = fake::Context{};
    fake::gl.parallel = true;
    LiveBuild build(nullptr);
    build.onContext();
    GLuint made = 0;
    std::string error;
    const auto turn = [&](double nowS) {
        return build.turn(nowS, [&] { made = program::build(kVert, kMine, nullptr, &error); },
                          [&] {
                              glDeleteProgram(made);
                              made = 0;
                          });
    };
    build.ask(100.0);
    check(turn(100.0) == LiveBuild::Turn::Waiting, "the driver is at work");
    check(turn(400.0) == LiveBuild::Turn::Waiting, "five minutes without a frame are not a stall");
    double nowS = 400.0;
    LiveBuild::Turn last = LiveBuild::Turn::Waiting;
    for (int i = 0; i < 80 && last == LiveBuild::Turn::Waiting; ++i) last = turn(nowS += 0.5);
    check(last == LiveBuild::Turn::Stalled, "a driver that never finishes while frames are drawn is");
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "and nothing it was given is left");
}

void anExportTakesAnEditAtOnce() {
    Stage s(true, true);
    s.scene->setFragmentSource(kMine);
    s.frame();
    check(s.drew(kMine) && s.drewWhole(), "an export draws an edit on the frame that asked for it");
}

void releaseWhileAnEditCompiles() {
    Stage s(true);
    s.land(kMine);
    s.scene->setFragmentSource(kNewer);
    s.frame();
    check(!fake::gl.compiling.empty(), "an edit is compiling");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes the edit still compiling and its shaders");
}

void anExportBuildsOnTheFrame() {
    Stage s(true, true);
    s.frame();
    check(s.drewVariant(), "an export draws the variant on the frame that asked for it");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes an export's programs");
}

void withoutParallelCompileTheVariantStillLands() {
    Stage s(false);
    s.frame();
    check(s.drewVariant() && s.drewWhole(), "a driver that compiles on the GL thread draws the variant on the frame that asked");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes them");
}

void aVariantThatFailsIsAskedOnce() {
    Stage s(true);
    fake::gl.variantsBreak = true;
    const int links = fake::gl.links;
    s.frame();
    fake::finishCompiles();
    for (int i = 0; i < 20; ++i) s.frame();
    check(fake::gl.links == links + 1, "a variant that does not build is not built again every frame (links " + std::to_string(fake::gl.links - links) + ")");
    check(!s.drewVariant() && s.drewWhole(), "the stock program draws for a variant that failed");
    check(fake::gl.programs.size() == 1, "the failed variant is deleted");
    s.scene->release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes them");
}

// Kills every variant stored in the binary cache: hours of Morph World then evict the other styles' programs.
void onlyTheOpeningWorldIsCached() {
    for (const bool export_ : {false, true}) {
        cachedFragments.clear();
        ProgramBinaryCache cache;
        Stage s(true, export_, &cache);
        const int links = fake::gl.links;
        for (int i = 0; i < 3000; ++i) {
            s.frame(i > 0 && i % 50 == 0);
            fake::finishCompiles();
        }
        check(fake::gl.links >= links + 3, "the drops built new variants (" + std::to_string(fake::gl.links - links) + ")");
        check(cachedFragments.count(kFrag) == 1, "the style's own program is cached");
        check(cachedFragments.size() == 2, "and one variant, the world the seed opens with (cached " + std::to_string(cachedFragments.size()) + ")");
        s.scene->release();
    }
}

// uDrift late in a session: the slowest step the scene takes (Speed at its floor, silence, 120 fps) still moves it,
// and the wrap is a whole number of the writhe's turns (silk_step: sin(uDrift * 5.0)).
void theSilkDriftKeepsMovingLate() {
    double drift = 1000.0;
    const double step = (1.0 / 120.0) * 0.01 * 0.05;
    for (int i = 0; i < 120 * 60; ++i) SilkScene::stepDrift(drift, step);
    check(std::fabs((drift - 1000.0) - step * 120 * 60) < 1e-9, "a minute of the slowest drift near the wrap moves it by that minute (moved " + std::to_string(drift - 1000.0) + ")");
    check(static_cast<float>(drift) != 1000.0f, "the drift the shader is given moved");
    double seam = SilkScene::kDriftWrap - 1e-4;
    const double before = std::sin(seam * 5.0);
    SilkScene::stepDrift(seam, 2e-4);
    check(seam >= 0.0 && seam < 1e-3, "the drift wraps (at " + std::to_string(seam) + ")");
    check(std::fabs(std::sin(seam * 5.0) - before) < 2e-3, "the writhe is continuous across the wrap");
    double bad = 3.0;
    SilkScene::stepDrift(bad, std::nan(""));
    SilkScene::stepDrift(bad, -1.0);
    check(bad == 3.0, "a non-finite or backward step holds the drift");
}

// One bad step, rate or period must not stay in a wave: the phase stays a number, the cycle count is not moved by a
// conversion of something that is no count, and the wave carries on from where it was.
void aBadStepDoesNotStayInAWave() {
    const float nan = std::nanf("");
    const float inf = std::numeric_limits<float>::infinity();
    const GeodeSoundFrame quiet{};
    auto engine = [](LfoWave wave) {
        LfoEngine e;
        e.configs[0].enabled = true;
        e.configs[0].target = LfoTarget::Zoom;
        e.configs[0].wave = wave;
        e.configs[0].rateSeconds = 4.0f;
        e.configs[0].depth = 1.0f;
        return e;
    };
    for (const float huge : {1e30f, -1e30f, 3e9f}) {
        LfoEngine sine = engine(LfoWave::Sine);
        LfoEngine glide = engine(LfoWave::RandomGlide);
        sine.tick(kDt, quiet);
        glide.tick(kDt, quiet);
        bool finite = std::isfinite(sine.tick(huge, quiet)[0]) && std::isfinite(glide.tick(huge, quiet)[0]);
        for (int i = 0; i < 30; ++i) finite = finite && std::isfinite(sine.tick(kDt, quiet)[0]) && std::isfinite(glide.tick(kDt, quiet)[0]);
        check(finite, "a wave stepped by " + std::to_string(huge) + " stays a number");
    }
    for (const float bad : {nan, inf, -inf}) {
        LfoEngine sine = engine(LfoWave::Sine);
        LfoEngine control = engine(LfoWave::Sine);
        LfoEngine random = engine(LfoWave::Random);
        LfoEngine randomControl = engine(LfoWave::Random);
        for (int i = 0; i < 30; ++i) {
            sine.tick(kDt, quiet);
            control.tick(kDt, quiet);
            random.tick(kDt, quiet);
            randomControl.tick(kDt, quiet);
        }
        const float held = random.tick(kDt, quiet)[0];
        randomControl.tick(kDt, quiet);
        const float atBad = sine.tick(bad, quiet)[0];
        random.tick(bad, quiet);
        control.tick(0.0f, quiet);
        randomControl.tick(0.0f, quiet);
        const std::string name = std::to_string(bad);
        check(std::isfinite(atBad), "a wave stepped by " + name + " gives a number");
        bool same = true;
        bool sameRandom = true;
        for (int i = 0; i < 30; ++i) {
            same = same && sine.tick(kDt, quiet)[0] == control.tick(kDt, quiet)[0];
            sameRandom = sameRandom && random.tick(kDt, quiet)[0] == randomControl.tick(kDt, quiet)[0];
        }
        check(same, "a step of " + name + " is a stopped step: the wave carries on from where it was");
        check(sameRandom && std::isfinite(held), "a step of " + name + " draws no new random value");
    }
    for (const float bad : {nan, inf, -inf}) {
        LfoEngine wave = engine(LfoWave::Sine);
        for (int i = 0; i < 30; ++i) wave.tick(kDt, quiet);
        const float rateAdd[LfoEngine::kSlots] = {bad, bad, bad};
        const float depthAdd[LfoEngine::kSlots] = {bad, bad, bad};
        wave.tick(kDt, quiet, rateAdd, depthAdd);
        wave.configs[0].rateSeconds = bad;
        wave.tick(kDt, quiet);
        wave.configs[0].rateSeconds = 4.0f;
        bool finite = true;
        bool moves = false;
        float last = wave.tick(kDt, quiet)[0];
        for (int i = 0; i < 30; ++i) {
            const float v = wave.tick(kDt, quiet)[0];
            finite = finite && std::isfinite(v);
            moves = moves || v != last;
            last = v;
        }
        check(finite && moves, "a rate, a depth or a period of " + std::to_string(bad) + " does not stay in the wave");
    }
}

}  // namespace

int main() {
    liveNeverWaitsForAVariant();
    releaseWhileAVariantCompiles();
    anOverrideDropsTheVariant();
    aLiveEditNeverWaitsForItsLink();
    aNewerEditReplacesOneStillBuilding();
    aBrokenEditKeepsTheOldProgram();
    onlyTimeSpentDrawingCountsAsAStall();
    anExportTakesAnEditAtOnce();
    releaseWhileAnEditCompiles();
    anExportBuildsOnTheFrame();
    withoutParallelCompileTheVariantStillLands();
    aVariantThatFailsIsAskedOnce();
    onlyTheOpeningWorldIsCached();
    theSilkDriftKeepsMovingLate();
    aBadStepDoesNotStayInAWave();
    if (failures) {
        std::printf("long_session_test: %d failed\n", failures);
        return 1;
    }
    std::printf("long_session_test: all passed\n");
    return 0;
}
