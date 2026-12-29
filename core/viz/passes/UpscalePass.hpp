#pragma once
#include <GLES3/gl3.h>

#include <string>

#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/StagedPrograms.hpp"
#include "viz/glsl/ShaderSource.hpp"

namespace geode::viz {

// Settings › Performance's Sharper upscaling: the finished picture, drawn at the render resolution into frame_, scaled
// to the window by Snapdragon GSR 1 (upscale_frag.glsl) in place of the display's own scaler. The live window only: an
// export has no window to fill, and a recording, the cast and a still take the picture before this pass.
//
// Costs nothing while the window is the picture's size (the setting off, or Native): no program is built, no target
// held. Otherwise one full-window draw, and a colour target of the picture's size.
class UpscalePass {
public:
    UpscalePass() = default;
    ~UpscalePass() { release(); }
    UpscalePass(const UpscalePass&) = delete;
    UpscalePass& operator=(const UpscalePass&) = delete;

    void release();
    void releaseTargets() { frame_.release(); }
    bool holdsTarget() const { return frame_.ok(); }
    // The framebuffer to draw the width x height picture into, or 0 when there is no memory for one. The first call
    // in a context asks for the program; it is compiled in the frames after (StagedPrograms), and until then, or if it
    // does not build, draw() scales with a plain linear copy.
    GLuint beginFrame(const ShaderSource& assets, StagedPrograms& programs, int width, int height);
    // The picture in beginFrame's framebuffer onto the whole windowWidth x windowHeight target.
    void draw(GLuint targetFbo, int windowWidth, int windowHeight, GLuint quadVao);
    bool sharp() const { return program_.program() != 0; }

private:
    void request(const ShaderSource& assets, StagedPrograms& programs);

    OwnedProgram program_;
    Framebuffer frame_{"upscaleFrame"};
    bool requested_ = false;
};

}  // namespace geode::viz
