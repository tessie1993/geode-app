#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <functional>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

#include "viz/gl/Program.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/gl/LiveBuild.hpp"
#include "viz/styles/fluid/FluidEmitters.hpp"
#include "viz/styles/fluid/FluidMath.hpp"
#include "viz/gl/ProgramLoader.hpp"

namespace geode::viz::fluid {

// The stable-fluids solver on half-float grids (after Dobryakov's WebGL fluid),
// velocity-only for the flow field. Per step:
//
//   advect velocity (MacCormack when `macCormack`, else semi-Lagrangian) and temperature
//   -> every splat of the frame in one batched pass per field
//   -> vorticity confinement and buoyancy, one pass
//   -> divergence, then the pressure solve as a multigrid V-cycle (FluidMath planPressureSolve
//      spends the user's "Solver iterations" budget), then the gradient subtraction
//   -> dye: splats, then advection the same way as the velocity.
//
// The temperature field exists only for a style that asks for it (`setTemperature`): the smoke,
// lava and aurora looks read it, and buoyancy turns it into lift.
class FluidSim {
public:
    FluidSim(const ProgramLoader& loader, bool velocityOnly = false) : loader_(loader), velocityOnly_(velocityOnly) {}
    ~FluidSim() { release(); }
    FluidSim(const FluidSim&) = delete;
    FluidSim& operator=(const FluidSim&) = delete;

    int simRes = 128;
    int dyeRes = 512;
    float densityDissipation = 1.0f;
    float velocityDissipation = 0.2f;
    float pressureDamp = 0.8f;
    int pressureIterations = 20;
    float curlStrength = 30.0f;
    // False while nobody shows the dye: its splats and its advection, the dearest passes of a step, are not run and
    // the field stays as it was. The velocity and the heat step on.
    bool dyeOn = true;
    float dyeCeiling = 0.0f;
    float chromaticAging = 0.0f;
    float audioBass = 0.0f;
    float audioMid = 0.0f;
    float audioTreble = 0.0f;
    float audioEnergy = 0.0f;
    float audioBeat = 0.0f;
    float timeSeconds = 0.0f;
    // Second-order advection (FluidQuality's tier decides); off costs nothing, on costs one extra
    // pass per field and a scratch target per field.
    bool macCormack = false;
    // Lift per unit of heat, sim units / s^2, and the heat a splat centre gets this frame
    // (FluidMath heatInjection), and the cooling rate per second. Read only with a temperature field.
    float buoyancy = 0.0f;
    float heat = 0.0f;
    float cooling = 0.5f;
    std::function<void(const std::string&)> onShaderError = [](const std::string&) {};
    // Whether this sim's frames are an export's (SceneHost::offscreen); unset reads as live.
    std::function<bool()> offscreen;

    bool available() const { return available_; }
    const Formats& texFormats() const { return formats_; }
    float aspect() const { return aspect_; }
    float flowScale() const { return 2.0f * rdx_ / static_cast<float>(velocity_ ? velocity_->height() : 128); }
    GLuint dyeTex() const { return dye_ ? dye_->read().tex() : 0; }
    GLuint velocityTex() const { return velocity_ ? velocity_->read().tex() : 0; }
    int velocityGridHeight() const { return velocity_ ? velocity_->height() : 128; }
    int velocityGridWidth() const { return velocity_ ? velocity_->width() : 128; }
    /** Cells per sim unit: a velocity times dt times this, over the grid size, is a uv displacement. */
    float rdx() const { return rdx_; }
    /** The heat field, the velocity grid's size; 0 for a style without one (samples as zero). */
    GLuint temperatureTex() const { return temperature_ ? temperature_->read().tex() : 0; }
    /** Whether this sim carries a temperature field; takes effect at the next grid allocation. */
    void setTemperature(bool on);

    void create();
    bool resize(int w, int h);
    bool applyResolution(int newSimRes, int newDyeRes);
    void setInjectionShaders(const std::string& forceSrc, const std::string& dyeSrc);
    void queueSplat(const Splat& s);
    // Forgets the splats queued for the next step (a frame that steps no time).
    void dropSplats() { pending_.clear(); }
    // The fields applyField writes.
    enum class Field { Velocity, Dye };
    // Runs `program` (built on fluid_base_vert.glsl) once over one field, outside step(): the field's state is its
    // uTarget (unit 0), `uniforms` sets the rest (units 1 and up), and what it writes is the field's next state,
    // advected and projected by the next step like a splat. The physics layers seed a fluid from a style's picture
    // this way (viz/physics). A no-op without the field (a velocity-only sim has no dye) or the program.
    void applyField(Field field, UniformCache& program, const std::function<void(UniformCache&)>& uniforms);
    void step(float dtRaw);
    void drawDisplay();
    // Frees the fields and keeps the programs: the next resize() starts the fluid again without a build.
    void releaseGrids();
    // Frees what the next step writes whole before it reads it (the fields' write sides, MacCormack's scratch), for
    // a fluid that is not drawn for a while. The fluid itself stays as it is; that step makes them again.
    void shedScratch();
    void release();

private:
    // One solver step of at most math::kMaxSimStep; step() runs as many as the frame needs.
    void stepOnce(float dtStep);

    enum Prog {
        kSplat,
        kSplatBatch,
        kAdvect,
        kMacCormack,
        kCurl,
        kVorticity,
        kDivergence,
        kMgSmooth,
        kMgRestrict,
        kMgProlong,
        kGradient,
        kClear,
        kCopy,
        kDisplay,
        kProgCount
    };
    static const char* progAsset(int prog);

    void allocGrids(bool preserve);
    void copyInto(const Fbo& src, const Fbo& dst);
    // Once per frame: moves the user's injection shaders on, and takes both once they are whole.
    void compileInjectionIfNeeded();
    // 0 for no source, or with the reason in `firstError` (the first one is kept) when it did not build.
    GLuint compileCustom(const std::string& src, std::string* firstError) const;
    // `program` was built from `src`: 0 keeps the program there is, unless there is no source any more.
    static void takeCustom(std::optional<UniformCache>& custom, const std::string& src, GLuint program);
    void runInjection(DoubleFbo& target, int mode, std::optional<UniformCache>& custom, float dt);
    void runBatchedSplats(DoubleFbo& target, int mode);
    // `scratch` null is first-order; else the field's MacCormack scratch, made on first use.
    void advect(DoubleFbo& field, std::optional<Fbo>* scratch, bool linearVelocity, float dt, float d0, float d1, float d2);
    // Both sides of every field the next step writes, again after shedScratch(); false when one is refused.
    bool ensureWriteSides();
    bool ensureScratch(std::optional<Fbo>& scratch, const DoubleFbo& like, TexFormat fmt, bool linear);
    void solvePressure();
    void vCycle(int level, const math::SolvePlan& plan);
    void smoothPass(int level);
    DoubleFbo& levelP(int level) { return level == 0 ? *pressure_ : mgP_[static_cast<size_t>(level - 1)]; }
    GLuint levelRhs(int level) const { return level == 0 ? divergence_->tex() : mgRhs_[static_cast<size_t>(level - 1)].tex(); }
    float levelH2(int level) const;
    static void clearTarget(const Fbo& target);
    void useProgram(int prog, int gridW, int gridH);
    void blitDiscarding(const Fbo& target);
    void blit(const Fbo& target);
    GLint loc(int prog, Uniform name) { return programs_[static_cast<size_t>(prog)].loc(name); }
    void bindTex(Uniform name, GLuint tex, int unit, int prog);
    void set1f(int prog, Uniform name, float v) { glUniform1f(loc(prog, name), v); }
    void set2f(int prog, Uniform name, float a, float b) { glUniform2f(loc(prog, name), a, b); }
    void set3f(int prog, Uniform name, float a, float b, float c) { glUniform3f(loc(prog, name), a, b, c); }
    static void deleteCustom(std::optional<UniformCache>& custom);

    const ProgramLoader& loader_;
    bool velocityOnly_;
    int width_ = 1;
    int height_ = 1;
    float aspect_ = 1.0f;
    float cellSize_ = 2.0f / 128.0f;
    float rdx_ = 128.0f / 2.0f;
    float halfRdx_ = 0.5f * 128.0f / 2.0f;
    Formats formats_;
    std::optional<DoubleFbo> velocity_;
    std::optional<DoubleFbo> dye_;
    std::optional<DoubleFbo> pressure_;
    std::optional<Fbo> divergence_;
    std::optional<Fbo> curl_;
    std::optional<DoubleFbo> temperature_;
    std::optional<Fbo> velocityScratch_;
    std::optional<Fbo> dyeScratch_;
    // Multigrid levels 1..n-1 (level 0 is pressure_ / divergence_): a correction and a right-hand side each.
    std::vector<DoubleFbo> mgP_;
    std::vector<Fbo> mgRhs_;
    bool temperatureOn_ = false;
    FullscreenTriangle quad_;
    GLuint linearSampler_ = 0;
    std::string baseVertSrc_;
    std::array<UniformCache, kProgCount> programs_;
    // The sampler units bindTex has set on each program since it was built: a uniform keeps its value until the
    // program is linked again, so each is set once rather than every pass. A program reads at most three.
    struct SamplerUnit {
        GLint loc = -1;
        int unit = -1;
    };
    static constexpr size_t kTrackedSamplers = 4;
    std::array<std::array<SamplerUnit, kTrackedSamplers>, kProgCount> samplerUnits_{};
    std::vector<Splat> pending_;
    std::optional<UniformCache> customForce_;
    std::optional<UniformCache> customDye_;
    std::mutex injectionLock_;
    std::string pendingForceSrc_;
    std::string pendingDyeSrc_;
    bool injectionDirty_ = false;
    // GL thread: the sources taken from the two above and not built yet. Live, injectionBuild_ compiles them while
    // the programs in customForce_ and customDye_ keep injecting.
    struct Injection {
        std::string force;
        std::string dye;
    };
    std::optional<Injection> injectionEdit_;
    LiveBuild injectionBuild_{loader_.cache};
    bool available_ = false;
};

}  // namespace geode::viz::fluid
