#include "viz/passes/Transition.hpp"

#include "util/Log.hpp"
#include "util/Trace.hpp"

namespace geode::viz {

namespace {

constexpr const char* kTag = "Transitions";

std::string steadySource(const std::string& base) {
    const size_t versionEnd = base.find('\n') + 1;
    return base.substr(0, versionEnd) + "#define MV_STEADY 1\n" + base.substr(versionEnd);
}

// A program just built: its samplers' units (composite_unit), set once. Leaves the program current.
void assignUnits(UniformCache& p) {
    glUseProgram(p.program());
    glUniform1i(p.loc(Uniform::uTexA), composite_unit::kTexA);
    glUniform1i(p.loc(Uniform::uTexB), composite_unit::kTexB);
    glUniform1i(p.loc(Uniform::uFlow), composite_unit::kFlow);
    glUniform1i(p.loc(Uniform::uNoise), composite_unit::kNoise);
    glUniform1i(p.loc(Uniform::uUnderlay), composite_unit::kUnderlay);
    glUniform1i(p.loc(Uniform::uBloomTex), composite_unit::kBloom);
}

}  // namespace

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
    stager_.clear();
}

void TransitionPrograms::forget() {
    base_.forget();
    steady_.forget();
    steadyFailed_ = false;
    stager_.forget();
}

UniformCache& TransitionPrograms::steady() {
    if (steady_.program() != 0) return steady_;
    if (steadyFailed_ || source_.empty()) return base_;
    // Asked again only once the stager is idle: each ask for a program it has not finished queues another copy.
    if (staged_ && !stager_.idle()) return base_;
    std::string error;
    GLuint program = 0;
    if (staged_) {
        const ProgramStager::Attempt attempt(stager_);
        program = program::build(fadeVert_, steadySource(source_), cache_, &error);
        if (attempt.deferred()) {
            glDeleteProgram(program);  // the stager's empty stand-in
            return base_;
        }
    } else {
        const util::TraceSection section("geode.transitionCompile");
        program = program::build(fadeVert_, steadySource(source_), cache_, &error);
    }
    if (program == 0) {
        GEODE_LOGW(kTag, "the steady composite failed to link: %s", error.c_str());
        steadyFailed_ = true;
        return base_;
    }
    steady_.reset(program);
    assignUnits(steady_);
    return steady_;
}

void TransitionPrograms::step(double nowS, double sliceS) {
    if (stager_.idle()) return;
    stager_.step(nowS, sliceS);
    if (!stager_.idle()) return;
    steady();
    stager_.clear();
}

}  // namespace geode::viz
