#pragma once
#include <GLES3/gl3.h>

#include <array>
#include <cstdint>
#include <string>
#include <vector>

#include "viz/passes/Births.hpp"
#include "viz/passes/CompositeDescriptor.hpp"
#include "viz/params/Params.hpp"
#include "viz/passes/Transition.hpp"
#include "viz/passes/UnderlayLayer.hpp"

namespace geode::viz {

// The frame's one opaque fullscreen pass over composite_frag.glsl.
//
// W00: underlay texture pass. A full-frame RGBA8 layer latched from any thread (Renderer::
// setUnderlayRgba) and uploaded here on the GL thread, a slice at the start of each frame
// (Renderer::applyUnderlayUpload, UnderlayLayer), as the RGBA8 bytes Renderer::setUnderlayRgba converted Android's
// ARGB ints to once, when the image was set (#999). The underlay sits UNDER/INTO the scene: draw() blends it into
// the finished composite colour (screen/multiply/add, by uUnderlayAmount) inside
// composite_frag.glsl, right before the dither - so it reads identically on the live view and the
// frame-exact offscreen export, all of which share this same pass. It is read
// every frame via underlayTexOrZero()/underlayBlendMode()/underlayAmount() into
// CompositePass::Inputs, mirroring how Renderer::composite() already wires uFlow.
// It costs nothing beyond the always-valid zeroTex_ until something is actually uploaded; nothing
// clears itself on its own after that - null clears it explicitly, matching every other Renderer
// setter.
class CompositePass {
public:
    static constexpr float kDitherAmount = 1.0f / 255.0f;
    // composite_frag.glsl blends the underlay above this amount only.
    static constexpr float kUnderlayOff = 0.0001f;

    struct Inputs {
        GLuint texA = 0;
        GLuint texB = 0;
        // Customize › Layers: the layer's own target, blended over the transition's result (zeroTex when none).
        GLuint texL = 0;
        GLuint flowTex = 0;
        // Glow's blurred bright parts (viz/passes/BloomPass), zeroTex when none.
        GLuint bloomTex = 0;
        float progress = 1.0f;
        float layerMix = 0.5f;
        int blendOrdinal = 0;
        bool hasLayer = false;
        bool hasOutgoing = false;
        TransitionStyle transitionStyle = TransitionStyle::Fade;
        std::string transitionId = "fade";
        float ratio = 1.0f;
        float timeSeconds = 0.0f;
        // Life's births (viz/passes/Births) for a scene that has no shader to draw them (gate x): all 0 at Life 0.
        std::array<float, births::kFloats> postBirths{};
        GLuint quadVao = 0;
        composite::Descriptor terms;
        // W00: underlay, read each frame from CompositePass's own latched texture (see the class
        // comment above) via underlayTexOrZero()/underlayBlendMode()/underlayAmount().
        GLuint underlayTex = 0;
        int underlayBlend = 0;
        float underlayAmount = 0.0f;
    };

    CompositePass(const ShaderSource& assets, ProgramBinaryCache* cache) : transitions_(assets, cache), assets_(assets) {}
    ~CompositePass() { release(); }

    bool create(const std::string& fadeVert, std::string* error);
    void release();
    // The context is gone: drops every program and texture without a GL call.
    void forget();
    void releaseStaleTextures();
    GLuint zeroTex() const { return zeroTex_.get(); }
    void warmTransition(const std::string& id) { transitions_.warm(id); }
    bool transitionReady(const std::string& id) { return transitions_.ready(id); }
    void setStagedTransitions(bool staged) { transitions_.setStaged(staged); }
    void onContext(bool parallelCompile) { transitions_.onContext(parallelCompile); }
    void stepTransitions(double nowS, double sliceS) { transitions_.step(nowS, sliceS); }
    bool stagingTransitions() const { return transitions_.staging(); }
    TransitionCatalog& catalog() { return transitions_.catalog(); }
    void draw(const Inputs& inputs);

    // W00: the underlay, on the GL thread only (Renderer::applyUnderlayUpload). `rgba` is width * height RGBA8 pixels,
    // the renderer's retained buffer, shared and uploaded with no copy. A size that is not positive or a short buffer
    // clears. stepUnderlay() uploads it, a slice a frame (UnderlayLayer), and says when it came up.
    void setUnderlay(UnderlayLayer::Pixels rgba, int width, int height);
    bool stepUnderlay(bool whole) { return underlay_.step(whole); }
    bool underlayLoading() const { return underlay_.loading(); }
    // GL thread only: how the uploaded underlay blends, the texture left as it is; nothing without one.
    void setUnderlayMix(int blend, float amount);
    void clearUnderlay();
    GLuint underlayTexOrZero() const { return underlay_.ok() ? underlay_.texture() : zeroTex_.get(); }
    int underlayBlendMode() const { return underlayBlendMode_; }
    float underlayAmount() const { return underlayAmount_; }

private:
    GLuint createZeroTexture();
    GLuint createNoiseTexture();
    void bindTextures(UniformCache& p, const Inputs& inputs);
    void uploadFrameUniforms(UniformCache& p, const Inputs& inputs, const TransitionCatalog::Def* definition);
    void uploadGradeUniforms(UniformCache& p, const Inputs& inputs);

    TransitionPrograms transitions_;
    const ShaderSource& assets_;
    GlTexture noiseTex_;
    GlTexture zeroTex_;
    // W00 state, see the class comment above.
    UnderlayLayer underlay_;
    int underlayBlendMode_ = 0;
    float underlayAmount_ = 0.0f;
};

}  // namespace geode::viz
