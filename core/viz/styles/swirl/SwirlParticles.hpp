#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <cstdint>
#include <memory>
#include <string>

#include "viz/gl/FluidBuffers.hpp"
#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/burst/SurfaceParticles.hpp"
#include "viz/styles/swirl/SwirlSetup.hpp"

namespace geode::viz::swirl {

// What the sound says now: the style's properties, by name (SwirlProperties.hpp).
struct Heard {
    float emit = 0.0f;   // the gate: 0 bears nothing, 1 all it can
    int seed = 0;        // which burst this is
    float flow = 1.0f;   // the scale of the swirl
};

// Pieces born on a ball where its skin is dense, thrown off along its normals, then taken along by a swirl round a slowly
// changing ball, and drawn as small solid boxes. The GPU does all of it: state in a pair of float textures, the
// swirl on a coarse grid laid out in one picture (GLES 3.0, no compute).
//
//   the gate, the seed ─► births ─► state ◄─ the swirl's grid ◄─ the changing ball
//                                     └─► boxes, three faces each
class SwirlParticles {
public:
    explicit SwirlParticles(const ProgramLoader& loader) : loader_(loader) {}

    bool create(std::string* error);
    // side x side pieces, all unborn; the same side again keeps them. False when the driver refuses: then those there
    // were stay.
    bool setSide(int side, const fluid::Formats& formats);
    bool available() const { return state_ != nullptr && draw_.program() != 0; }
    int side() const { return side_; }

    void step(float dt, const Heard& heard, const SwirlSetup& setup);
    // Into the framebuffer and viewport bound, with its depth test on.
    void draw(const burst::View& view, const burst::PaletteTerms& palette, const SwirlSetup& setup, float size, const burst::Vec3& key);
    // setup.show's step, there too.
    void show(const burst::View& view, const SwirlSetup& setup);

    void shedScratch() {
        if (state_) state_->shedWrite();
    }
    void release();

private:
    // Every step is one tick, so a piece goes the same way at any frame rate, and a half-float state adds it exactly; the
    // draw carries the pieces over the time still owed.
    static constexpr double kTick = 1.0 / 64.0;
    static constexpr int kMostTicks = 6;

    static float gridHalf(const SwirlSetup& setup);
    void ballsInto(UniformCache& to, const SwirlSetup& setup) const;
    void gridInto(UniformCache& to, const SwirlSetup& setup, int unit) const;
    bool drawField(const SwirlSetup& setup);

    const ProgramLoader& loader_;
    OwnedProgram field_;
    OwnedProgram update_;
    OwnedProgram draw_;
    OwnedProgram show_;
    GlVertexArray vao_;
    std::unique_ptr<fluid::DoubleMrt> state_;
    fluid::Fbo grid_;
    fluid::Formats formats_{};
    int side_ = 0;
    int cells_ = 0;
    int tiles_ = 1;
    double owed_ = 0.0;
    double changed_ = 0.0;       // how far the changing ball has come, bumps
    double birthsOwed_ = 0.0;
    int hand_ = 0;               // the next piece to be born
    uint32_t stepIndex_ = 0;
    Heard heard_;
};

}  // namespace geode::viz::swirl
