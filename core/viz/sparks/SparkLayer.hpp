#pragma once
#include <EGL/egl.h>
#include <GLES3/gl3.h>

#include <array>
#include <memory>
#include <string>

#include "sound/SoundFrame.h"
#include "viz/gl/GlHandle.hpp"
#include "viz/gl/Program.hpp"
#include "viz/gl/ProgramLoader.hpp"
#include "viz/sparks/SceneLayer.hpp"
#include "viz/sparks/SparkBursts.hpp"
#include "viz/sparks/SparkCues.hpp"
#include "viz/sparks/SparkPlaces.hpp"
#include "viz/styles/burst/BandLevels.hpp"
#include "viz/styles/shared/Scene.hpp"

namespace geode::viz {

// Sparks inside a fragment style's own scene. The style hands over how far away its surfaces are (gl_FragDepth, by
// lib_depth.glsl); the sparks are drawn into the same picture against it, so the style's shapes hide them, and trails, glow and
// the rest take them along. Where they come off is read back from the picture: a small copy of its colours and
// distances (spark_probe_frag.glsl) comes to the processor a frame or two later, so no style describes itself twice.
//
// Each third of the spectrum lets a few bursts go when it rises (SparkCues), Effekseer moves them (SparkBursts).
// GL thread. A target the device refuses only means no sparks; the style draws as it always did.
class SparkLayer final : public SceneLayer {
public:
    SparkLayer(const ProgramLoader& loader, SceneHost host, const std::string& effect);
    ~SparkLayer() override { SparkLayer::release(); }

    // Whether a fragment source hands its distances over.
    static bool wantedBy(const std::string& fragmentSrc) { return fragmentSrc.find("gl_FragDepth =") != std::string::npos; }

    void init() override;
    void prepare() override;
    void update(const GeodeSoundFrame& sound, float drive, float dt, float clock) override;
    bool begin(int width, int height) override;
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
    void playCue(const sparks::Cue& cue);

    ProgramLoader loader_;
    SceneHost host_;
    sparks::SparkBursts bursts_;
    sparks::SparkCues cues_;
    sparks::Places places_;
    burst::BandLevels levels_;
    // The first place of each lane's present opening; the rest of its bursts keep near it.
    std::array<sparks::Place, sparks::kLanes> openedAt_{};
    float loud_ = 0.0f;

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
