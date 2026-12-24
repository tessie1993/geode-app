package dev.geode.ui

import dev.geode.data.AutoVisualsPrefsStore
import dev.geode.data.LookStore
import dev.geode.data.MemoryPrefs
import dev.geode.data.Preset
import dev.geode.data.VizStateStore
import dev.geode.model.STYLE_KNOBS
import dev.geode.model.SceneParams
import dev.geode.model.StyleKnobs
import dev.geode.model.TestCatalogue
import dev.geode.model.VizPlaylistEntry
import dev.geode.model.withStyleKnobsOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The six style knobs belong to the style they were turned on: every change of style (a pick, a preview, a
 * preset, Undo, Auto, which all go through [VisualSettingsController]) leaves them there and brings the
 * next style's own, in one state.
 */
class StyleKnobsPerStyleTest {
    init {
        TestCatalogue.install()
    }

    private val prefs = MemoryPrefs()
    private val looks = MemoryLooks()
    private var store = open()
    private val visual get() = controllerOf(store)
    private val shown get() = store.state.value

    private fun open() =
        VizStateStore(
            prefs,
            // Ended, so nothing is written behind the test: it flushes what it wants saved.
            CoroutineScope(Job().apply { cancel() }),
            AutoVisualsPrefsStore(prefs, SameAuto),
            shaderOf = { null },
            looks = looks,
        )

    private fun controllerOf(store: VizStateStore) =
        VisualSettingsController(
            store,
            object : VisualSettingsController.Host {
                override val presetMorphSeconds = 0f
                override val customShadersAllowed = true
            },
            freeLook = { current, _ -> current },
            keepInputs = { look, _ -> look },
            shaders = PresetShaders { _, _ -> },
            history = PanelHistory({ _, _, _, _, _ -> 0 }, { 0L }),
        )

    /** Saves what is pending and starts over from the prefs, as a new process does. */
    private fun restart() {
        store.flushIfDirty()
        store = open()
    }

    private fun turn(
        name: String,
        value: Float,
    ) = visual.setSceneParams(shown.params.with(name, value))

    private fun knobs(params: SceneParams = shown.params) = STYLE_KNOBS.map { params[it] }

    private val rest = List(STYLE_KNOBS.size) { 0.5f }

    @Test
    fun `a style visited first has its knobs at rest and the rest of the look stays`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        turn("speed", 2f)
        visual.selectScene("julia")
        assertEquals("julia", shown.sceneId)
        assertEquals(rest, knobs())
        assertEquals(2f, shown.params["speed"], 0f)
    }

    @Test
    fun `each style finds its knobs again`() {
        visual.selectScene("plasma")
        STYLE_KNOBS.forEachIndexed { k, name -> turn(name, k / 10f) }
        val plasma = knobs()
        visual.selectScene("julia")
        turn("knobSpace", 0.25f)
        visual.selectScene("plasma")
        assertEquals(plasma, knobs())
        visual.selectScene("julia")
        assertEquals(rest.dropLast(1) + 0.25f, knobs())
    }

    @Test
    fun `a change of style is one state and never pairs a style with another's knobs`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        val before = shown
        val after = before.onStyle("julia")
        assertEquals(before, after.onStyle("plasma"))
        visual.selectScene("julia")
        assertEquals(after, shown)
    }

    @Test
    fun `a preset sets its own style's knobs and leaves the other style's`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        visual.selectScene("julia")
        turn("knobPulse", 0.1f)
        visual.selectScene("plasma")

        visual.applyPreset(Preset("Look", "julia", 0.5f, 0.1f, params = SceneParams.DEFAULT.with("knobPulse", 0.7f)))
        assertEquals("julia", shown.sceneId)
        assertEquals(0.7f, shown.params["knobPulse"], 0f)

        visual.selectScene("plasma")
        assertEquals(0.9f, shown.params["knobPulse"], 0f)
        visual.selectScene("julia")
        assertEquals("applying it set them", 0.7f, shown.params["knobPulse"], 0f)
    }

    @Test
    fun `undo brings back the style with its knobs and every other style's`() {
        visual.selectScene("julia")
        turn("knobPulse", 0.1f)
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        val before = shown

        visual.applyPreset(Preset("Look", "julia", 0.5f, 0.1f, params = SceneParams.DEFAULT.with("knobPulse", 0.7f)))
        visual.restoreLook(before)
        assertEquals(before, shown)
        assertEquals(0.9f, shown.params["knobPulse"], 0f)
        visual.selectScene("julia")
        assertEquals(0.1f, shown.params["knobPulse"], 0f)
    }

    @Test
    fun `every style's knobs outlive a restart and a style at rest is not stored`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        visual.selectScene("julia")
        visual.selectScene("aurora")
        turn("knobTone", 0.2f)
        restart()
        assertEquals("aurora", shown.sceneId)
        assertEquals(0.2f, shown.params["knobTone"], 0f)
        assertEquals("styleknobs|1\nplasma|0.9|0.5|0.5|0.5|0.5|0.5", prefs.getString(LookStore.KEY_STYLE_KNOBS, null))
        visual.selectScene("plasma")
        assertEquals(0.9f, shown.params["knobPulse"], 0f)

        turn("knobPulse", 0.5f)
        visual.selectScene("aurora")
        turn("knobTone", 0.5f)
        store.flushIfDirty()
        assertFalse("nothing turned anywhere: no key", prefs.contains(LookStore.KEY_STYLE_KNOBS))
    }

    @Test
    fun `a preview saves the chosen style with its own knobs`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        visual.previewScene("julia")
        assertEquals(rest, knobs())
        turn("knobPulse", 0.2f)
        restart()
        assertEquals("plasma", shown.sceneId)
        assertEquals(0.9f, shown.params["knobPulse"], 0f)
        visual.selectScene("julia")
        assertEquals(0.2f, shown.params["knobPulse"], 0f)
    }

    @Test
    fun `leaving a locked preview puts the chosen style's knobs back`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        visual.previewScene("julia")
        visual.leavePreview { it != "julia" }
        assertEquals("plasma", shown.sceneId)
        assertEquals(0.9f, shown.params["knobPulse"], 0f)
    }

    @Test
    fun `data saved before the key gives its knobs to the saved style alone`() {
        val old = Preset("__live__", "plasma", 0.5f, 0.1f, params = SceneParams.DEFAULT.with("knobFlow", 0.8f))
        prefs.edit().putString(LookStore.KEY_LIVE_STATE, looks.write(old)).apply()
        store = open()
        assertEquals(old.params, shown.params)
        assertEquals(StyleKnobs.NONE, shown.styleKnobs)
        visual.selectScene("julia")
        assertEquals(rest, knobs())
        visual.selectScene("plasma")
        assertEquals(0.8f, shown.params["knobFlow"], 0f)
    }

    @Test
    fun `a malformed key loses only its bad lines and never the look`() {
        val live = Preset("__live__", "plasma", 0.5f, 0.1f, params = SceneParams.DEFAULT.with("knobFlow", 0.8f))
        val saved =
            listOf(
                "styleknobs|1",
                "plasma|0.1|0.1|0.1|0.1|0.1|0.1",
                "no_such_style|0.1|0.1|0.1|0.1|0.1|0.1",
                "ring|0.1|0.1|0.1",
                "bars|0.1|0.1|x|0.1|0.1|0.1",
                "waves|0.1|0.1|NaN|0.1|0.1|7",
                "",
                "julia|0.25|0.5|0.5|0.5|0.5|0.5",
            ).joinToString("\n")
        prefs
            .edit()
            .putString(LookStore.KEY_LIVE_STATE, looks.write(live))
            .putString(LookStore.KEY_STYLE_KNOBS, saved)
            .apply()
        store = open()
        assertEquals("the look's own knobs win", live.params, shown.params)
        assertEquals("styleknobs|1\njulia|0.25|0.5|0.5|0.5|0.5|0.5", shown.styleKnobs.text())
        for (bad in listOf("", "{}", "styleknobs|2\njulia|0.25|0.5|0.5|0.5|0.5|0.5")) {
            assertEquals(StyleKnobs.NONE, StyleKnobs.parse(bad, TestCatalogue.styleIds(0)))
        }
        assertEquals(StyleKnobs.NONE, StyleKnobs.parse(null, emptyList()))
    }

    @Test
    fun `controls copied from another style's look leave its knobs behind`() {
        val own = SceneParams.DEFAULT.with("knobPulse", 0.9f)
        val other = SceneParams.DEFAULT.with("knobPulse", 0.1f).with("speed", 2f)
        assertEquals(own.with("speed", 2f), other.withStyleKnobsOf(own))
    }

    @Test
    fun `a slider tick keeps the other styles' knobs as the same value`() {
        visual.selectScene("plasma")
        turn("knobPulse", 0.9f)
        visual.selectScene("julia")
        val others = shown.styleKnobs
        turn("knobPulse", 0.3f)
        assertEquals(others, shown.styleKnobs)
        assertFalse("written once the drag pauses, not on the tick", prefs.contains(LookStore.KEY_LIVE_STATE))
        store.flushIfDirty()
        assertTrue(prefs.contains(LookStore.KEY_STYLE_KNOBS))
    }
}

/** Stands in for native's look text, which a JVM test cannot load: each written look is found again by its text. */
private class MemoryLooks : VizStateStore.Looks {
    private val written = mutableMapOf<String, Preset>()

    override val bundled: List<Preset> = emptyList()

    override fun read(text: String): Preset = written.getValue(text)

    override fun write(look: Preset): String = "${look.sceneId} ${look.params.hashCode()}".also { written[it] = look }
}

/** Auto's saved shape as it stands: what it does is native's (shell_prefs_test). */
private object SameAuto : AutoVisualsPrefsStore.Rules {
    override fun entriesFromJson(json: String): List<VizPlaylistEntry> = emptyList()

    override fun entriesToJson(entries: List<VizPlaylistEntry>): String = "[]"

    override fun apply(
        state: IntArray,
        stored: IntArray,
        has: BooleanArray,
        playlistCount: Int,
    ): IntArray = state
}
