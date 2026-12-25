#pragma once
#include <GLES3/gl3.h>

#include <string>

#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramStager.hpp"
#include "viz/glsl/ShaderSource.hpp"

namespace geode::viz {

// composite_frag.glsl's texture units. Each program here is told them once, when it is built (a sampler keeps its
// unit until the program is linked again); CompositePass binds its textures to them every frame.
namespace composite_unit {
inline constexpr int kTexA = 0;
inline constexpr int kTexB = 1;
inline constexpr int kFlow = 2;
inline constexpr int kBloom = 3;
inline constexpr int kNoise = 4;
inline constexpr int kUnderlay = 5;
}  // namespace composite_unit

// The composite's two programs: the base one, which can run a transition and an underlay, and the steady one.
//
// Live, the steady program is compiled by its own ProgramStager in budgeted steps (step()), never by the frame
// that asks for it: it is a whole shader build, which on a slow driver is a dropped frame or more. An export builds
// inline (setStaged(false)), so its frames are the same however long the driver takes.
class TransitionPrograms {
public:
    TransitionPrograms(const ShaderSource& assets, ProgramBinaryCache* cache) : assets_(assets), cache_(cache), stager_(cache) {}
    ~TransitionPrograms() { release(); }
    // Owns the programs it builds: neither copied nor moved (viz/gl/GlHandle.hpp).
    TransitionPrograms(const TransitionPrograms&) = delete;
    TransitionPrograms& operator=(const TransitionPrograms&) = delete;

    // Compiles the base composite program; returns false with the driver log in `error`.
    bool create(const std::string& fadeVert, std::string* error);
    void release();
    // The context is gone: drops every program without a GL call.
    void forget();
    UniformCache& base() { return base_; }
    // The program for a frame with no transition or underlay: composite_frag.glsl with those left out (MV_STEADY), so
    // the pass every frame runs carries only what it uses (kb://android/games/optimize/materials). Until it is built,
    // or if it fails, the base program answers.
    UniformCache& steady();
    // Live (true, the default) or an export (false: steady() builds inline).
    void setStaged(bool staged) { staged_ = staged; }
    // The new context's GL_KHR_parallel_shader_compile, after create().
    void onContext(bool parallelCompile) { stager_.onContext(parallelCompile); }
    // Once per frame while staging(): the queued compiles that fit `sliceS` (what the frame's BuildClock has left;
    // one blocking compile at most, BuildBudget). The step that finishes the last one takes the program.
    void step(double nowS, double sliceS);
    bool staging() const { return !stager_.idle(); }

private:
    const ShaderSource& assets_;
    ProgramBinaryCache* cache_;
    OwnedProgram base_;
    OwnedProgram steady_;
    bool steadyFailed_ = false;
    std::string source_;
    std::string fadeVert_;
    ProgramStager stager_;
    bool staged_ = true;
};

}  // namespace geode::viz
