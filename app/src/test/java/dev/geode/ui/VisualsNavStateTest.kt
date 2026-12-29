package dev.geode.ui

import androidx.compose.runtime.mutableStateListOf
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Back through Looks: a page picked by name is a step, a page swiped to is only looked at. */
class VisualsNavStateTest {
    private val pages = VisualsNavState(mutableStateListOf(VisualsKey.root))

    @Test
    fun howeverManyPagesWereSwipedByBackIsOneStepToStyles() {
        pages.swipeTo(VisualsPage.PRESETS)
        pages.swipeTo(VisualsPage.STYLES)
        pages.swipeTo(VisualsPage.PRESETS)
        assertEquals(VisualsTabs.indexOf(VisualsPage.PRESETS), pages.selectedTab)
        assertTrue(pages.pop())
        assertEquals(VisualsPage.STYLES, pages.top)
        assertFalse("from Styles back leaves Looks", pages.pop())
    }

    @Test
    fun swipingHomeLeavesNothingToGoBackTo() {
        pages.openTab(VisualsPage.PRESETS)
        pages.swipeTo(VisualsPage.STYLES)
        assertEquals(VisualsPage.STYLES, pages.top)
        assertFalse(pages.pop())
    }

    @Test
    fun theKnobsAreTheThirdPageAndBackFromThemIsStyles() {
        assertEquals(listOf(VisualsPage.STYLES, VisualsPage.PRESETS, VisualsPage.KNOBS), VisualsTabs)
        pages.openTab(VisualsPage.KNOBS)
        assertEquals(2, pages.selectedTab)
        assertEquals("saved by its name", VisualsKey.Page(VisualsPage.KNOBS), VisualsKey.fromId("KNOBS"))
        assertTrue(pages.pop())
        assertEquals(VisualsPage.STYLES, pages.top)
    }

    @Test
    fun theSettingsGoBackToThePageTheyWereOpenedFrom() {
        pages.swipeTo(VisualsPage.PRESETS)
        pages.openTab(VisualsPage.SETTINGS)
        assertEquals("its tab stays marked", VisualsTabs.indexOf(VisualsPage.PRESETS), pages.selectedTab)
        assertTrue(pages.pop())
        assertEquals(VisualsPage.PRESETS, pages.top)
    }
}
