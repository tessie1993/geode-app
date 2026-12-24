#pragma once
#include <GLES3/gl3.h>

#include <functional>
#include <string>

#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/styles/shared/FluidParticles.hpp"
#include "viz/styles/fluid/FluidSim.hpp"
#include "viz/physics/PhysicsPlan.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/gl/StagedPrograms.hpp"

namespace geode::viz::physics {

// The physics layers' GL side (PhysicsPlan.hpp has the why and the maths). One per renderer, so live and
// an export both draw them the same way, after Trails, Liquid and the dive and before the
// composite. Each frame, with a plan that asks for anything:
//
//   1. the fluid (a fluid::FluidSim at the plan's low-res grids, the solver every fluid style runs) takes its
//      ink and its stir from the finished picture (physics_seed_frag, FluidSim::applyField), then steps;
//   2. the particles (fluid::Particles) ride its velocity, or a zero field and their own curl drift with the fluid
//      off, then step;
//   3. physics_layer_frag lays the fluid behind or over the picture into this pass's own target, and the
//      particles are drawn over that with a screen blend (physics_particle_vert/frag), each coloured from the
//      picture under it.
//
// The composite then shows that target in place of the picture. A plan that asks for nothing (both mixes 0, every
// look's default) draws nothing and returns the picture itself, so the frame is the one it was; the grids,
// particles and target are made only once a layer is on and freed kIdleSeconds after both are off, the programs kept
// for the next time. Live, the programs (21 of them) are only asked for (StagedPrograms) and the picture shows without
// the layer until they are there, then its grids and its particles are made one per frame: turning a layer on never
// holds a frame up. An export builds them whole. Everything steps on the frame's music clock, so silence holds it.
class PhysicsLayers {
public:
    struct Frame {
        GLuint styleTex = 0;  // the finished picture the layers lay over
        int width = 1;        // the scene target's size, which this pass's own target matches
        int height = 1;
        float dt = 0.0f;      // the frame's step on the music clock: 0 holds every layer
        float wallDt = 0.0f;  // the frame's wall step: the idle window's clock
        bool live = false;    // a live surface: its simulated time per frame is capped (fluid::math::liveFrameSimDt)
        float time = 0.0f;    // the picture's clock (the particles' respawn hash)
        GLuint zeroTex = 0;   // samples as zero: no velocity and no ink with the fluid off
        GLuint quadVao = 0;   // the renderer's attribute-less VAO for fade_vert.glsl
        bool blocking = false;  // an export: make every part on the first frame that asks
    };

    PhysicsLayers(const ProgramLoader& loader, StagedPrograms& programs) : loader_(loader), programs_(programs) {}
    ~PhysicsLayers() { release(); }
    PhysicsLayers(const PhysicsLayers&) = delete;
    PhysicsLayers& operator=(const PhysicsLayers&) = delete;

    // One frame: the texture the composite shows, `f.styleTex` itself when nothing is drawn.
    GLuint run(const Plan& plan, const Frame& f);
    // This frame's layers over another picture (a transition's outgoing style), without stepping anything, into a
    // second target made for the transition: the fluid and the particles hold still across the crossfade instead
    // of fading out with the old style. `pictureTex` itself when run() drew nothing this frame.
    GLuint over(GLuint pictureTex);
    // A part's memory was made this frame (live only): the frame's time says nothing about the phone (the renderer's settling hold).
    bool building() const { return building_; }
    // Frees the grids, the particles and the targets and keeps the programs (a memory trim, a hidden surface).
    void releaseTargets();
    // Every GL name: a new context, or the renderer going away.
    void release();

private:
    // What one of the three parts' programs are: asked for once, then there or refused until a new context or a release().
    struct Built {
        StagedPrograms::Ticket ticket = 0;
        bool asked = false;
        bool ready = false;
    };
    // True once `part`'s programs are there; asks for them the first time.
    bool ask(Built& part, const char* what, std::function<void()> make, std::function<void()> drop, std::function<bool()> whole);
    bool askLayer();
    bool askFluid();
    bool askParticles();
    void makeLayerPrograms();
    void dropLayerPrograms();
    bool ensureFluid(const Plan& plan, int width, int height, bool blocking);
    bool ensureParticles(const Plan& plan, float aspect, bool blocking);
    // Live, one part's memory a frame; an export makes every part's at once.
    bool mayBuild(bool blocking) const { return blocking || !building_; }
    void stepFluid(const Plan& plan, const Frame& f);
    void stepParticles(const Plan& plan, const Frame& f, float aspect, bool withFluid);
    // The fluid under or over `pictureTex`, then the particles, into `target`.
    void draw(GLuint pictureTex, Framebuffer& target);

    const ProgramLoader& loader_;
    StagedPrograms& programs_;
    fluid::FluidSim fluid_{loader_};
    fluid::Particles particles_{loader_};
    Built layerBuilt_;
    Built fluidBuilt_;
    Built particlesBuilt_;
    fluid::Formats formats_{};
    bool formatsProbed_ = false;
    // Memory this GPU refused a part is not asked for again until a new context or a release().
    bool fluidRefused_ = false;
    bool particlesRefused_ = false;
    UniformCache seed_{0};
    UniformCache layer_{0};
    UniformCache mote_{0};
    Framebuffer target_{"physics"};
    Framebuffer outgoing_{"physicsOut"};
    // Each part's idle window (PhysicsPlan Keep): the fluid and the particles go on and off on their own.
    Keep fluidKeep_;
    Keep particleKeep_;
    Clock clock_;
    int particleSide_ = 0;
    float spawnAspect_ = 0.0f;
    bool building_ = false;
    // over() was asked this frame; the second target is freed the frame after a transition ends.
    bool outgoingAsked_ = false;
    // What run() drew this frame, for over().
    bool drew_ = false;
    bool fluidShown_ = false;
    bool particlesShown_ = false;
    Plan drawn_;
    Frame frame_;
};

}  // namespace geode::viz::physics
