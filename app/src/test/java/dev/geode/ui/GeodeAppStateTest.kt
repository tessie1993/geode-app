package dev.geode.ui

import androidx.compose.runtime.saveable.SaverScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The search overlay belongs to the screen it opened over: any change of destination closes it. Full screen and
 * Settings go back to the screen they were opened from.
 */
class GeodeAppStateTest {
    @Test
    fun navigatingClosesSearch() {
        val state = GeodeAppState(searching = true)
        state.navigateTo(GeodeDestination.VISUALS)
        assertFalse(state.searching)
        assertEquals(GeodeDestination.VISUALS, state.dest)
    }

    @Test
    fun everyShortcutToAScreenClosesSearch() {
        val shortcuts: List<(GeodeAppState) -> Unit> =
            listOf(
                GeodeAppState::openSettingsFolders,
                GeodeAppState::openStudioRender,
                GeodeAppState::openMyVideos,
                GeodeAppState::resetToPlayer,
            )
        for (go in shortcuts) {
            val state = GeodeAppState(dest = GeodeDestination.LIBRARY, searching = true)
            go(state)
            assertFalse(state.searching)
        }
    }

    @Test
    fun fullScreenReturnsToTheScreenItWasOpenedFrom() {
        val state = GeodeAppState(dest = GeodeDestination.PLAYER)
        state.openFullScreen()
        assertEquals(GeodeDestination.VISUALS, state.dest)
        assertTrue(state.fullScreen)
        state.leaveFullScreen()
        assertEquals(GeodeDestination.PLAYER, state.dest)
        assertFalse(state.fullScreen)
    }

    @Test
    fun theOptionsFromFullScreenStayOnLooks() {
        val state = GeodeAppState(dest = GeodeDestination.PLAYER)
        state.openFullScreen()
        state.showLooks()
        assertEquals(GeodeDestination.VISUALS, state.dest)
        assertFalse(state.fullScreen)
    }

    @Test
    fun anyOtherScreenEndsFullScreen() {
        val state = GeodeAppState()
        state.openFullScreen()
        state.navigateTo(GeodeDestination.STUDIO)
        assertFalse(state.fullScreen)
    }

    @Test
    fun aStyleChosenInSearchShowsInLooksStyles() {
        val state = GeodeAppState(dest = GeodeDestination.LIBRARY)
        state.openSearch()
        state.openStyle("terra_ridge")
        assertFalse(state.searching)
        assertEquals(GeodeDestination.VISUALS, state.dest)
        assertEquals(VisualsPage.STYLES, state.visualsPageRequest)
        assertEquals("terra_ridge", state.styleRequest)
    }

    @Test
    fun settingsGoesBackToTheScreenItWasOpenedFrom() {
        val state = GeodeAppState(dest = GeodeDestination.SOUND)
        state.openSettings()
        state.openSettingsFolders()
        state.back()
        assertEquals(GeodeDestination.SOUND, state.dest)
        state.back()
        assertEquals(GeodeDestination.PLAYER, state.dest)
    }

    @Test
    fun theWayBackHoldsEachScreenOnceWithThePlayerAtItsFoot() {
        val state = GeodeAppState()
        assertEquals(listOf(GeodeDestination.PLAYER), state.route)
        state.navigateTo(GeodeDestination.LIBRARY)
        state.navigateTo(GeodeDestination.SOUND)
        assertEquals("a tab takes the other's place", listOf(GeodeDestination.PLAYER, GeodeDestination.SOUND), state.route)
        state.openFullScreen()
        assertEquals(listOf(GeodeDestination.PLAYER, GeodeDestination.SOUND, GeodeDestination.VISUALS), state.route)
        state.openSettings()
        assertEquals(listOf(GeodeDestination.PLAYER, GeodeDestination.VISUALS, GeodeDestination.SETTINGS), state.route)
        state.navigateTo(GeodeDestination.PLAYER)
        assertEquals(listOf(GeodeDestination.PLAYER), state.route)
        state.back()
        assertEquals("home is never left behind", listOf(GeodeDestination.PLAYER), state.route)
    }

    @Test
    fun fullScreenOpenedFromLooksStaysOnLooks() {
        val state = GeodeAppState(dest = GeodeDestination.VISUALS)
        state.openFullScreen()
        state.back()
        assertFalse(state.fullScreen)
        assertEquals(GeodeDestination.VISUALS, state.dest)
    }

    @Test
    fun settingsStillGoesBackThereAfterARestore() {
        val state = GeodeAppState(dest = GeodeDestination.SOUND)
        state.openSettings()
        val keepsAll =
            object : SaverScope {
                override fun canBeSaved(value: Any) = true
            }
        val saved = with(GeodeAppState.Saver) { keepsAll.save(state) }
        val restored = checkNotNull(GeodeAppState.Saver.restore(checkNotNull(saved)))
        assertEquals(GeodeDestination.SETTINGS, restored.dest)
        restored.back()
        assertEquals(GeodeDestination.SOUND, restored.dest)
    }

    @Test
    fun aSavedRecordingOpensInMyVideosFromFullScreen() {
        val state = GeodeAppState(dest = GeodeDestination.PLAYER, studioSection = StudioSection.RENDER)
        state.openFullScreen()
        state.openMyVideos()
        assertEquals(GeodeDestination.STUDIO, state.dest)
        assertEquals(StudioSection.MY_VIDEOS, state.studioSection)
        assertFalse(state.fullScreen)
    }

    @Test
    fun theFourTabsAreLibraryLooksSoundAndStudio() {
        assertEquals(
            listOf(GeodeDestination.LIBRARY, GeodeDestination.VISUALS, GeodeDestination.SOUND, GeodeDestination.STUDIO),
            GeodeTabs,
        )
    }
}
