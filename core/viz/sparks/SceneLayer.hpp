#pragma once

namespace geode::viz {

// Something drawn into a style's own scene, whatever kind of style it is: SparkLayer. Between its shapes, for a style that
// hands over how far away they are (gl_FragDepth, lib_depth.glsl), over its picture for any other. Scene knows no more of it
// than this. GL thread.
class SceneLayer {
public:
    SceneLayer() = default;
    virtual ~SceneLayer() = default;
    SceneLayer(const SceneLayer&) = delete;
    SceneLayer& operator=(const SceneLayer&) = delete;

    virtual void init() = 0;
    // Builds its programs, so the first frame does not.
    virtual void prepare() = 0;
    // One frame of dt seconds; `clock` is how far the scene's own time moves in it, 0 while it stands still.
    virtual void update(float dt, float clock) = 0;
    // Just before the style draws into the scene's target (SceneTarget). False: nothing to draw, skip end().
    virtual bool begin() = 0;
    // Right after it.
    virtual void end() = 0;
    // The scene comes up in place of another picture: what was in the air belonged to one that is gone.
    virtual void clear() = 0;
    // Not drawn for a while (Scene::shedScratch): gives its targets back and starts afresh when it is.
    virtual void shed() = 0;
    virtual void release() = 0;
};

}  // namespace geode::viz
