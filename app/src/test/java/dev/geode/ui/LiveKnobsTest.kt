package dev.geode.ui

import dev.geode.data.GeodePrefsFiles
import dev.geode.data.LookStore
import dev.geode.data.Preset
import dev.geode.data.VizUiState
import dev.geode.data.backup.BackupFormat
import dev.geode.data.prefs.BackupClass
import dev.geode.model.SceneParams
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The knobs of the look on screen: each style keeps its own, and Undo, a preset and a restart carry them. */
class LiveKnobsTest {
    private val looks = TestLooks()
    private val visual get() = looks.visual
    private val shown get() = looks.shown

    private val preset = Preset("Look", "julia", 0.5f, 0.1f, SceneParams.DEFAULT.with("speed", 2f), mapOf("glow" to 1.5f))

    init {
        visual.selectScene("plasma")
    }

    private fun turned(styleId: String = shown.sceneId) = looks.knobs.turned(shown.styleKnobs, styleId)

    private fun undo() = visual.undoLook { true }

    @Test
    fun `a turn is the style's own and is there when it comes back`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        visual.selectScene("julia")
        assertTrue(turned().isEmpty())
        visual.turnKnob("julia", "speed", 0.5f)
        visual.selectScene("plasma")
        assertEquals(mapOf("speed" to 0.75f), turned())
        assertEquals(mapOf("speed" to 0.5f), turned("julia"))
    }

    @Test
    fun `a turn meant for a style that has left the screen does nothing`() {
        visual.selectScene("julia")
        visual.turnKnob("plasma", "speed", 0.75f)
        assertEquals("", shown.styleKnobs)
    }

    @Test
    fun `undo takes a turn back`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        visual.turnKnob("plasma", "glow", 0f)
        undo()
        assertEquals(mapOf("speed" to 0.75f), turned())
        undo()
        assertEquals("", shown.styleKnobs)
        assertEquals("plasma", shown.sceneId)
    }

    @Test
    fun `picking the style that is up rests its knobs and only its own, and undo brings them back`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        visual.selectScene("julia")
        visual.turnKnob("julia", "speed", 0.5f)
        visual.selectScene("julia")
        assertTrue(turned().isEmpty())
        assertEquals(mapOf("speed" to 0.75f), turned("plasma"))
        undo()
        assertEquals(mapOf("speed" to 0.5f), turned())
    }

    @Test
    fun `Auto putting up the style that is up leaves its knobs`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        visual.selectScene("plasma", keepsKnobs = true)
        assertEquals(mapOf("speed" to 0.75f), turned())
    }

    @Test
    fun `reset rests all eight of this style, with undo`() {
        assertFalse("nothing to rest", visual.resetKnobs())
        visual.turnKnob("plasma", "speed", 0.75f)
        visual.turnKnob("plasma", "hits", 1f)
        assertTrue(visual.resetKnobs())
        assertEquals("", shown.styleKnobs)
        undo()
        assertEquals(mapOf("speed" to 0.75f, "hits" to 1f), turned())
    }

    @Test
    fun `a preset brings its knobs, and one without any rests them`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        visual.selectScene("julia")
        visual.turnKnob("julia", "speed", 0.5f)
        visual.applyPreset(preset)
        assertEquals("the preset's alone", preset.knobs, turned())
        assertTrue(looks.knobs.shows(shown, preset))
        visual.applyPreset(preset.copy(knobs = emptyMap()))
        assertTrue(turned().isEmpty())
        assertFalse(looks.knobs.shows(shown, preset))
        assertEquals("another style's stay", mapOf("speed" to 0.75f), turned("plasma"))
        undo()
        assertEquals(preset.knobs, turned())
    }

    @Test
    fun `a preset nobody picked by hand leaves the knobs unless it has its own`() {
        visual.selectScene("julia")
        visual.turnKnob("julia", "speed", 0.5f)
        visual.applyPreset(preset.copy(knobs = emptyMap()), keepsKnobs = true)
        assertEquals(mapOf("speed" to 0.5f), turned())
        visual.applyPreset(preset, keepsKnobs = true)
        assertEquals(preset.knobs, turned())
    }

    @Test
    fun `a turned knob is no longer the preset as it was saved`() {
        visual.applyPreset(preset)
        visual.turnKnob("julia", "speed", 0.5f)
        assertFalse(looks.knobs.shows(shown, preset))
        assertTrue(looks.knobs.shows(shown, preset.copy(knobs = looks.knobs.turned(shown.styleKnobs, "julia"))))
    }

    @Test
    fun `a knob turned on a preview leaves with it`() {
        visual.previewScene("julia")
        visual.turnKnob("julia", "speed", 0.5f)
        undo()
        assertEquals("plasma", shown.sceneId)
        assertEquals("", shown.styleKnobs)
    }

    @Test
    fun `putting a look back brings its knobs`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        val before = shown
        visual.resetKnobs()
        visual.restoreLook(before)
        assertEquals(before, shown)
    }

    @Test
    fun `the knobs of every style outlive a restart`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        assertFalse("not written while they turn", looks.prefs.contains(LookStore.KEY_KNOBS))
        visual.selectScene("julia")
        visual.turnKnob("julia", "glow", 2f)
        val was = shown.styleKnobs
        looks.restart()
        assertEquals(was, shown.styleKnobs)
        assertEquals(was, LookStore.savedKnobs(looks.prefs))
    }

    @Test
    fun `a phone backup carries them as it does the look`() {
        val kept = BackupFormat.declaredKeys.filter { it.name == LookStore.KEY_LOOK || it.name == LookStore.KEY_KNOBS }
        assertEquals(2, kept.size)
        assertTrue(kept.all { it.file == GeodePrefsFiles.VIZ && it.backup == BackupClass.PORTABLE && !it.retired })
    }

    @Test
    fun `a new install has every knob at rest`() {
        assertEquals("", VizUiState().styleKnobs)
        assertEquals("", LookStore.savedKnobs(looks.prefs))
    }

    @Test
    fun `the live look the engine draws has the knobs`() {
        visual.turnKnob("plasma", "speed", 0.75f)
        val look = liveLook(shown, soundTuning = null, reducedMotion = false, underlay = null)
        assertEquals(shown.styleKnobs, look.styleKnobs)
    }
}
