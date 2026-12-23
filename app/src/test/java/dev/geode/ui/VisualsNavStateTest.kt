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
        pages.swipeTo(VisualsPage.CUSTOMIZE)
        pages.swipeTo(VisualsPage.PRESETS)
        pages.swipeTo(VisualsPage.CUSTOMIZE)
        assertEquals(VisualsTabs.indexOf(VisualsPage.CUSTOMIZE), pages.selectedTab)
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
    fun theSettingsGoBackToThePageTheyWereOpenedFrom() {
        pages.swipeTo(VisualsPage.PRESETS)
        pages.openTab(VisualsPage.SETTINGS)
        assertEquals("its tab stays marked", VisualsTabs.indexOf(VisualsPage.PRESETS), pages.selectedTab)
        assertTrue(pages.pop())
        assertEquals(VisualsPage.PRESETS, pages.top)
    }
}
