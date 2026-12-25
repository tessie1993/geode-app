package dev.geode.ui

import dev.geode.data.LookStore
import dev.geode.data.NativeLookDefaults
import dev.geode.data.Preset
import dev.geode.data.VizUiState
import dev.geode.model.SceneParams
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/**
 * The look on screen: a style goes up as it is built, a preset goes up whole, and what is up is there again
 * after a restart.
 */
class LiveLookTest {
    private val looks = TestLooks()
    private val visual get() = looks.visual
    private val shown get() = looks.shown

    private val preset = Preset("Look", "julia", 0.5f, 0.1f, SceneParams.DEFAULT.with("speed", 2f).with("zoom", 1.5f))

    private fun assertAsBuilt(styleId: String) {
        assertEquals(styleId, shown.sceneId)
        assertEquals(SceneParams.DEFAULT, shown.params)
        assertEquals(NativeLookDefaults.attack, shown.attack, 0f)
        assertEquals(NativeLookDefaults.decay, shown.decay, 0f)
    }

    private fun assertShows(look: Preset) {
        assertEquals(look.sceneId, shown.sceneId)
        assertEquals(look.params, shown.params)
        assertEquals(look.attack to look.decay, shown.attack to shown.decay)
    }

    @Test
    fun `a change of style shows the style as it is built`() {
        visual.applyPreset(preset)
        visual.selectScene("plasma")
        assertAsBuilt("plasma")
        visual.selectScene("julia")
        assertAsBuilt("julia")
    }

    @Test
    fun `picking the style that is up keeps its look`() {
        visual.applyPreset(preset)
        visual.selectScene("julia")
        assertShows(preset)
    }

    @Test
    fun `a preset goes up whole and undo is handed the look before it`() {
        visual.selectScene("plasma")
        visual.applyPreset(preset)
        assertShows(preset)
        assertEquals(listOf("plasma"), looks.undoable)
        visual.applyPreset(preset)
        assertEquals("nothing changed, so there is nothing to undo", listOf("plasma"), looks.undoable)
    }

    @Test
    fun `putting a look back brings its style and all of its look`() {
        visual.applyPreset(preset)
        val before = shown
        visual.selectScene("plasma")
        visual.restoreLook(before)
        assertEquals(before, shown)
    }

    @Test
    fun `the look outlives a restart`() {
        visual.applyPreset(preset)
        looks.restart()
        assertShows(preset)
    }

    @Test
    fun `a look saved before the new key opens its style as it is built`() {
        val old = looks.texts.write(preset)
        looks.prefs.edit().putString(LookStore.KEY_LIVE_STATE, old).apply()
        looks.restart()
        assertAsBuilt("julia")
        assertEquals("the old key is left as it is", old, looks.prefs.getString(LookStore.KEY_LIVE_STATE, null))
    }

    @Test
    fun `the look saved under the new key wins over the old one`() {
        looks.prefs.edit().putString(LookStore.KEY_LIVE_STATE, looks.texts.write(preset.copy(sceneId = "plasma"))).apply()
        looks.prefs.edit().putString(LookStore.KEY_LOOK, looks.texts.write(preset)).apply()
        looks.restart()
        assertShows(preset)
    }

    @Test
    fun `a saved look that cannot be read opens the first style`() {
        looks.prefs.edit().putString(LookStore.KEY_LOOK, "{").apply()
        looks.restart()
        assertAsBuilt(VizUiState().sceneId)
    }

    @Test
    fun `nothing is saved until the changes pause`() {
        visual.selectScene("plasma")
        assertFalse(looks.prefs.contains(LookStore.KEY_LOOK))
    }
}
