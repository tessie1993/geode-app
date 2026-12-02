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
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "viz/director/AutoSwitch.hpp"
#include "viz/gl/GlProber.hpp"
#include "viz/gl/ScenePrep.hpp"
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
        if (!layer.empty() && ready) readyScene(layer);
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

}  // namespace

int main() {
    aLibraryTransitionNeverCompilesOnTheFramePath();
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
    if (failures != 0) {
        std::printf("%d transition programs check(s) failed\n", failures);
        return 1;
    }
    std::printf("transition programs: all checks passed\n");
    return 0;
}
