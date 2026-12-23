package dev.geode.export

import dev.geode.data.RenderPlay

/** What an offscreen render needs to know about the scene it draws (`Stage.exportSceneFactory`). */
interface SceneFactory {
    val sceneId: String
    val play: RenderPlay
}
