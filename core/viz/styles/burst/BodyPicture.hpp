#pragma once
#include <GLES3/gl3.h>

#include <string>

#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/styles/burst/SurfaceParticles.hpp"

namespace geode::viz::burst {

// The solid part of a 3D scene, drawn into a colour and a depth picture of its own, then laid over a pool of the
// palette's light with its edges smoothed (burst_composite_frag.glsl). Marble Burst's bust; Crystal Tumble's pieces,
// which has a background of its own (lib_body_edge.glsl smooths the edges for both).
class BodyPicture {
public:
    explicit BodyPicture(const ProgramLoader& loader) : loader_(loader) {}

    // The program of composite(). A scene that lays the picture over something of its own needs neither.
    bool create(std::string* error);
    // The whole screen at most `shortSide` texels across its short side; the same size again keeps the pictures.
    // False when the driver refuses them.
    bool ensure(int screenWidth, int screenHeight, int shortSide);
    // Binds the pictures, cleared, with the depth test on.
    void begin() const;
    static void end();
    // Over its background, into the framebuffer and viewport bound.
    void composite(const PaletteTerms& palette, float aspect);

    bool ready() const { return static_cast<bool>(fbo_); }
    GLuint colour() const { return colour_.get(); }
    GLuint depth() const { return depth_.get(); }
    int width() const { return width_; }
    int height() const { return height_; }

    // The pictures alone: they are drawn whole every time.
    void shed();
    void release();

private:
    const ProgramLoader& loader_;
    OwnedProgram program_;
    GlVertexArray emptyVao_;
    GlFramebuffer fbo_;
    GlTexture colour_;
    GlTexture depth_;
    int width_ = 0;
    int height_ = 0;
};

}  // namespace geode::viz::burst
