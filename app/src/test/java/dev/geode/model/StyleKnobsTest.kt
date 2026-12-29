package dev.geode.model

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** The shell's reading of native's knob lines; what they hold is core/tests/style_knob_engine_test's to prove. */
class StyleKnobsTest {
    private val assets = Any()

    private class Lines(
        private val text: String,
    ) : StyleKnobs.Reads {
        val turned = mutableListOf<List<Any>>()

        override fun knobs(
            assets: Any,
            styleId: String,
        ): String = if (styleId == "kifs") text else ""

        override fun values(
            assets: Any,
            saved: String,
            styleId: String,
        ): FloatArray = if (styleId == "kifs") floatArrayOf(0.5f, 0.25f) else floatArrayOf()

        override fun turn(
            assets: Any,
            saved: String,
            styleId: String,
            knobId: String,
            value: Float,
        ): String {
            turned += listOf(saved, styleId, knobId, value)
            return "turned"
        }

        override fun reset(
            saved: String,
            styleId: String,
        ): String = "$saved without $styleId"
    }

    private val lines =
        Lines(
            "music\tMusic\tHow much it follows the music.\tsound\t0\t1\t0.5\n" +
                "detail\tFolds\tMore folds, or fewer.\tlook\t-1\t2\t0\n",
        )

    init {
        StyleKnobs.install(lines)
    }

    @After
    fun forget() = StyleKnobs.install(Lines(""))

    @Test
    fun `each line is a knob, in order`() {
        assertEquals(
            listOf(
                StyleKnob("music", "Music", "How much it follows the music.", StyleKnob.About.SOUND, 0f, 1f, 0.5f),
                StyleKnob("detail", "Folds", "More folds, or fewer.", StyleKnob.About.LOOK, -1f, 2f, 0f),
            ),
            StyleKnobs.of(assets, "kifs"),
        )
    }

    @Test
    fun `a style without knobs has none`() {
        assertTrue(StyleKnobs.of(assets, "nowhere").isEmpty())
        assertTrue(StyleKnobs.values(assets, "", "nowhere").isEmpty())
    }

    @Test
    fun `values go by id`() {
        assertEquals(mapOf("music" to 0.5f, "detail" to 0.25f), StyleKnobs.values(assets, "", "kifs"))
    }

    @Test
    fun `a turn and a reset give the next text`() {
        assertEquals("turned", StyleKnobs.turn(assets, "saved", "kifs", "detail", 0.75f))
        assertEquals(listOf<List<Any>>(listOf("saved", "kifs", "detail", 0.75f)), lines.turned)
        assertEquals("saved without kifs", StyleKnobs.reset("saved", "kifs"))
    }

    @Test
    fun `a line it does not know is not misread`() {
        StyleKnobs.install(Lines("music\tMusic\tCaption\tsmell\t0\t1\t0.5\n"))
        assertThrows(IllegalStateException::class.java) { StyleKnobs.of(assets, "kifs") }
        StyleKnobs.install(Lines("music\tMusic\t0\t1\n"))
        assertThrows(IllegalStateException::class.java) { StyleKnobs.of(assets, "kifs") }
    }
}
