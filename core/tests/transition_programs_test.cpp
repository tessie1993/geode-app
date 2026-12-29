// Host-side checks for TransitionPrograms (core/viz/passes/Transition.hpp): the base composite program and its
// LRU of spliced GL Transitions variants. Built and run by CI ("Native host tests") with the system
// compiler, from any directory.
//
// The seam is the class's public interface (create, programFor, ready, step, uploadParamsIfNeeded, release). The
// real ShaderSource, TransitionCatalog, program::build, ProgramStager, ScenePrep and FrameBuilds run; only the system
// boundaries are faked: GL (core/tests/fakegl/GLES3/gl3.h, modelled below as names, compile counts, link results
// and uniforms per program), the
// APK's asset store (a small in-memory library) and logcat. ProgramBinaryCache is a link seam: no cache is
// passed, so it aborts if reached; GlProber's error drain is a no-op.
//
// StagedPrograms (core/viz/gl/StagedPrograms.hpp) is checked here too, over the same model: what a live surface asks
// for at creation compiles on later frames, an export has it at once, and it takes its turn with the other stagers.
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "sound/Emotion.hpp"
#include "viz/director/AutoSwitch.hpp"
#include "viz/director/Director.hpp"
#include "viz/director/DirectorStyle.hpp"
#include "viz/director/DropWarm.hpp"
#include "viz/director/StyleEnergy.hpp"
#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/gl/GlProber.hpp"
#include "viz/gl/ScenePrep.hpp"
#include "viz/gl/StagedPrograms.hpp"
#include "viz/passes/Transition.hpp"

using namespace geode::viz;

// ---- the APK's asset store, in memory -------------------------------------------------------------------
struct AAssetManager {
    std::map<std::string, std::string> files;
};
struct AAsset {
    std::string bytes;
};

extern "C" AAsset* AAssetManager_open(AAssetManager* manager, const char* filename, int /*mode*/) {
    if (manager == nullptr || filename == nullptr) return nullptr;
    const auto it = manager->files.find(filename);
    return it == manager->files.end() ? nullptr : new AAsset{it->second};
}
extern "C" off_t AAsset_getLength(AAsset* asset) { return static_cast<off_t>(asset->bytes.size()); }
extern "C" int AAsset_read(AAsset* asset, void* buf, size_t count) {
    const size_t n = std::min(count, asset->bytes.size());
    std::memcpy(buf, asset->bytes.data(), n);
    return static_cast<int>(n);
}
extern "C" void AAsset_close(AAsset* asset) { delete asset; }

extern "C" int __android_log_print(int, const char*, const char*, ...) { return 0; }

// ---- our own code's link seams --------------------------------------------------------------------------
void geode::viz::prober::drainErrors() {}
std::optional<geode::viz::ProgramKey> geode::viz::ProgramBinaryCache::keyFor(const std::string&, const std::string&) {
    std::abort();
}
GLuint geode::viz::ProgramBinaryCache::load(const ProgramKey&) { std::abort(); }
void geode::viz::ProgramBinaryCache::markRetrievable(GLuint) { std::abort(); }
void geode::viz::ProgramBinaryCache::store(const ProgramKey&, GLuint) { std::abort(); }

// ---- GL, as a small context model -----------------------------------------------------------------------
namespace fake {

// A shader whose source holds this text does not compile.
constexpr const char* kBroken = "MV_BROKEN";

struct Context {
    GLuint nextShader = 1, nextProgram = 1;
    std::set<GLuint> shaders, programs;
    std::map<GLuint, std::string> shaderSource;
    std::map<GLuint, std::set<GLuint>> attached;
    // A program links when none of its shaders is broken, as a driver refuses to link an uncompiled shader.
    std::map<GLuint, bool> linked;
    std::map<GLuint, std::vector<std::string>> locations;
    std::map<GLuint, std::map<std::string, std::vector<float>>> uniforms;
    GLuint program = 0;
    int compiles = 0;
    int locationQueries = 0;
};

Context gl;

void newContext() { gl = Context{}; }

void setUniform(GLint location, std::vector<float> values) {
    const GLuint p = gl.program;
    if (p == 0 || location < 0) return;
    const auto& names = gl.locations[p];
    if (static_cast<size_t>(location) >= names.size()) return;
    gl.uniforms[p][names[static_cast<size_t>(location)]] = std::move(values);
}

}  // namespace fake

extern "C" {
GLuint glCreateShader(GLenum) {
    const GLuint name = fake::gl.nextShader++;
    fake::gl.shaders.insert(name);
    return name;
}
void glDeleteShader(GLuint shader) { fake::gl.shaders.erase(shader); }
GLuint glCreateProgram(void) {
    const GLuint name = fake::gl.nextProgram++;
    fake::gl.programs.insert(name);
    return name;
}
void glDeleteProgram(GLuint program) {
    fake::gl.programs.erase(program);
    if (fake::gl.program == program) fake::gl.program = 0;
}
void glShaderSource(GLuint shader, GLsizei count, const GLchar* const* string, const GLint*) {
    std::string src;
    for (GLsizei i = 0; i < count; ++i) src += string[i];
    fake::gl.shaderSource[shader] = src;
}
void glCompileShader(GLuint) { ++fake::gl.compiles; }
void glGetShaderiv(GLuint shader, GLenum pname, GLint* params) {
    const bool broken = fake::gl.shaderSource[shader].find(fake::kBroken) != std::string::npos;
    *params = pname == GL_COMPILE_STATUS ? (broken ? 0 : 1) : 1;
}
void glGetShaderInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
void glAttachShader(GLuint program, GLuint shader) { fake::gl.attached[program].insert(shader); }
void glDetachShader(GLuint program, GLuint shader) { fake::gl.attached[program].erase(shader); }
void glLinkProgram(GLuint program) {
    bool ok = true;
    for (const GLuint shader : fake::gl.attached[program]) {
        if (fake::gl.shaderSource[shader].find(fake::kBroken) != std::string::npos) ok = false;
    }
    fake::gl.linked[program] = ok;
}
void glGetProgramiv(GLuint program, GLenum pname, GLint* params) {
    *params = pname == GL_LINK_STATUS ? (fake::gl.linked[program] ? 1 : 0) : 1;
}
void glGetProgramInfoLog(GLuint, GLsizei, GLsizei* length, GLchar*) {
    if (length) *length = 0;
}
// Every name has a location on a live program: the model does not parse the shader.
GLint glGetUniformLocation(GLuint program, const GLchar* name) {
    ++fake::gl.locationQueries;
    if (fake::gl.programs.count(program) == 0) return -1;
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
void glUseProgram(GLuint program) { fake::gl.program = fake::gl.programs.count(program) ? program : 0; }
void glUniform1f(GLint location, GLfloat v0) { fake::setUniform(location, {v0}); }
void glUniform1i(GLint location, GLint v0) { fake::setUniform(location, {static_cast<float>(v0)}); }
void glUniform2f(GLint location, GLfloat v0, GLfloat v1) { fake::setUniform(location, {v0, v1}); }
void glUniform2i(GLint location, GLint v0, GLint v1) {
    fake::setUniform(location, {static_cast<float>(v0), static_cast<float>(v1)});
}
void glUniform3f(GLint location, GLfloat v0, GLfloat v1, GLfloat v2) { fake::setUniform(location, {v0, v1, v2}); }
void glUniform3i(GLint location, GLint v0, GLint v1, GLint v2) {
    fake::setUniform(location, {static_cast<float>(v0), static_cast<float>(v1), static_cast<float>(v2)});
}
void glUniform4f(GLint location, GLfloat v0, GLfloat v1, GLfloat v2, GLfloat v3) {
    fake::setUniform(location, {v0, v1, v2, v3});
}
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
void check(bool ok, const std::string& what) { check(ok, what.c_str()); }

std::string entry(const char* name, const char* glsl) {
    return std::string("{\"name\":\"") + name + "\",\"glsl\":\"" + glsl +
           "\",\"paramsTypes\":{\"amount\":\"float\"},\"defaultParams\":{\"amount\":0.75}}";
}

// Five good transitions (one more than the LRU holds) and one whose GLSL does not compile.
AAssetManager assets{{
    {"shaders/composite_frag.glsl", "#version 300 es\n// __GL_TRANSITION_SOURCE__\nvoid main() {}\n"},
    {"gl_transitions.json", "[" + entry("a", "// a") + "," + entry("b", "// b") + "," + entry("c", "// c") + "," +
                                entry("d", "// d") + "," + entry("e", "// e") + "," + entry("broken", "MV_BROKEN") + "]"},
}};

constexpr const char* kVert = "#version 300 es\nvoid main() {}\n";
// A step's slice (BuildClock): the fixed 8 ms cap. Without the parallel extension one blocking compile a step anyway.
constexpr double kSlice = BuildBudget::kMaxSliceSeconds;

// The frames after a transition is asked for: the renderer steps the stager once per frame until it is idle.
void settle(TransitionPrograms& programs) {
    for (int frame = 0; frame < 16 && programs.staging(); ++frame) programs.step(frame / 60.0, kSlice);
}

// A library transition's program once its staged compile is done.
UniformCache& built(TransitionPrograms& programs, const std::string& id) {
    programs.programFor(id);
    settle(programs);
    return programs.programFor(id);
}

// Kills a compile on the render thread's frame path: beginFrame warms the next random transition and
// CompositePass::draw asks for the drawn one every frame. Neither may compile; the stager does, one blocking
// compile per step, and until then the base program answers (it draws the crossfade).
void aLibraryTransitionNeverCompilesOnTheFramePath() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    check(programs.create(kVert, &error), "the base composite program builds");
    const GLuint base = programs.programFor("fade").program();
    const int before = fake::gl.compiles;
    programs.warm("a");
    for (int frame = 0; frame < 30; ++frame) {
        check(programs.programFor("b").program() == base, "a transition not built yet draws with the base program");
    }
    check(fake::gl.compiles == before, "warming or drawing a library transition does not compile it on the frame");
    check(!programs.ready("a") && !programs.ready("b"), "a transition still compiling is not ready to start");
    check(fake::gl.programs.size() == 1, "the stager's stand-ins are deleted, only the base program is left");
    check(programs.staging(), "the stager holds the asked-for compiles");

    programs.step(0.0, kSlice);
    check(fake::gl.compiles == before + 2, "one step compiles one program (two shaders), not every queued one");
    programs.step(1.0 / 60.0, kSlice);
    check(fake::gl.compiles == before + 4, "the next step compiles the next one");
    check(!programs.staging(), "each asked-for transition was queued once, however many frames asked");

    const GLuint a = programs.programFor("a").program();
    check(a != base && programs.programFor("b").program() != base, "a compiled transition draws with its own program");
    check(programs.ready("a") && programs.ready("b") && programs.ready("fade"), "built and built-in transitions are ready");
    check(fake::gl.compiles == before + 4, "taking a compiled program from the stager compiles nothing");
}

// Kills the steady composite (no transition, layer or underlay) compiling on a frame, a frame drawn with a program
// that is not there yet, and an export waiting for it.
void theSteadyProgramIsBuiltOffTheFramePath() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    UniformCache& base = programs.programFor("fade");
    const int before = fake::gl.compiles;
    for (int frame = 0; frame < 30; ++frame) check(&programs.steady(base) == &base, "until it is built the full program answers");
    check(fake::gl.compiles == before && programs.staging(), "asking for it compiles nothing on the frame");
    settle(programs);
    UniformCache& steady = programs.steady(base);
    check(&steady != &base && steady.program() != 0 && steady.program() != base.program(), "once built it is its own program");
    check(fake::gl.compiles == before + 2, "it was compiled once");
    check(&programs.steady(base) == &steady && fake::gl.compiles == before + 2, "and is not built again");

    fake::newContext();
    TransitionPrograms exported(source, nullptr);
    exported.create(kVert, &error);
    exported.setStaged(false);
    UniformCache& full = exported.programFor("fade");
    check(&exported.steady(full) != &full, "an export has it the frame it asks");
}

// Kills an export losing its library transitions: an offscreen export draws every frame as it was asked for,
// so it builds a transition's program inline when it starts instead of crossfading while the stager works.
void anExportBuildsItsTransitionInline() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    programs.setStaged(false);
    const GLuint base = programs.programFor("fade").program();
    const int before = fake::gl.compiles;
    check(programs.ready("a"), "an export's transition is ready the frame it starts");
    check(programs.programFor("a").program() != base, "it draws with its own program");
    check(fake::gl.compiles == before + 2 && !programs.staging(), "built inline, nothing left to the stager");
}

// Kills leaking a staged program: one the stager finished but nobody took yet is deleted with the context's others.
void releaseDeletesWhatTheStagerHolds() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    programs.warm("a");
    settle(programs);
    check(fake::gl.programs.size() == 2, "the stager holds the compiled program beside the base one");
    programs.release();
    check(fake::gl.programs.empty(), "release deletes the stager's program too");
    check(programs.create(kVert, &error) && programs.programFor("a").program() == programs.programFor("fade").program(),
          "after release the transition is asked for again, not taken from the old context");
}

// Kills rebuilding a transition the driver already refused: CompositePass::draw asks for the program every
// frame of the transition, so a failed id must cost one build, fall back to the base program, and be tried
// again only after release() (a new context).
void aTransitionThatFailsToBuildIsTriedOncePerContext() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    check(programs.create(kVert, &error), "the base composite program builds");
    const GLuint base = programs.programFor("fade").program();
    check(base != 0, "a built-in style draws with the base program");

    const int before = fake::gl.compiles;
    check(built(programs, "broken").program() == base, "a transition that fails to build draws with the base program");
    const int afterFirst = fake::gl.compiles;
    check(afterFirst > before, "the stager tries to build it");
    check(!programs.ready("broken"), "a transition that failed to build is not ready: the change crossfades");
    for (int frame = 0; frame < 30; ++frame) {
        check(programs.programFor("broken").program() == base, "later frames still draw with the base program");
        programs.step(frame / 60.0, kSlice);
    }
    check(fake::gl.compiles == afterFirst, "later frames of the transition do not compile it again");
    check(built(programs, "a").program() != base, "a good transition still builds beside a failed one");

    programs.release();
    check(programs.create(kVert, &error), "the base program builds again after release");
    const int rebuilt = fake::gl.compiles;
    built(programs, "broken");
    check(fake::gl.compiles > rebuilt, "release forgets the failure, so a new context tries once more");
}

// One frame of CompositePass::draw for a library transition: bind its program, upload its params.
GLuint drawWith(TransitionPrograms& programs, const std::string& id) {
    UniformCache& program = programs.programFor(id);
    glUseProgram(program.program());
    programs.uploadParamsIfNeeded(program, programs.definition(id));
    return program.program();
}

bool hasAmount(GLuint program) {
    const auto& uniforms = fake::gl.uniforms[program];
    const auto it = uniforms.find("amount");
    return it != uniforms.end() && it->second == std::vector<float>{0.75f};
}

// Kills a stale "params already uploaded" note after an eviction: a rebuilt program is a new GL program
// with zeroed uniforms, even when its UniformCache lands on the evicted one's address. "a" is drawn, then
// evicted by "e" (which takes its freed block), then "e" is aged to the front and evicted by "a" again.
void aRebuiltTransitionGetsItsParamsAgain() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    built(programs, "a");
    const GLuint first = drawWith(programs, "a");
    check(hasAmount(first), "a library transition's params are uploaded when it is first drawn");
    built(programs, "b");
    built(programs, "c");
    built(programs, "d");
    built(programs, "e");
    check(fake::gl.programs.count(first) == 0, "a fifth transition evicts the oldest program");
    programs.programFor("b");
    programs.programFor("c");
    programs.programFor("d");
    built(programs, "a");
    const GLuint rebuilt = drawWith(programs, "a");
    check(rebuilt != first && fake::gl.programs.count(rebuilt) == 1, "the evicted transition is built again");
    check(hasAmount(rebuilt), "the rebuilt program gets its params again");
}

// Kills a per-frame name lookup: an interned uniform is asked of the driver once per program, then read from
// a slot; a rebuilt program (a new UniformCache) asks again, so it never reads the old program's locations.
void anInternedUniformIsResolvedOncePerProgram() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    UniformCache& base = programs.programFor("fade");
    const GLint first = base.loc(Uniform::uTime);
    const int asked = fake::gl.locationQueries;
    for (int frame = 0; frame < 100; ++frame) check(base.loc(Uniform::uTime) == first, "a slot returns the location it resolved");
    check(fake::gl.locationQueries == asked, "later frames do not ask the driver again");
    check(base.loc(std::string_view("uTime")) == first, "the interned and the named lookups agree");
    check(base.arrayCount(Uniform::uTouchPoints, 5) == base.arrayCount("uTouchPoints", 5), "the interned and the named array counts agree");
    check(base.loc(Uniform::uProgress) != first, "two names get two locations");

    UniformCache elsewhere(base.program() + 100);
    const int before = fake::gl.locationQueries;
    check(elsewhere.loc(Uniform::uTime) == -1, "a program the driver does not have reports no location");
    check(fake::gl.locationQueries == before + 1, "a new UniformCache resolves again instead of reusing another program's slot");
}

bool toldItsUnits(GLuint program) {
    const auto& uniforms = fake::gl.uniforms[program];
    auto is = [&](const char* name, int unit) {
        const auto it = uniforms.find(name);
        return it != uniforms.end() && it->second == std::vector<float>{static_cast<float>(unit)};
    };
    return is("uTexA", composite_unit::kTexA) && is("uTexB", composite_unit::kTexB) && is("uFlow", composite_unit::kFlow) &&
           is("uNoise", composite_unit::kNoise) && is("uUnderlay", composite_unit::kUnderlay) && is("uTexL", composite_unit::kTexL);
}

// CompositePass binds its textures to composite_unit's units and no longer sets the samplers each frame, so every
// program the composite can draw with is told them when it is built: the base, a library transition, and one
// built again after its eviction (a new program, its uniforms at zero).
void everyBuiltProgramIsToldItsSamplerUnits() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    check(toldItsUnits(programs.programFor("fade").program()), "the base program is told its sampler units when built");
    const GLuint first = built(programs, "a").program();
    check(toldItsUnits(first), "a library transition's program is told them when built");
    for (const char* id : {"b", "c", "d", "e"}) built(programs, id);
    check(fake::gl.programs.count(first) == 0, "a fifth transition evicts the oldest program");
    const GLuint rebuilt = built(programs, "a").program();
    check(rebuilt != first && toldItsUnits(rebuilt), "a program built again is told them again");
}

double steadySeconds() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

// Kills a transition step that ignores the frame's clock: with GL_KHR_parallel_shader_compile each kick is cheap and
// only the slice limits how many go, so a step given what the frame has left (BuildClock::slice) kicks one once that
// is spent, and more when the frame has room.
void aTransitionStepSpendsTheSliceItIsGiven() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    programs.onContext(true);
    for (const char* id : {"a", "b", "c"}) programs.warm(id);
    int before = fake::gl.compiles;
    programs.step(steadySeconds(), 0.0);
    check(fake::gl.compiles == before + 2, "a frame with its slice spent kicks the first program only");
    before = fake::gl.compiles;
    programs.step(steadySeconds() - 0.020, 1.0);  // begun 20 ms ago, more than the fixed 8 ms, with a second to spare
    check(fake::gl.compiles == before + 4, "a frame with room kicks the rest in one step");
    settle(programs);
    check(programs.ready("a") && programs.ready("b") && programs.ready("c"), "and every one finishes");
}

// Renderer::render's builds for one frame, over its two stagers: readyScene stages the requested scene (ScenePrep
// and the scenes' ProgramStager, as Renderer::readyScene does), the transitions step if FrameBuilds lets them, then
// a secondary target (the layer) stages if FrameBuilds lets it. A scene draws with one program here.
struct RendererModel {
    struct Frame {
        int compiles = 0;            // shaders compiled in the frame, by either stager
        int transitionCompiles = 0;  // of which by the transitions' stager
        bool switched = false;       // the requested scene came on screen this frame
        bool sceneWorked = false;    // readyScene attempted, stepped or built a scene
    };

    TransitionPrograms& transitions;
    ProgramStager sceneStager{nullptr};
    ScenePrep prep;
    FrameBuilds builds;
    std::map<std::string, GLuint> builtScenes;
    std::string requested, active, layer;
    double nowS = 0.0;
    Frame current;
    // Auto's hold (viz/director/AutoSwitch), heard and stepped on `grid` as Renderer::resolveActiveScene does.
    auto_switch::Switch hold;
    change_gate::Grid grid;
    int cause = transition_choice::kNotAuto;
    // The drop's style warmed during a build (viz/director/DropWarm), staged as Renderer::stageDropWarm does; and what
    // Renderer::resolveParams does between the scene and the secondaries (the director's step, the warm's).
    drop_warm::Warm warm;
    std::function<void()> params;

    explicit RendererModel(TransitionPrograms& programs) : transitions(programs) {}
    ~RendererModel() {
        for (const auto& scene : builtScenes) glDeleteProgram(scene.second);
    }

    static std::string sceneSource(const std::string& id) { return "#version 300 es\n// scene " + id + "\nvoid main() {}\n"; }

    bool readyScene(const std::string& id) {
        if (builtScenes.count(id) != 0) return true;
        if (!builds.sceneMayStage()) return false;
        builds.sceneWorked();
        current.sceneWorked = true;
        if (prep.retarget(id)) sceneStager.clear();
        switch (prep.next(sceneStager.idle(), nowS, sceneStager.progress())) {
            case ScenePrep::Step::Wait:
                sceneStager.step(nowS, BuildBudget::kMaxSliceSeconds);
                return false;
            case ScenePrep::Step::Attempt: {
                std::string error;
                GLuint program = 0;
                bool deferred = false;
                {
                    const ProgramStager::Attempt attempt(sceneStager);
                    program = program::build(kVert, sceneSource(id), nullptr, &error);
                    deferred = attempt.deferred();
                }
                if (deferred) {
                    glDeleteProgram(program);
                    return false;
                }
                builtScenes[id] = program;
                break;
            }
            case ScenePrep::Step::Block:
            case ScenePrep::Step::GiveUp:
                check(false, "the model's scenes build within their attempts");
                return false;
        }
        prep.done();
        sceneStager.clear();
        return true;
    }

    // `pick`: a random transition drawn and warmed this frame, as beginFrame does before the scene resolves.
    Frame frame(const std::string& pick = {}) {
        current = Frame{};
        builds.beginFrame();
        const int before = fake::gl.compiles;
        if (!pick.empty()) transitions.warm(pick);
        hold.ask(requested, active, true, std::string(),
                 [this](const std::string&) {
                     const int mark = cause;
                     cause = transition_choice::kNotAuto;
                     return mark;
                 },
                 1.0f / 60.0f, grid, {});
        const bool wholeBefore = builtScenes.count(requested) != 0;
        const bool ready = readyScene(requested);
        const bool lands = hold.lands(grid, 1.0f / 60.0f, wholeBefore, ready, false, active.empty());
        current.switched = ready && requested != active && lands;
        if (current.switched) active = requested;
        if (builds.transitionsMayStep(sceneStager.idle(), current.switched, !ready && prep.active()) &&
            transitions.staging()) {
            const int beforeStep = fake::gl.compiles;
            transitions.step(nowS, kSlice);
            builds.transitionsStepped();
            current.transitionCompiles = fake::gl.compiles - beforeStep;
        }
        if (params) params();
        if (!layer.empty() && ready) readyScene(layer);
        // Renderer::stageDropWarm: once the requested style is whole, while the stager works for nobody else.
        const std::string w = warm.id();
        if (warm.stages(requested, active, builtScenes.count(w) != 0, false, !ready, false) && !(prep.active() && prep.target() != w)) {
            readyScene(w);
        }
        current.compiles = fake::gl.compiles - before;
        nowS += 1.0 / 60.0;
        return current;
    }
};

// Kills two blocking compiles in one frame: the scenes' stager and the transitions' each compile one program a
// step (two shaders here), so a frame where both step pays for two. The scenes' stager is idle again on the frame a
// Wait step finishes its last compile, and on the switch frame (readyScene clears it), so "the scene stager is idle"
// is not enough: the transitions step only on a frame no scene was built in and that did not switch, and a
// secondary target waits a frame when the transitions took it.
void atMostOneBlockingCompilePerFrameAcrossBothStagers() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    RendererModel renderer(programs);
    renderer.requested = "first";
    for (int frame = 0; frame < 8 && renderer.active.empty(); ++frame) renderer.frame();
    check(renderer.active == "first", "the first scene builds across a few frames");

    // A random pick is warmed as the user picks a new style; the next pick is warmed on that style's switch frame.
    std::vector<RendererModel::Frame> frames;
    renderer.requested = "second";
    frames.push_back(renderer.frame("a"));  // the new style's first attempt queues its program
    frames.push_back(renderer.frame());     // a Wait step compiles it: the scenes' stager is idle after
    frames.push_back(renderer.frame("b"));  // the attempt takes it and switches
    check(frames.back().switched, "the new style comes on screen on the third frame");
    // A layer is asked for while the transitions still have work, and the next pick is warmed with it.
    renderer.layer = "layer";
    frames.push_back(renderer.frame("c"));
    for (int frame = 0; frame < 12; ++frame) frames.push_back(renderer.frame());
    check(renderer.builtScenes.count("layer") == 1, "the layer builds");
    check(!programs.staging() && programs.ready("a") && programs.ready("b") && programs.ready("c"),
          "every warmed transition compiles in the frames after");

    for (const auto& frame : frames) {
        check(frame.compiles <= 2, "a frame compiles one program at most, across both stagers");
        check(!frame.switched || frame.transitionCompiles == 0, "the switch frame compiles no transition");
        check(!(frame.sceneWorked && frame.transitionCompiles > 0), "the transitions step only on a frame no scene was built in");
    }
}

// A beat grid at `bpm`, four beats a bar, at time t (0 a phrase's first downbeat), as Rhythm reports it.
GeodeSoundFrame gridAt(float bpm, float t, float dt) {
    GeodeSoundFrame f{};
    f.bpm = bpm;
    f.beatConf = 0.8f;
    const float beat = 60.0f / bpm;
    const double beats = static_cast<double>(t) / beat;
    const long index = static_cast<long>(std::floor(beats));
    const float phase = static_cast<float>(beats - static_cast<double>(index));
    const long bar = (index / 4) % 8;
    f.beatPhase = phase;
    f.barPhase = (static_cast<float>(index % 4) + phase) / 4.0f;
    f.phrasePhase = (static_cast<float>(bar) + f.barPhase) / 8.0f;
    const bool crossed = std::floor(static_cast<double>(t - dt) / beat) < std::floor(beats);
    f.beat = crossed ? 1.0f : 0.0f;
    f.downbeat = crossed && index % 4 == 0 ? 1.0f : 0.0f;
    f.phrase = f.downbeat > 0.0f && bar == 0 ? 1.0f : 0.0f;
    return f;
}

// Pre-warm: Auto's change is asked for mid-bar, its style is staged at once (the scenes' stager compiles it over
// the next frames, the transitions' warmed pick after), and it comes on screen on the next bar line, on a frame
// that compiles nothing and builds no scene. Without the gate the same change switched on the frame that built it,
// mid-bar.
void aScheduledChangeIsWarmBeforeItsMark() {
    for (const bool gated : {true, false}) {
        fake::newContext();
        const ShaderSource source(&assets);
        TransitionPrograms programs(source, nullptr);
        std::string error;
        programs.create(kVert, &error);
        RendererModel renderer(programs);
        renderer.requested = "first";
        for (int frame = 0; frame < 8 && renderer.active.empty(); ++frame) renderer.frame();
        const float bpm = 128.0f;
        const float beat = 60.0f / bpm;
        const float dt = 1.0f / 60.0f;
        int meter = 4;
        float t = 0.0f;
        const float ask = (2.0f * 4.0f + 1.5f) * beat;
        std::vector<RendererModel::Frame> frames;
        int askedFrame = -1;
        int firstBuild = -1;
        int switched = -1;
        change_gate::Grid atSwitch;
        for (int i = 0; t < 12.0f; ++i, t += dt) {
            renderer.grid = change_gate::gridOf(gridAt(bpm, t, dt), meter);
            std::string pick;
            if (askedFrame < 0 && t >= ask) {
                askedFrame = i;
                renderer.requested = "second";
                if (gated) renderer.cause = transition_choice::kLook;
                pick = "a";
            }
            frames.push_back(renderer.frame(pick));
            if (askedFrame >= 0 && firstBuild < 0 && frames.back().sceneWorked) firstBuild = i;
            if (frames.back().switched) {
                switched = i;
                atSwitch = renderer.grid;
                break;
            }
        }
        if (!gated) {
            check(switched >= 0 && frames[static_cast<size_t>(switched)].sceneWorked &&
                      atSwitch.beatsSince(change_gate::Mark::Bar) > change_gate::kLateBeats,
                  "ungated, the change switches mid-bar on the frame that builds it");
            continue;
        }
        check(firstBuild == askedFrame, "the next style is asked for, and staged, the frame Auto asks");
        check(switched > firstBuild + 2, "well before its mark");
        check(switched >= 0 && atSwitch.beatsSince(change_gate::Mark::Bar) <= change_gate::kLateBeats && atSwitch.barInPhrase == 3,
              "it comes on screen on the next bar line");
        const RendererModel::Frame& at = frames[static_cast<size_t>(switched)];
        check(at.compiles == 0 && !at.sceneWorked && at.transitionCompiles == 0, "on a frame that compiles and builds nothing");
        check(programs.ready("a"), "with its warmed transition compiled in the frames between");
        for (int i = askedFrame; i < switched; ++i) check(!frames[static_cast<size_t>(i)].switched, "nothing switches before the mark");
    }
}

// Auto's draw pool as the shell builds it: every style its random draw takes (Catalogue's AutoDraw), one a line.
std::string autoDrawPool() {
    std::string text;
    for (const auto& id : catalogue::allIds()) {
        if (catalogue::has(catalogue::Trait::AutoDraw, id)) text += (text.empty() ? "" : "\n") + id;
    }
    return text;
}

// One play of the show (R5c), as the renderer hears it: what it warmed and when its drop's change landed.
struct Show {
    float dropAt = -1.0f;          // the drop's frame
    float askedAt = -1.0f;         // Auto's change for it reached the renderer (the shell's round trip on)
    float switchAt = -1.0f;        // and came on screen
    std::string warmAtDrop;        // the style warmed when the drop came
    bool warmWholeAtDrop = false;  // built by then
    bool everWarm = false;
    std::string dropPick;
    bool stagedAfterDrop = false;  // a style built between the drop's ask and its switch
    RendererModel::Frame atSwitch;
    change_gate::Grid gridAtSwitch;
    transition_choice::Event dropEvent = transition_choice::Event::Plain;
    float dropIntentEnergy = -2.0f;
    std::string breakdownPick;
    float breakdownIntentEnergy = -2.0f;
};

// A synthetic song at 128 BPM in 4/4 through the real director (Director), Auto's pick as the shell makes it
// (DirectorStyle's autoPick, `kRoundTrip` frames after the moment), the drop's warm (DropWarm, DirectorStyle's
// foresee) and the renderer model: a verse, a new section named at bar 7, Form's build from bar 10, the drop opening a
// section at bar 18, a breakdown at bar 26. `warmed` false: the renderer as R5a left it. `timed` false: no tempo heard.
Show playShow(uint64_t seed, bool warmed, bool timed) {
    constexpr int kRoundTrip = 6;
    {
        // A new process's Auto: an empty bag, no moment drawn yet.
        auto& shared = style_bag::detail::shared();
        std::lock_guard<std::mutex> lock(shared.lock);
        shared.bag = style_bag::Bag();
        shared.seed = 0;
        shared.momentPool.clear();
    }
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    RendererModel renderer(programs);
    const std::string pool = autoDrawPool();
    const auto lines = director::poolOf(pool);
    renderer.requested = "plasma";
    for (int frame = 0; frame < 8 && renderer.active.empty(); ++frame) renderer.frame();
    Director dir;
    geode::sound::Emotion::State feeling;
    feeling.energy = 0.7f;
    feeling.confidence = 1.0f;
    feeling.scale = 0;
    feeling.gems[geode::sound::Emotion::kPower] = 0.5f;
    feeling.gems[geode::sound::Emotion::kJoy] = 0.5f;
    feeling.epoch = 1;
    const float bpm = 128.0f;
    const float bar = 4.0f * 60.0f / bpm;
    const float dt = 1.0f / 60.0f;
    int meter = 4;
    float t = 0.0f;
    GeodeSoundFrame f{};
    int commits = 0;
    int pending = -1;
    int pendingCause = transition_choice::kNotAuto;
    director::StyleIntent pendingIntent;
    bool asked = false;
    Show show;
    renderer.params = [&] {
        dir.configure({1.0f, seed}, nullptr, renderer.active);
        dir.step(f, feeling, dt);
        if (dir.commits() != commits) {
            commits = dir.commits();
            if (dir.styleMoment()) {
                // Renderer::resolveParams: the moment on this frame's grid, its intent handed to the shell.
                renderer.hold.moment(renderer.grid);
                pendingIntent = dir.styleIntent();
                pendingCause = pendingIntent.drop ? transition_choice::kDrop : transition_choice::kLook;
                pending = kRoundTrip;
            }
        }
        if (f.drop > 0.0f) {
            show.dropAt = t;
            show.warmAtDrop = renderer.warm.id();
            show.warmWholeAtDrop = !show.warmAtDrop.empty() && renderer.builtScenes.count(show.warmAtDrop) != 0;
        }
        if (warmed) renderer.warm.step(true, dir.building(), dt, [&] { return director::foresee(dir.foreseenDrop()); });
        show.everWarm = show.everWarm || !renderer.warm.id().empty();
    };
    for (int i = 0; t < 30.0f * bar; ++i, t += dt) {
        f = gridAt(bpm, t, dt);
        const int barNo = static_cast<int>(std::floor(t / bar));
        const bool downbeat = f.downbeat > 0.0f;
        f.loudness = 0.8f;
        f.keyClarity = 0.7f;
        f.keyMajor = 1.0f;
        f.energyTrend = 0.5f;
        f.sectionId = static_cast<float>(barNo >= 27 ? 3 : barNo >= 19 ? 2 : barNo >= 7 ? 1 : 0);
        f.sectionState = static_cast<float>(barNo >= 26 ? GEODE_SECTION_BREAKDOWN : barNo >= 18 ? GEODE_SECTION_DROP
                                                                                  : barNo >= 10 ? GEODE_SECTION_BUILD
                                                                                                : GEODE_SECTION_VERSE);
        f.buildUp = barNo >= 10 && barNo < 18 ? 0.7f : 0.0f;
        if (downbeat && (barNo == 6 || barNo == 18 || barNo == 26)) f.sectionChange = 1.0f;
        if (downbeat && barNo == 18) f.drop = 1.0f;
        if (!timed) {
            f.bpm = 0.0f;
            f.beatConf = 0.0f;
        }
        renderer.grid = change_gate::gridOf(f, meter);
        if (pending == 0) {
            // The shell's round trip: it takes the moment, Auto picks, the style is asked for with its mark.
            director::publishStyleIntent(pendingIntent);
            int onScreen = -1;
            for (size_t k = 0; k < lines.size(); ++k) {
                if (lines[k] == renderer.active) onScreen = static_cast<int>(k);
            }
            const int pick = director::autoPick(pool, onScreen, true, seed);
            if (pick >= 0) {
                renderer.requested = std::string(lines[static_cast<size_t>(pick)]);
                renderer.cause = pendingCause;
            }
            if (pendingCause == transition_choice::kDrop) {
                show.askedAt = t;
                show.dropPick = renderer.requested;
                show.dropIntentEnergy = pendingIntent.energy;
                asked = true;
            } else if (pendingIntent.energy >= 0.0f && pendingIntent.energy < 0.4f) {
                show.breakdownPick = renderer.requested;
                show.breakdownIntentEnergy = pendingIntent.energy;
            } else if (!timed && barNo >= 26) {
                show.breakdownIntentEnergy = pendingIntent.energy;
            }
        }
        if (pending >= 0) --pending;
        const RendererModel::Frame frame = renderer.frame();
        if (asked && show.switchAt < 0.0f) {
            if (frame.switched) {
                show.switchAt = t;
                show.atSwitch = frame;
                show.gridAtSwitch = renderer.grid;
                const int state = renderer.grid.known ? static_cast<int>(std::lround(f.sectionState)) : -1;
                show.dropEvent = transition_choice::eventOf(renderer.hold.cause(), state);
            } else if (frame.sceneWorked) {
                show.stagedAfterDrop = true;
            }
        }
    }
    return show;
}

// The warm's own life (viz/director/DropWarm): held through the build and kKeepSeconds after, then let go and handed
// back once for eviction; a pause lets it go at once (nothing stays pinned while nothing draws); an export warms
// nothing; a warm whose build gave up quietly is not tried again until the build is over.
void theWarmLetsGo() {
    const float dt = 1.0f / 60.0f;
    std::string named = "a";
    const auto foresee = [&named] { return named; };
    drop_warm::Warm w;
    w.step(true, true, dt, foresee);
    check(w.id() == "a", "a build names the drop's style");
    for (int i = 0; i < 60; ++i) w.step(true, false, dt, foresee);
    check(w.id() == "a" && w.takeLetGo().empty(), "held a second past the build");
    for (int i = 0; i < 4 * 60; ++i) w.step(true, false, dt, foresee);
    check(w.id().empty(), "let go kKeepSeconds after it");
    check(w.takeLetGo() == "a" && w.takeLetGo().empty(), "and handed back once, to be evicted");
    w.step(true, true, dt, foresee);
    w.clear();
    check(w.id().empty() && w.takeLetGo() == "a", "a pause or a memory trim lets it go at once");
    w.step(true, true, dt, foresee);
    w.step(false, true, dt, foresee);
    check(w.id().empty(), "an export warms nothing");
    w.takeLetGo();
    w.step(true, true, dt, foresee);
    w.abandon();
    for (int i = 0; i < 120; ++i) w.step(true, true, dt, foresee);
    check(w.id().empty(), "a warm abandoned (its build would error or block) is not tried again during the build");
    named = "b";
    for (int i = 0; i < 40; ++i) w.step(true, true, dt, foresee);
    check(w.id() == "b", "another foreseen style is");
    named = "a";
    for (int i = 0; i < 5 * 60; ++i) w.step(true, false, dt, foresee);
    w.step(true, true, dt, foresee);
    check(w.id() == "a", "after the build, the abandoned style may be tried again");
}

// The build-to-drop show (R5c), red then green: while Form says build the drop's style is foreseen and warmed; at the
// drop Auto picks that very style, and its change lands on the frame Auto asks for it, inside the drop's beat, on a
// frame that builds and compiles nothing, as a drop's fast transition. As R5a left it the drop's style is built only
// after the drop. A breakdown asks for a calmer style than the drop brought; with no tempo nothing is foreseen.
void aDropLandsOnItsBeatWarm() {
    float dropEnergy = 0.0f;
    float breakdownEnergy = 0.0f;
    int breakdowns = 0;
    const float beat = 60.0f / 128.0f;
    for (const uint64_t seed : {3ull, 11ull, 29ull, 47ull, 83ull}) {
        const std::string tag = "seed " + std::to_string(seed) + ": ";
        const Show warm = playShow(seed, true, true);
        check(warm.dropAt > 0.0f && warm.askedAt > warm.dropAt && warm.switchAt > 0.0f, tag + "the drop came, Auto asked, its change landed");
        check(!warm.warmAtDrop.empty() && warm.warmWholeAtDrop, tag + "the drop's style was warmed, whole, before the drop");
        check(warm.dropPick == warm.warmAtDrop, tag + "and the drop's pick is that very style (" + warm.dropPick + " / " + warm.warmAtDrop + ")");
        check(!warm.stagedAfterDrop && warm.switchAt == warm.askedAt, tag + "it lands on the frame Auto asks for it, building nothing after the drop");
        check(warm.switchAt - warm.dropAt <= beat, tag + "within the drop's beat (" + std::to_string(warm.switchAt - warm.dropAt) + " s)");
        check(warm.atSwitch.compiles == 0 && !warm.atSwitch.sceneWorked, tag + "on a frame that compiles and builds nothing");
        check(warm.dropEvent == transition_choice::Event::Drop, tag + "as a drop's fast transition");
        check(warm.dropIntentEnergy == director::kDropEnergy, tag + "the drop asked for the top energy");
        dropEnergy += style_energy::of(warm.dropPick);
        if (!warm.breakdownPick.empty()) {
            breakdownEnergy += style_energy::of(warm.breakdownPick);
            ++breakdowns;
        }
        check(warm.breakdownIntentEnergy >= 0.0f && warm.breakdownIntentEnergy < 0.4f, tag + "the breakdown asked for a calm style");

        const Show cold = playShow(seed, false, true);
        check(cold.dropPick == warm.dropPick, tag + "R5a picks the same drop style");
        check(cold.stagedAfterDrop && cold.switchAt > warm.switchAt, tag + "but builds it only after the drop, and lands later (" +
                                                                         std::to_string(cold.switchAt - cold.dropAt) + " s after it)");
        check(cold.atSwitch.compiles == 0 && !cold.atSwitch.sceneWorked, tag + "still on a frame that builds nothing (R5a's hold)");

        std::printf("%sdrop style %s (energy %.2f): warmed lands %.3f s after the drop, R5a %.3f s; breakdown style %s (%.2f)\n", tag.c_str(),
                    warm.dropPick.c_str(), static_cast<double>(style_energy::of(warm.dropPick)), static_cast<double>(warm.switchAt - warm.dropAt),
                    static_cast<double>(cold.switchAt - cold.dropAt), warm.breakdownPick.c_str(), static_cast<double>(style_energy::of(warm.breakdownPick)));
        const Show untimed = playShow(seed, true, false);
        check(!untimed.everWarm, tag + "no tempo: nothing is foreseen or warmed");
        check(untimed.dropIntentEnergy == -1.0f && untimed.breakdownIntentEnergy == -1.0f, tag + "and no energy is asked: R5a's steps");
    }
    check(breakdowns == 5 && breakdownEnergy / 5.0f + 0.2f < dropEnergy / 5.0f,
          "a breakdown's styles run calmer than the drops' (" + std::to_string(breakdownEnergy / std::max(1, breakdowns)) + " vs " +
              std::to_string(dropEnergy / 5.0f) + ")");
}

// Kills a random pick's program lingering in the transitions' stager: a pick is warmed, the switch comes before it
// compiles (so the change crossfades), and the next pick is warmed. Nothing asks for the first one again, so once the
// stager is idle its program joins the LRU (and leaves with its eviction) instead of staying until release().
void anOrphanedPickDoesNotLingerInTheStager() {
    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms programs(source, nullptr);
    std::string error;
    programs.create(kVert, &error);
    programs.warm("a");
    check(!programs.ready("a"), "the switch comes before the pick compiles: it crossfades");
    programs.warm("b");
    settle(programs);
    const int compiled = fake::gl.compiles;
    check(programs.ready("b"), "the next pick is ready for its switch");
    check(fake::gl.compiles == compiled, "taking it compiles nothing");
    for (const char* id : {"c", "d", "e"}) built(programs, id);
    check(fake::gl.programs.size() <= 5, "the base program and an LRU of four: the orphaned pick left with its eviction");
}

// ---- StagedPrograms (core/viz/gl/StagedPrograms.hpp) ----------------------------------------------------

// The seven pass programs Renderer::onSurfaceCreated asks for, each its own fragment; `got` is what arrived.
struct PassPrograms {
    static constexpr int kCount = 7;
    std::map<int, GLuint> got;
    int answers = 0;

    static std::string frag(int i, const char* body = "") {
        return "#version 300 es\n// pass " + std::to_string(i) + "\n" + body + "\nvoid main() {}\n";
    }
    void ask(StagedPrograms& programs, int i, const char* body = "") {
        programs.request("pass " + std::to_string(i), kVert, frag(i, body), [this, i](GLuint program, const std::string&) {
            got[i] = program;
            ++answers;
        });
    }
    void askAll(StagedPrograms& programs) {
        for (int i = 0; i < kCount; ++i) ask(programs, i);
    }
    int built() const {
        int n = 0;
        for (const auto& entry : got) n += entry.second != 0 ? 1 : 0;
        return n;
    }
    void release() {
        for (const auto& entry : got) glDeleteProgram(entry.second);
        got.clear();
    }
};

// Kills the surface's first frame compiling the extras' passes: a live surface only asks for the seven, and the
// frames after build them, one blocking compile a step. Each arrives once, and the stager keeps nothing.
void aLiveSurfaceCompilesNoPassProgramOnTheCreatingFrame() {
    fake::newContext();
    StagedPrograms programs(nullptr);
    PassPrograms passes;
    passes.askAll(programs);
    check(fake::gl.compiles == 0 && fake::gl.programs.empty(), "asking for the pass programs compiles and creates nothing");
    check(passes.answers == 0 && programs.pending(), "none is there on the creating frame");
    int frames = 0;
    for (; frames < 32 && programs.pending(); ++frames) {
        const int before = fake::gl.compiles;
        programs.step(frames / 60.0, kSlice);
        check(fake::gl.compiles - before <= 2, "a step compiles one program (two shaders) at most");
    }
    check(!programs.pending() && passes.answers == PassPrograms::kCount && passes.built() == PassPrograms::kCount,
          "every pass program arrives, once, in the frames after");
    check(frames >= PassPrograms::kCount, "over at least a frame each");
    check(fake::gl.compiles == 2 * PassPrograms::kCount, "each compiled once");
    check(fake::gl.programs.size() == static_cast<size_t>(PassPrograms::kCount), "the passes own every program left");
    passes.release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "nothing is left behind");
}

// Kills an export's first frames missing a pass: with blocking builds each program is there when it is asked for,
// and one asked for before the renderer was told it is an export is built as it is told.
void anExportHasItsPassProgramsAtOnce() {
    fake::newContext();
    StagedPrograms programs(nullptr);
    programs.setStaged(false);
    PassPrograms passes;
    passes.askAll(programs);
    check(passes.built() == PassPrograms::kCount && !programs.pending(), "an export's pass programs are built as they are asked for");
    passes.release();

    StagedPrograms late(nullptr);
    PassPrograms asked;
    asked.askAll(late);
    late.step(0.0, kSlice);
    late.setStaged(false);
    check(asked.built() == PassPrograms::kCount && asked.answers == PassPrograms::kCount && !late.pending(),
          "going to blocking builds builds what was still asked for");
    asked.release();
    check(fake::gl.programs.empty(), "and the stager's own copies are deleted");
}

// Kills a stale program reaching a pass: a surface made again releases what was asked for (a lost context forgets
// it), and neither answers the old requests; a cancelled request is not answered and its program does not linger.
void aNewSurfaceAnswersNoOldRequest() {
    fake::newContext();
    StagedPrograms programs(nullptr);
    PassPrograms old;
    old.askAll(programs);
    programs.step(0.0, kSlice);
    programs.step(1.0 / 60.0, kSlice);
    programs.release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "release deletes what the stager compiled");
    check(!programs.pending() && old.answers == 0, "and answers nothing");

    old.askAll(programs);
    programs.step(0.0, kSlice);
    programs.forget();
    fake::newContext();
    programs.onContext(false);
    PassPrograms fresh;
    fresh.askAll(programs);
    for (int frame = 0; frame < 32 && programs.pending(); ++frame) programs.step(frame / 60.0, kSlice);
    check(old.answers == 0, "a lost context's requests are never answered");
    check(fresh.built() == PassPrograms::kCount, "the new context's are");
    for (const auto& entry : fresh.got) check(fake::gl.programs.count(entry.second) == 1, "with a program of the new context");
    fresh.release();

    PassPrograms gone;
    const auto ticket = programs.request("gone", kVert, PassPrograms::frag(99), [&](GLuint program, const std::string&) {
        gone.got[99] = program;
        ++gone.answers;
    });
    gone.ask(programs, 1);
    programs.step(0.0, kSlice);
    programs.cancel(ticket);
    for (int frame = 1; frame < 8 && programs.pending(); ++frame) programs.step(frame / 60.0, kSlice);
    check(gone.answers == 1 && gone.got.count(99) == 0, "a cancelled request is not answered");
    gone.release();
    check(fake::gl.programs.empty(), "and its program does not stay in the stager");

    // Morph World retargeting while its parts compile: the first build is cancelled with nothing else asked for.
    const auto first = programs.request("first", kVert, PassPrograms::frag(98), [&](GLuint, const std::string&) { ++gone.answers; });
    const auto second = programs.request("second", kVert, PassPrograms::frag(97), [&](GLuint, const std::string&) { ++gone.answers; });
    programs.step(0.0, kSlice);
    check(fake::gl.programs.size() == 1, "one of the two is compiled and waits in the stager");
    programs.cancel(first);
    programs.cancel(second);
    check(!programs.pending() && gone.answers == 1, "the last request cancelled leaves nothing pending or answered");
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "and nothing compiled for them stays");
}

// Kills a pass waiting for ever on a shader that does not build: it is answered once, with no program.
void aPassProgramThatFailsToBuildIsAnsweredWithNone() {
    fake::newContext();
    StagedPrograms programs(nullptr);
    PassPrograms passes;
    passes.ask(programs, 0, fake::kBroken);
    passes.ask(programs, 1);
    for (int frame = 0; frame < 8 && programs.pending(); ++frame) programs.step(frame / 60.0, kSlice);
    check(passes.answers == 2 && passes.got[0] == 0 && passes.got[1] != 0, "the broken one is answered with 0, the other built");
    passes.release();
    check(fake::gl.programs.empty() && fake::gl.shaders.empty(), "the failed build leaves nothing");
}

// Kills a second blocking compile in a frame from the third stager: the staged programs take the transitions' turn
// while they have work, the transitions the frames after, a secondary scene a frame neither took, and none of
// them a frame a scene was built in or that switched.
void theStagedProgramsTakeTheirTurn() {
    FrameBuilds builds;
    builds.beginFrame();
    check(builds.programsMayStep(true, false, false) && builds.transitionsMayStep(true, false, false), "a quiet frame is free");
    builds.programsStepped();
    check(!builds.transitionsMayStep(true, false, false), "the transitions wait a frame the staged programs took");
    check(!builds.sceneMayStage(), "and so does a secondary scene");
    builds.beginFrame();
    builds.sceneWorked();
    check(!builds.programsMayStep(true, false, false), "no staged program compiles on a frame a scene was built in");
    builds.beginFrame();
    check(!builds.programsMayStep(false, false, false) && !builds.programsMayStep(true, true, false) &&
              !builds.programsMayStep(true, false, true),
          "nor while the scenes' stager works, on the switch frame or with the requested scene pending");

    fake::newContext();
    const ShaderSource source(&assets);
    TransitionPrograms transitions(source, nullptr);
    std::string error;
    transitions.create(kVert, &error);
    StagedPrograms programs(nullptr);
    PassPrograms passes;
    passes.askAll(programs);
    transitions.warm("a");
    transitions.warm("b");
    for (int frame = 0; frame < 32 && (programs.pending() || transitions.staging()); ++frame) {
        const int before = fake::gl.compiles;
        builds.beginFrame();
        if (programs.pending() && builds.programsMayStep(true, false, false)) {
            programs.step(frame / 60.0, kSlice);
            builds.programsStepped();
        }
        if (transitions.staging() && builds.transitionsMayStep(true, false, false)) {
            transitions.step(frame / 60.0, kSlice);
            builds.transitionsStepped();
        }
        check(fake::gl.compiles - before <= 2, "a frame compiles one program at most, across the staged programs and the transitions");
    }
    check(passes.built() == PassPrograms::kCount && transitions.ready("a") && transitions.ready("b"), "and both finish");
    passes.release();
}

}  // namespace

int main() {
    aLibraryTransitionNeverCompilesOnTheFramePath();
    theSteadyProgramIsBuiltOffTheFramePath();
    anExportBuildsItsTransitionInline();
    releaseDeletesWhatTheStagerHolds();
    aTransitionThatFailsToBuildIsTriedOncePerContext();
    aRebuiltTransitionGetsItsParamsAgain();
    anInternedUniformIsResolvedOncePerProgram();
    everyBuiltProgramIsToldItsSamplerUnits();
    aTransitionStepSpendsTheSliceItIsGiven();
    atMostOneBlockingCompilePerFrameAcrossBothStagers();
    anOrphanedPickDoesNotLingerInTheStager();
    aScheduledChangeIsWarmBeforeItsMark();
    aDropLandsOnItsBeatWarm();
    theWarmLetsGo();
    aLiveSurfaceCompilesNoPassProgramOnTheCreatingFrame();
    anExportHasItsPassProgramsAtOnce();
    aNewSurfaceAnswersNoOldRequest();
    aPassProgramThatFailsToBuildIsAnsweredWithNone();
    theStagedProgramsTakeTheirTurn();
    if (failures != 0) {
        std::printf("%d transition programs check(s) failed\n", failures);
        return 1;
    }
    std::printf("transition programs: all checks passed\n");
    return 0;
}
