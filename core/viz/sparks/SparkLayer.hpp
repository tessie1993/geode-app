#pragma once
#include <EGL/egl.h>
#include <GLES3/gl3.h>

#include <array>
#include <memory>
#include <string>
#include <vector>

#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/sparks/SceneLayer.hpp"
#include "viz/sparks/SparkBursts.hpp"
#include "viz/sparks/SparkPlaces.hpp"
#include "viz/sparks/SparkStreams.hpp"
#include "viz/styles/shared/Scene.hpp"

namespace geode::viz {

// The particles of a style, drawn inside its own scene. Which there are, and what the music steers about them, stands in the
// style's links file (SparkStreams.hpp): how many come, where, how they set out, what carries them, when they end. This reads
// those jobs anew each frame, so a change in the sound changes the ones in the air too; no beat or note throws anything here.
//
// Where they come off is read back from the picture: a small copy of its colours and distances (spark_probe_frag.glsl) comes
// to the processor a frame or two later, so no style describes itself twice. A style that hands over how far away its surfaces
// are (gl_FragDepth, by lib_depth.glsl) has them fly behind its shapes too. Any other is taken as a relief whose bright parts
// stand out: they leave the edges of what is lit, and nothing hides them.
//
// Effekseer moves them (SparkBursts), trails, glow and the rest take them along. GL thread. A target the device refuses only
// means no sparks; the style draws as it always did.
class SparkLayer final : public SceneLayer {
public:
    // `effects` holds the bytes of each stream's file, `deep` is handsOverDepth() of the style's fragment source.
    SparkLayer(const ProgramLoader& loader, SceneHost host, std::vector<sparks::Stream> streams, const std::vector<std::string>& effects,
               std::shared_ptr<const nodes::StyleLinks> links, bool deep);
    ~SparkLayer() override { SparkLayer::release(); }

    static bool handsOverDepth(const std::string& fragmentSrc) { return fragmentSrc.find("gl_FragDepth =") != std::string::npos; }

    void init() override;
    void prepare() override;
    void update(float dt, float clock) override;
    bool begin() override;
    // The sparks, and now and then the small copy.
    void end() override;
    void shed() override;
    void release() override;

    int alive() const { return static_cast<int>(bursts_.corners().size() / 6); }

private:
    bool live() const { return !(host_.offscreen && host_.offscreen()); }
    bool ensureDepth(int width, int height);
    void restart();
    void drawSparks();
    void look();
    void probe();
    void collect();
    void dropFence();
    void throwPuffs(float clock);

    ProgramLoader loader_;
    SceneHost host_;
    std::shared_ptr<const nodes::StyleLinks> links_;
    bool deep_;
    sparks::SparkBursts bursts_;
    struct Source {
        sparks::JobReader jobs;
        sparks::Emitter emitter;
    };
    std::vector<Source> sources_;       // by stream, as airs_
    std::vector<sparks::Air> airs_;
    sparks::Places places_;

    OwnedProgram sparkProgram_;
    OwnedProgram probeProgram_;
    bool buildWanted_ = true;
    // Set by update(), taken by the first draw after it: a second picture of the same frame (Liquid mode's re-roll) is another
    // scene, with other surfaces, and has no sparks.
    bool due_ = false;
    double lastUpdate_ = 0.0;     // live, on the wall clock
    GlVertexArray vao_;
    GlVertexArray emptyVao_;
    GlBuffer corners_;
    bool cornersStale_ = true;
    GlTexture depth_;
    int width_ = 0;
    int height_ = 0;

    GlTexture small_;
    GlFramebuffer smallFbo_;
    GlBuffer pack_;
    GLsync fence_ = nullptr;
    EGLContext fenceContext_ = EGL_NO_CONTEXT;
    sparks::ProbeSize size_;
    sparks::ProbeSize askedSize_;
    sparks::Frame askedFrame_;
    float sinceProbe_ = 1.0f;     // seconds since the last copy was asked for
    float probeDt_ = 0.0f;        // and between that one and the one before
};

}  // namespace geode::viz
