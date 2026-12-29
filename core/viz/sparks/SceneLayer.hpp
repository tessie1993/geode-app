#pragma once
#include "sound/SoundFrame.h"

namespace geode::viz {

// Something drawn into a fragment style's own scene, between its shapes, against the distances the style hands over
// (gl_FragDepth, lib_depth.glsl): SparkLayer. ShaderScene knows no more of it than this. GL thread.
class SceneLayer {
public:
    SceneLayer() = default;
    virtual ~SceneLayer() = default;
    SceneLayer(const SceneLayer&) = delete;
    SceneLayer& operator=(const SceneLayer&) = delete;

    virtual void init() = 0;
    // Builds its programs, so the first frame does not.
    virtual void prepare() = 0;
    // The sound over dt seconds; `clock` is how far the scene's own time moves, 0 while it stands still.
    virtual void update(const GeodeSoundFrame& sound, float drive, float dt, float clock) = 0;
    // Just before the style's triangle: gives the bound target a depth picture. False: nothing to draw, skip end().
    virtual bool begin(int width, int height) = 0;
    // Right after it.
    virtual void end() = 0;
    // Not drawn for a while (Scene::shedScratch): gives its targets back and starts afresh when it is.
    virtual void shed() = 0;
    virtual void release() = 0;
};

}  // namespace geode::viz
