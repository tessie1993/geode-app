package dev.geode.ui

import dev.geode.engine.bridge.PanelNative
import dev.geode.model.SceneParams
import dev.geode.model.TestCatalogue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PanelHistoryTest {
    init {
        TestCatalogue.install()
    }

    private val recorded = mutableListOf<String>()
    private val history =
        PanelHistory(
            recordLook = { _, _, style, nowMs, discrete ->
                recorded += "$style@$nowMs:$discrete"
                PanelNative.PARAM_HISTORY_UNDO
            },
            now = { 42L },
        )

    @Test
    fun `a record reaches native and lights Undo`() {
        history.record(SceneParams.DEFAULT, "glass_orb", discrete = true)
        assertEquals(listOf("glass_orb@42:true"), recorded)
        assertEquals(ParamHistoryState(canUndo = true, canRedo = false), history.state.value)
    }

    @Test
    fun `a try of a locked control records nothing`() {
        history.trying = true
        history.record(SceneParams.DEFAULT, "glass_orb", discrete = false)
        assertTrue(recorded.isEmpty())
        assertFalse(history.state.value.canUndo)
        history.trying = false
        history.record(SceneParams.DEFAULT, "glass_orb", discrete = false)
        assertEquals(1, recorded.size)
    }

    @Test
    fun `the buttons follow the bits native reports`() {
        history.show(PanelNative.PARAM_HISTORY_UNDO or PanelNative.PARAM_HISTORY_REDO)
        assertEquals(ParamHistoryState(canUndo = true, canRedo = true), history.state.value)
        history.show(0)
        assertEquals(ParamHistoryState(), history.state.value)
    }
}
