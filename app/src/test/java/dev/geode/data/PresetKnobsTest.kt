package dev.geode.data

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The knobs a preset keeps, in the text a file, a share link and a backup carry. */
@RunWith(RobolectricTestRunner::class)
class PresetKnobsTest {
    /** A preset as an app without knobs writes it. */
    private val before = """{"version":3,"name":"Look","sceneId":"julia","params":{"speed":2}}"""

    @Test
    fun whatIsWrittenIsRead() {
        val knobs = mapOf("speed" to 0.1f, "color" to -0.333333f, "glow" to 2f)
        val text = PresetKnobs.write(before, knobs)
        assertEquals(knobs, PresetKnobs.read(text))
        val rest = JSONObject(text).apply { remove("knobs") }
        assertEquals("the rest of the preset is as native wrote it", JSONObject(before).toString(), rest.toString())
    }

    @Test
    fun aPresetThatTurnedNoneIsTheTextItAlwaysWas() {
        assertEquals(before, PresetKnobs.write(before, emptyMap()))
    }

    @Test
    fun anOlderPresetHasEveryKnobAtRest() {
        assertTrue(PresetKnobs.read(before).isEmpty())
    }

    @Test
    fun whatMakesNoSenseIsLeftOut() {
        assertEquals(mapOf("a" to 1f), PresetKnobs.read("""{"knobs":{"a":1,"b":"x","c":null,"d":[1],"${"e".repeat(65)}":1}}"""))
        assertTrue(PresetKnobs.read("""{"knobs":[1,2]}""").isEmpty())
        assertTrue(PresetKnobs.read("""{"knobs":""").isEmpty())
        assertTrue(PresetKnobs.read("""{"knobs":{"a":1e99}}""").isEmpty())
        val many = (1..40).joinToString(",") { "\"k$it\":0.5" }
        assertEquals(16, PresetKnobs.read("""{"knobs":{$many}}""").size)
    }
}
