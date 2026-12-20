#pragma once
#include <GLES3/gl3.h>

#include <string>

#include "viz/passes/EndlessZoom.hpp"
#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/StagedPrograms.hpp"
#include "viz/glsl/ShaderSource.hpp"

namespace geode::viz {

// Endless zoom's stage (EndlessZoom.hpp has the law and the reasons): one fullscreen pass over the
// finished picture of any style, between the scene target (or the feedback pass) and the composite,
// which reads its texture in the picture's place. It keeps nothing from frame to frame.
class DivePass {
public:
    DivePass() = default;
    ~DivePass() { release(); }
    DivePass(const DivePass&) = delete;
    DivePass& operator=(const DivePass&) = delete;

    // Asks for the program: it arrives on a later frame (at once in an export), and until then run() draws nothing.
    bool create(const ShaderSource& assets, StagedPrograms& programs, const std::string& vert, std::string* error);
    void release();
    // The context is gone: drops the program and target without a GL call.
    void forget();
    void releaseTarget() { target_.release(); }
    // Draws `sceneTex` (srcWidth x srcHeight) nested at `phase` into a width x height target; `mix` 0..1
    // fades the dive in over the plain picture. Returns the texture to show, 0 when it cannot draw.
    GLuint run(GLuint sceneTex, int srcWidth, int srcHeight, int width, int height, float phase, float mix,
               const endless::tunnel::Look& look, GLuint quadVao);

private:
    OwnedProgram uniforms_;  // the program and its locations
    Framebuffer target_{"dive"};
};

}  // namespace geode::viz
