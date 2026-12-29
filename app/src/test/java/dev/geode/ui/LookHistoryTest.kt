package dev.geode.ui

import dev.geode.engine.bridge.ParamsNative
import dev.geode.model.SceneParams
import dev.geode.model.TestCatalogue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LookHistoryTest {
    init {
        TestCatalogue.install()
    }

    private val look = SceneParams.DEFAULT.with("speed", 2f)
    private val recorded = mutableListOf<String>()
    private var left = 0
    private var kept = "plasma"
    private val history =
        LookHistory(
            recordLook = { _, style, nowMs, discrete ->
                recorded += "$style@$nowMs:$discrete"
                left = ParamsNative.PARAM_HISTORY_UNDO
                left
            },
            takeBack = { into ->
                if (left == 0) {
                    null
                } else {
                    left = 0
                    look.frameInto(into)
                    kept
                }
            },
            state = { left },
            now = { 42L },
        )

    @Test
    fun `a record reaches native and lights Undo`() {
        assertFalse(history.canUndo.value)
        history.record(SceneParams.DEFAULT, "glass_orb", discrete = true)
        assertEquals(listOf("glass_orb@42:true"), recorded)
        assertTrue(history.canUndo.value)
    }

    @Test
    fun `undo hands back the look with its style and goes dark after the last one`() {
        history.record(look, "plasma", discrete = true)
        val back = history.undo()
        assertEquals("plasma", back?.style)
        assertEquals(look, back?.params)
        assertEquals("the knobs were at rest", "", back?.knobs)
        assertFalse(history.canUndo.value)
        assertNull(history.undo())
    }

    @Test
    fun `the knobs go with the style and come back with it`() {
        val knobs = "styleknobs|2\nplasma|speed=0.8\n"
        history.record(look, "plasma", knobs, discrete = false)
        kept = recorded.single().substringBefore('@')
        val back = history.undo()
        assertEquals("plasma", back?.style)
        assertEquals(knobs, back?.knobs)
    }
}
