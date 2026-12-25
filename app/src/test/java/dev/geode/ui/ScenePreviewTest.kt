package dev.geode.ui

import dev.geode.data.Preset
import dev.geode.model.SceneParams
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Leaving the Styles grid over a preview (opening Presets, say) must keep the tapped style. It used to
 * revert, so the next change landed on the old or default style.
 */
class ScenePreviewTest {
    private val looks = TestLooks()
    private val visual get() = looks.visual

    @Test
    fun leavingKeepsAPreviewTheUserMayUse() {
        visual.selectScene("silk_web")
        visual.previewScene("silk_bloom")
        assertEquals("silk_web", visual.chosenSceneId)
        visual.leavePreview { true }
        assertEquals("silk_bloom", visual.chosenSceneId)
        looks.restart()
        assertEquals("silk_bloom", looks.shown.sceneId)
    }

    @Test
    fun leavingDropsALockedPreviewAndTheChosenLookIsAsItWas() {
        visual.applyPreset(Preset("Look", "silk_web", 0.5f, 0.1f, SceneParams.DEFAULT.with("speed", 2f)))
        val chosen = looks.shown
        visual.previewScene("arbor_grove")
        assertEquals("arbor_grove", looks.shown.sceneId)
        visual.leavePreview { it != "arbor_grove" }
        assertEquals(chosen, looks.shown)
    }

    @Test
    fun previewingTheChosenStyleAgainShowsTheChosenLook() {
        visual.applyPreset(Preset("Look", "silk_web", 0.5f, 0.1f, SceneParams.DEFAULT.with("speed", 2f)))
        val chosen = looks.shown
        visual.previewScene("julia")
        visual.previewScene("silk_web")
        assertEquals(chosen, looks.shown)
    }

    @Test
    fun aPreviewIsNotSavedAsTheChoice() {
        visual.selectScene("silk_web")
        visual.previewScene("julia")
        looks.restart()
        assertEquals("silk_web", looks.shown.sceneId)
    }
}
