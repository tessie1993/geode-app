#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <string>

#include "viz/gl/Framebuffer.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/StagedPrograms.hpp"
#include "viz/glsl/ShaderSource.hpp"

namespace geode::viz {

// Glow's picture: the frame's bright parts, blurred, which composite_frag.glsl adds over every style (uBloomTex).
// A quarter-size bright pass, then the dual filter down three levels and back up (bloom_*_frag.glsl), so the whole
// blur shades about a tenth of the frame's pixels. It keeps nothing from frame to frame.
class BloomPass {
public:
    static constexpr int kLevels = 4;

    struct Frame {
        GLuint texA = 0;
        GLuint texB = 0;
        GLuint texL = 0;
        float progress = 1.0f;  // texA's share against texB
        float layerMix = 0.0f;  // texL's share, 0 with no layer
        int width = 1;          // the scene textures' size
        int height = 1;
    };

    BloomPass() = default;
    ~BloomPass() { release(); }
    BloomPass(const BloomPass&) = delete;
    BloomPass& operator=(const BloomPass&) = delete;

    // Asks for the programs: they arrive on a later frame (at once in an export), and until then run() draws nothing.
    bool create(const ShaderSource& assets, StagedPrograms& programs, const std::string& vert, std::string* error);
    void release();
    // The context is gone: drops the programs and targets without a GL call.
    void forget();
    void releaseTargets();
    // Frees the targets once no frame has asked for Glow for `seconds`.
    void releaseIdle(float wallDt, float seconds);
    // The blurred bright parts, in the scene textures' uv; 0 when it cannot draw.
    GLuint run(const Frame& frame, GLuint quadVao);

private:
    OwnedProgram prefilter_;
    OwnedProgram down_;
    OwnedProgram up_;
    std::array<Framebuffer, kLevels> levels_{Framebuffer{"glow0"}, Framebuffer{"glow1"}, Framebuffer{"glow2"},
                                             Framebuffer{"glow3"}};
    float idle_ = 0.0f;
};

}  // namespace geode::viz
