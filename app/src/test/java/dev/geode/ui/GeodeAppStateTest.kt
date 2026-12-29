package dev.geode.ui

import androidx.compose.runtime.saveable.SaverScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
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
    fun theVisualRestsUnderSearchUntilBackLiftsIt() {
        val state = GeodeAppState(dest = GeodeDestination.VISUALS)
        assertFalse(state.searchCovers)
        state.openSearch()
        assertTrue(state.searchCovers)
        state.searchLifting = true
        assertFalse("the gesture shows what lies under it", state.searchCovers)
        state.searchLifting = false
        state.closeSearch()
        assertFalse(state.searchCovers)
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
        val state = GeodeAppState(dest = GeodeDestination.STUDIO)
        state.openSettings()
        state.openSettingsFolders()
        state.back()
        assertEquals(GeodeDestination.STUDIO, state.dest)
        state.back()
        assertEquals(GeodeDestination.PLAYER, state.dest)
    }

    @Test
    fun theWayBackHoldsEachScreenOnceWithThePlayerAtItsFoot() {
        val state = GeodeAppState()
        assertEquals(listOf(GeodeDestination.PLAYER), state.route)
        state.navigateTo(GeodeDestination.LIBRARY)
        state.navigateTo(GeodeDestination.STUDIO)
        assertEquals("a tab takes the other's place", listOf(GeodeDestination.PLAYER, GeodeDestination.STUDIO), state.route)
        state.openFullScreen()
        assertEquals(listOf(GeodeDestination.PLAYER, GeodeDestination.STUDIO, GeodeDestination.VISUALS), state.route)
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
        val state = GeodeAppState(dest = GeodeDestination.STUDIO)
        state.openSettings()
        val saved = with(GeodeAppState.Saver) { keepsAll.save(state) }
        val restored = checkNotNull(GeodeAppState.Saver.restore(checkNotNull(saved)))
        assertEquals(GeodeDestination.SETTINGS, restored.dest)
        restored.back()
        assertEquals(GeodeDestination.STUDIO, restored.dest)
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
    fun goingToThePlayerStartsAtTheSongAndALookElsewhereKeepsItsPage() {
        val state = GeodeAppState()
        state.playerPage = PlayerPage.SOUND
        state.openSettings()
        state.back()
        assertEquals("back from Settings is where it was left", PlayerPage.SOUND, state.playerPage)
        state.navigateTo(GeodeDestination.LIBRARY)
        state.navigateTo(GeodeDestination.PLAYER)
        assertEquals(PlayerPage.NOW, state.playerPage)
    }

    @Test
    fun theOpenPlayerPageIsKeptAcrossARestore() {
        val state = GeodeAppState()
        state.playerPage = PlayerPage.UP_NEXT
        val saved = with(GeodeAppState.Saver) { keepsAll.save(state) }
        assertEquals(PlayerPage.UP_NEXT, checkNotNull(GeodeAppState.Saver.restore(checkNotNull(saved))).playerPage)
    }

    @Test
    fun theOpenTabTappedAgainGoesToItsFirstPageAndAnotherOpensAsItWasLeft() {
        val state = GeodeAppState(dest = GeodeDestination.LIBRARY, studioSection = StudioSection.MY_VIDEOS)
        state.pickTab(GeodeDestination.LIBRARY)
        assertTrue(state.libraryHomeRequest)
        state.pickTab(GeodeDestination.VISUALS)
        assertEquals(GeodeDestination.VISUALS, state.dest)
        assertNull(state.visualsPageRequest)
        state.pickTab(GeodeDestination.VISUALS)
        assertEquals(VisualsPage.STYLES, state.visualsPageRequest)
        state.pickTab(GeodeDestination.STUDIO)
        assertEquals(StudioSection.MY_VIDEOS, state.studioSection)
        state.pickTab(GeodeDestination.STUDIO)
        assertEquals(StudioSection.RENDER, state.studioSection)
        state.pickTab(GeodeDestination.PLAYER)
        state.playerPage = PlayerPage.SOUND
        state.pickTab(GeodeDestination.PLAYER)
        assertEquals(PlayerPage.NOW, state.playerPage)
    }

    @Test
    fun theFourTabsAreThePlayerLibraryLooksAndStudio() {
        assertEquals(
            listOf(GeodeDestination.PLAYER, GeodeDestination.LIBRARY, GeodeDestination.VISUALS, GeodeDestination.STUDIO),
            GeodeTabs,
        )
    }

    private val keepsAll =
        object : SaverScope {
            override fun canBeSaved(value: Any) = true
        }
}
