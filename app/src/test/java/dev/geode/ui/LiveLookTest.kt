package dev.geode.ui

import androidx.core.content.edit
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

    /** The style a new install opens on. */
    private val first = VizUiState().sceneId

    private val preset = Preset("Look", "julia", 0.5f, 0.1f, SceneParams.DEFAULT.with("speed", 2f).with("zoom", 1.5f))

    private fun save(
        key: String,
        text: String,
    ) = looks.prefs.edit { putString(key, text) }

    private fun undo() = visual.undoLook { true }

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
    fun `picking the style that is up puts it back as it is built`() {
        visual.applyPreset(preset)
        visual.selectScene("julia")
        assertAsBuilt("julia")
        undo()
        assertEquals(preset.params, shown.params)
    }

    @Test
    fun `undo goes back look by look, each on its own style`() {
        visual.selectScene("plasma")
        visual.applyPreset(preset)
        assertShows(preset)
        visual.applyPreset(preset)
        visual.selectScene("silk_web")
        assertEquals("the preset that was up already is no change", listOf(first, "plasma", "julia"), looks.undoable)
        undo()
        assertEquals("julia" to preset.params, shown.sceneId to shown.params)
        undo()
        assertAsBuilt("plasma")
        undo()
        assertAsBuilt(first)
        undo()
        assertAsBuilt(first)
    }

    @Test
    fun `undo passes over a style the user may no longer keep`() {
        visual.selectScene("plasma")
        visual.selectScene("julia")
        visual.undoLook { it != "plasma" }
        assertAsBuilt(first)
    }

    @Test
    fun `undo during a preview goes back to the chosen look`() {
        visual.applyPreset(preset)
        visual.previewScene("plasma")
        undo()
        assertShows(preset)
        assertEquals(listOf(first), looks.undoable)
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
        save(LookStore.KEY_LIVE_STATE, old)
        looks.restart()
        assertAsBuilt("julia")
        assertEquals("the old key is left as it is", old, looks.prefs.getString(LookStore.KEY_LIVE_STATE, null))
    }

    @Test
    fun `the look saved under the new key wins over the old one`() {
        save(LookStore.KEY_LIVE_STATE, looks.texts.write(preset.copy(sceneId = "plasma")))
        save(LookStore.KEY_LOOK, looks.texts.write(preset))
        looks.restart()
        assertShows(preset)
    }

    @Test
    fun `a saved look that cannot be read opens the first style`() {
        save(LookStore.KEY_LOOK, "{")
        looks.restart()
        assertAsBuilt(first)
    }

    @Test
    fun `nothing is saved until the changes pause`() {
        visual.selectScene("plasma")
        assertFalse(looks.prefs.contains(LookStore.KEY_LOOK))
    }
}
