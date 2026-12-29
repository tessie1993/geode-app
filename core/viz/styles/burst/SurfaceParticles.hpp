#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <cstdint>
#include <memory>
#include <string>

#include "viz/CameraRig.hpp"
#include "viz/colour/Colour.hpp"
#include "viz/gl/FluidBuffers.hpp"
#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/params/Params.hpp"
#include "viz/styles/burst/SurfaceMesh.hpp"

namespace geode::viz::burst {

// The eye, resolved once a frame on the CPU: view space is x right, y up, z forward (the camera rig's own).
struct View {
    static constexpr float kNear = 0.08f;
    static constexpr float kFar = 16.0f;
    Vec3 eye{};
    std::array<float, 9> basis{};   // columns right, up, forward
    std::array<float, 16> clip{};   // view space to clip space
    float focal = 1.6f;
    float aspect = 1.0f;

    // lib_camera's camAround() on the CPU: the rig's pose turned by `yaw` round the upright axis, then tipped down by
    // `pitch`, `radius` away from `at` and looking at it.
    static View around(const CameraPose& pose, float yaw, float pitch, float radius, const Vec3& at, float aspect);
    void upload(UniformCache& to) const;
};

// The colours the look draws with, as lib_palette takes them.
struct PaletteTerms {
    float base = 0.0f;
    float range = 1.0f;
    float hueRange = 1.0f;
    float shift = 0.0f;
    int stopCount = 0;
    std::array<float, 3 * colour::kMaxStops> stops{};
    std::array<int, colour::kMaxStops> packed{};

    static PaletteTerms of(const SceneParams& p);
    void upload(UniformCache& to) const;
    // The colour at `t`, as lib_palette's pal() reads it.
    colour::Rgb at(float t) const;
};

// Dots born on a surface where its regions sound, flying off along its normals, slowed by the air, stirred by curl
// noise and turned back by the body: a GPU particle engine for any SurfaceMesh. State lives in a square pair of
// float textures (GLES 3.0, no compute); a dead dot costs its state's texel and one vertex, nothing else.
class SurfaceParticles {
public:
    // How the dots leave and move; world units and seconds.
    struct Motion {
        float reach = 0.3f;       // how far push 1 stands out at level 1 (the mesh's own)
        float rate = 3.5f;        // births a second a dead dot has at a fully awake point
        float threshold = 0.05f;  // level x push below this bears nothing
        float speed = 1.05f;
        float life = 6.0f;
        float drag = 2.5f;        // a second
        float stir = 0.2f;
        float stirFrequency = 2.4f;
        float rise = 0.03f;
    };
    struct Look {
        float size = 0.006f;      // a dot's radius, world units
        float maxRadiusPx = 24.0f;
        float shape = 0.0f;
        float glow = 1.0f;
        float brightness = 1.0f;
    };
    // The body's depth picture, for hiding what is behind it; texture 0 hides nothing.
    struct Body {
        GLuint depth = 0;
    };

    explicit SurfaceParticles(const ProgramLoader& loader) : loader_(loader) {}
    ~SurfaceParticles() = default;
    SurfaceParticles(const SurfaceParticles&) = delete;
    SurfaceParticles& operator=(const SurfaceParticles&) = delete;

    // The programs and the names; false with the reason in `error`. Nothing is born before setSurface().
    bool create(std::string* error);
    // Uploads the birth points and the body the dots bounce off, once after create().
    void setSurface(const DotSurface& surface);
    // side x side dots, all unborn; the same side again keeps them. False when the driver refuses the state, and then
    // the dots there were stay.
    bool setSide(int side, const fluid::Formats& formats);
    bool available() const { return update_.program() != 0 && draw_.program() != 0 && state_ != nullptr; }
    int side() const { return side_; }

    // One step: up to kLongestStep each, longer times in several, whole ticks alone on a half-float state. Leaves its
    // own framebuffer bound.
    void step(float dt, const Levels& levels, const Motion& motion);
    // Into the framebuffer and viewport bound. Leaves blending off.
    void draw(const View& view, const PaletteTerms& palette, const Look& look, const Body& body, int width, int height);

    void shedScratch() {
        if (state_) state_->shedWrite();
    }
    void release();

private:
    static constexpr float kLongestStep = 1.0f / 24.0f;
    // A half float past 4 s moves by 1/256 s, so a short step rounds away and a dot would never age, nor a slow one
    // move. Such a state steps in whole ticks, which it adds exactly up to 32 s; the draw carries the dots over the
    // time still owed, so they glide at any frame rate.
    static constexpr double kTick = 1.0 / 64.0;

    const ProgramLoader& loader_;
    OwnedProgram update_;
    OwnedProgram draw_;
    GlVertexArray vao_;
    GlTexture births_;
    GlTexture body_;
    bool surfaced_ = false;   // setSurface() came
    std::unique_ptr<fluid::DoubleMrt> state_;
    int side_ = 0;
    bool fine_ = false;       // 32-bit state
    double owed_ = 0.0;       // seconds not stepped yet, under a tick; a 32-bit state owes none
    uint32_t stepIndex_ = 0;
    double stirPhase_ = 0.0;
};

}  // namespace geode::viz::burst
