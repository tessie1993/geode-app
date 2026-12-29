#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <optional>

#include "viz/gl/Program.hpp"
#include "viz/gl/Quad.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/styles/fluid/FluidChoreography.hpp"
#include "viz/gl/ProgramLoader.hpp"

namespace geode::viz::fluid {

// A square state texture of particles advected by a velocity field
// (midpoint rule, plus a curl-noise stir where the field is calm), drawn as point sprites or, when
// a tier can afford the fill, as instanced motion-blurred streaks.
class Particles {
public:
    explicit Particles(const ProgramLoader& loader) : loader_(loader) {
        spawnData_[2] = 1.0f;
        spawnData_[3] = 0.35f;
    }
    ~Particles() { release(); }
    Particles(const Particles&) = delete;
    Particles& operator=(const Particles&) = delete;

    float drag = 0.5f;
    float life = 6.0f;
    // Streak ceiling (length / width); 0 draws GL_POINTS. Set from the quality tier.
    float maxStretch = 0.0f;
    // Seconds of travel folded into a streak: one frame at 60 Hz reads as a shutter left open.
    float stretchSeconds = 1.0f / 60.0f;
    // The calm-water stir (sim units / s), its frequency and phase; 0 strength is off.
    float stir = 0.0f;
    float stirFreq = 1.6f;
    float stirTime = 0.0f;

    bool available() const { return available_; }
    // createPrograms() has them, whether or not there is a state to draw.
    bool hasPrograms() const { return render_.program() != 0; }

    // The programs, once for the life of this object, then the state (setCount).
    void create(int particleCount, const Formats& formats);
    // The four programs alone; true when the particles can draw. Again after them: nothing.
    bool createPrograms();
    // The state for this many particles, unseeded, over the programs createPrograms() made: a new count links nothing.
    void setCount(int particleCount, const Formats& formats);
    // Frees the state and its vertices and keeps the programs, for the next setCount().
    void releaseState();
    // Frees the state's write side, which the next step() makes again, for particles not drawn for a while.
    void shedScratch() {
        if (state_) state_->shedWrite();
    }
    void setChoreography(const float* spawns, int spawnPoints, const float* catches, int catchPoints);
    void step(float dt, GLuint velocityTex, float aspect, float flowScale, float timeSeconds = 0.0f);
    void draw(float aspect, int viewportWidth, int viewportHeight, float pointScale, float hueBase, float hueSpan, float brightness, float shape = 0.0f, float glow = 0.85f,
              float timeSeconds = 0.0f);
    void invalidateSeed() { seeded_ = false; }
    void release();
    // The state a caller's own render program reads (the physics layers colour each particle from the picture
    // under it, viz/physics): positions and velocities, life and seed, the point VAO and the count.
    GLuint stateTex() { return state_ ? state_->read().texA() : 0; }
    GLuint metaTex() { return state_ ? state_->read().texB() : 0; }
    GLuint pointsVao() const { return pointsVao_; }
    int count() const { return count_; }

private:
    void blitDiscarding(DoubleMrt::Side& target);

    const ProgramLoader& loader_;
    int side_ = 0;
    int count_ = 0;
    std::optional<DoubleMrt> state_;
    UniformCache update_{0};
    UniformCache seed_{0};
    UniformCache render_{0};
    UniformCache streak_{0};
    FullscreenTriangle quad_;
    GLuint pointsVao_ = 0;
    GLuint pointsVbo_ = 0;
    GLuint streakVao_ = 0;
    GLuint cornerVbo_ = 0;
    bool seeded_ = false;
    std::array<float, Choreography::kMaxSpawn * 4> spawnData_{};
    std::array<float, Choreography::kMaxCatch * 4> catchData_{};
    int spawnCount_ = 1;
    int catchCount_ = 0;
    bool available_ = false;
};

}  // namespace geode::viz::fluid
