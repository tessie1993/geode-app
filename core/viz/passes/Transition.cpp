#include "viz/passes/Transition.hpp"

#include <algorithm>

#include "util/Log.hpp"
#include "util/Trace.hpp"

namespace geode::viz {

namespace {

constexpr const char* kAsset = "gl_transitions.json";
constexpr const char* kSourceMarker = "// __GL_TRANSITION_SOURCE__";
constexpr const char* kTag = "Transitions";

float at(const std::vector<float>& v, size_t i) { return i < v.size() ? v[i] : 0.0f; }

// A program just built: its samplers' units (composite_unit), set once. Leaves the program current.
// The stager's key for the steady variant: no catalogue id starts with a control character.
constexpr const char* kSteadyId = "\x01steady";

std::string steadySource(const std::string& base) {
    const size_t versionEnd = base.find('\n') + 1;
    return base.substr(0, versionEnd) + "#define MV_STEADY 1\n" + base.substr(versionEnd);
}

void assignUnits(UniformCache& p) {
    glUseProgram(p.program());
    glUniform1i(p.loc(Uniform::uTexA), composite_unit::kTexA);
    glUniform1i(p.loc(Uniform::uTexB), composite_unit::kTexB);
    glUniform1i(p.loc(Uniform::uFlow), composite_unit::kFlow);
    glUniform1i(p.loc(Uniform::uNoise), composite_unit::kNoise);
    glUniform1i(p.loc(Uniform::uUnderlay), composite_unit::kUnderlay);
    glUniform1i(p.loc(Uniform::uTexL), composite_unit::kTexL);
    glUniform1i(p.loc(Uniform::uBloomTex), composite_unit::kBloom);
}

}  // namespace

const std::vector<TransitionCatalog::Def>& TransitionCatalog::library() {
    if (loaded_) return library_;
    loaded_ = true;
    const auto text = assets_.readAsset(kAsset);
    if (!text) return library_;
    library_ = parseTransitionLibrary(*text);
    for (size_t i = 0; i < library_.size(); ++i) byName_[library_[i].name] = i;
    return library_;
}

std::vector<std::string> TransitionCatalog::builtInIds() {
    std::vector<std::string> ids;
    for (int i = 0; i <= static_cast<int>(TransitionStyle::Zoom); i++) ids.emplace_back(transitionStyleId(static_cast<TransitionStyle>(i)));
    return ids;
}

std::vector<std::string> TransitionCatalog::allIds() {
    std::vector<std::string> ids = builtInIds();
    for (const auto& def : library()) ids.push_back(def.name);
    return ids;
}

const TransitionCatalog::Def* TransitionCatalog::definition(const std::string& id) {
    if (builtIn(id)) return nullptr;
    library();
    const auto it = byName_.find(id);
    return it == byName_.end() ? nullptr : &library_[it->second];
}

std::optional<TransitionStyle> TransitionCatalog::builtIn(const std::string& id) {
    for (int i = 0; i <= static_cast<int>(TransitionStyle::Zoom); i++) {
        const auto style = static_cast<TransitionStyle>(i);
        if (id == transitionStyleId(style)) return style;
    }
    return std::nullopt;
}

std::string TransitionCatalog::spliceInto(const std::string& base, const Def& def) {
    const size_t versionEnd = base.find('\n') + 1;
    std::string withDefine = base.substr(0, versionEnd) + "#define MV_TRANSITION 1\n" + base.substr(versionEnd);
    const size_t marker = withDefine.find(kSourceMarker);
    if (marker != std::string::npos) withDefine.replace(marker, std::char_traits<char>::length(kSourceMarker), def.glsl);
    return withDefine;
}

void TransitionCatalog::uploadParams(GLuint program, const Def& def) {
    for (const auto& p : def.params) {
        const GLint loc = glGetUniformLocation(program, p.name.c_str());
        if (loc < 0) continue;
        const auto& v = p.values;
        if (p.type == "float") glUniform1f(loc, at(v, 0));
        else if (p.type == "int" || p.type == "bool") glUniform1i(loc, static_cast<GLint>(at(v, 0)));
        else if (p.type == "vec2") glUniform2f(loc, at(v, 0), at(v, 1));
        else if (p.type == "vec3") glUniform3f(loc, at(v, 0), at(v, 1), at(v, 2));
        else if (p.type == "vec4") glUniform4f(loc, at(v, 0), at(v, 1), at(v, 2), at(v, 3));
        else if (p.type == "ivec2") glUniform2i(loc, static_cast<GLint>(at(v, 0)), static_cast<GLint>(at(v, 1)));
        else if (p.type == "ivec3") glUniform3i(loc, static_cast<GLint>(at(v, 0)), static_cast<GLint>(at(v, 1)), static_cast<GLint>(at(v, 2)));
    }
}

bool TransitionPrograms::create(const std::string& fadeVert, std::string* error) {
    release();
    fadeVert_ = fadeVert;
    const auto source = assets_.load("composite_frag.glsl", error);
    if (!source) return false;
    source_ = *source;
    const util::TraceSection section("geode.transitionCompile");
    const GLuint program = program::build(fadeVert_, source_, cache_, error);
    if (program == 0) return false;
    base_.reset(program);
    assignUnits(base_);
    return true;
}

void TransitionPrograms::release() {
    base_.release();
    steady_.release();
    steadyFailed_ = false;
    lru_.clear();  // each program goes with its entry
    failed_.clear();
    stager_.clear();
    pending_.clear();
    uploadedFor_ = nullptr;
    uploadedDef_ = nullptr;
}

void TransitionPrograms::forget() {
    base_.forget();
    steady_.forget();
    steadyFailed_ = false;
    for (auto& entry : lru_) entry.second->forget();
    lru_.clear();
    failed_.clear();
    stager_.forget();
    pending_.clear();
    uploadedFor_ = nullptr;
    uploadedDef_ = nullptr;
}

UniformCache& TransitionPrograms::steady(UniformCache& full) {
    if (steady_.program() != 0) return steady_;
    if (steadyFailed_ || source_.empty()) return full;
    if (compiling(kSteadyId)) return full;
    std::string error;
    bool placeholder = false;
    const GLuint program = build(kSteadyId, steadySource(source_), &error, &placeholder);
    if (placeholder) return full;
    if (program == 0) {
        GEODE_LOGW(kTag, "the steady composite failed to link: %s", error.c_str());
        steadyFailed_ = true;
        return full;
    }
    steady_.reset(program);
    assignUnits(steady_);
    return steady_;
}

UniformCache& TransitionPrograms::programFor(const std::string& id) {
    if (TransitionCatalog::builtIn(id)) return base_;
    for (auto it = lru_.begin(); it != lru_.end(); ++it) {
        if (it->first == id) {
            lru_.splice(lru_.end(), lru_, it);
            return *lru_.back().second;
        }
    }
    if (failed_.count(id) != 0 || compiling(id)) return base_;
    const TransitionCatalog::Def* def = definition(id);
    if (!def) return base_;
    std::string error;
    bool placeholder = false;
    const GLuint program = build(id, TransitionCatalog::spliceInto(source_, *def), &error, &placeholder);
    if (placeholder) return base_;
    if (program == 0) {
        GEODE_LOGW(kTag, "\"%s\" failed to link: %s", id.c_str(), error.c_str());
        failed_.insert(id);
        return base_;
    }
    while (lru_.size() >= kMaxPrograms) {
        if (lru_.front().second.get() == uploadedFor_) uploadedFor_ = nullptr;
        lru_.pop_front();  // deletes its program
    }
    lru_.emplace_back(id, std::make_unique<OwnedProgram>(program));
    assignUnits(*lru_.back().second);
    return *lru_.back().second;
}

// Asked again only once the stager is idle: each ask for a program it has not finished queues another copy. Tested
// before the source is put together, which would otherwise be copied and dropped on every frame of the wait.
bool TransitionPrograms::compiling(const std::string& id) const {
    return staged_ && pending_.count(id) != 0 && !stager_.idle();
}

GLuint TransitionPrograms::build(const std::string& id, const std::string& source, std::string* error,
                                 bool* placeholder) {
    *placeholder = false;
    if (!staged_) {
        const util::TraceSection section("geode.transitionCompile");
        return program::build(fadeVert_, source, cache_, error);
    }
    GLuint program = 0;
    bool deferred = false;
    {
        const ProgramStager::Attempt attempt(stager_);
        program = program::build(fadeVert_, source, cache_, error);
        deferred = attempt.deferred();
    }
    if (deferred) {
        glDeleteProgram(program);  // the stager's empty stand-in
        pending_.insert(id);
        *placeholder = true;
        return 0;
    }
    pending_.erase(id);
    return program;
}

bool TransitionPrograms::ready(const std::string& id) { return TransitionCatalog::builtIn(id) || !isBase(programFor(id)); }

void TransitionPrograms::step(double nowS, double sliceS) {
    if (stager_.idle()) return;
    stager_.step(nowS, sliceS);
    if (!stager_.idle()) return;
    // Done: each finished program joins the LRU now, not when asked for. A random pick the switch came too early
    // for is never asked for again, and in the stager it would stay until release(); in the LRU it is evicted.
    const std::set<std::string> finished = pending_;
    for (const std::string& id : finished) {
        if (id == kSteadyId) {
            steady(base_);
        } else {
            programFor(id);
        }
    }
    stager_.clear();
}

void TransitionPrograms::warm(const std::string& id) {
    if (!source_.empty()) programFor(id);
}

void TransitionPrograms::uploadParamsIfNeeded(UniformCache& program, const TransitionCatalog::Def* def) {
    if (def && (&program != uploadedFor_ || def != uploadedDef_)) {
        TransitionCatalog::uploadParams(program.program(), *def);
        // The params wrote the program's uniforms by name, behind the cache's back.
        program.forgetValues();
        uploadedFor_ = &program;
        uploadedDef_ = def;
    }
}

}  // namespace geode::viz
