package dev.geode.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.test.DeviceConfigurationOverride
import androidx.compose.ui.test.FontScale
import androidx.compose.ui.test.ForcedSize
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.then
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Local Robolectric Compose tests verifying navigation state restoration, exit-through-home
 * back behavior, and responsive rendering under [DeviceConfigurationOverride].
 */
@RunWith(RobolectricTestRunner::class)
class NavigationAndConfigurationTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun appStateSurvivesRecreationWithDestinationAndStudioSection() {
        val restorationTester = StateRestorationTester(compose)
        lateinit var state: GeodeAppState

        restorationTester.setContent {
            state = rememberSaveable(saver = GeodeAppState.Saver) { GeodeAppState() }
        }

        compose.runOnIdle {
            state.navigateTo(GeodeDestination.STUDIO)
            state.studioSection = StudioSection.MY_VIDEOS
            state.openSearch()
        }

        restorationTester.emulateSavedInstanceStateRestore()

        compose.runOnIdle {
            assertEquals(GeodeDestination.STUDIO, state.dest)
            assertEquals(StudioSection.MY_VIDEOS, state.studioSection)
            assertTrue(state.searching)
        }
    }

    @Test
    fun exitThroughHomeReturnsToPlayerAndClosesSearch() {
        val state = GeodeAppState(dest = GeodeDestination.SETTINGS, searching = true)
        state.resetToPlayer()
        assertTrue(state.onPlayer)
        assertFalse(state.searching)
        assertEquals(StudioSection.RENDER, StudioSection.fromName("EDIT"))
    }

    @Test
    fun noticeBannerRendersUnderLargeFontAndCompactOrExpandedSizes() {
        var actionClicks = 0
        compose.setContent {
            DeviceConfigurationOverride(
                DeviceConfigurationOverride.FontScale(1.5f) then
                    DeviceConfigurationOverride.ForcedSize(DpSize(400.dp, 500.dp)),
            ) {
                MaterialTheme {
                    NoticeBanner(
                        message = "Playback capture paused",
                        action = "Resume",
                        actionDescription = "Resume capture",
                        onAction = { actionClicks++ },
                        onDismiss = {},
                    )
                }
            }
        }

        compose.onNodeWithText("Playback capture paused").assertIsDisplayed()
        compose.onNodeWithText("Resume").assertIsDisplayed().performClick()
        assertEquals(1, actionClicks)
    }
}
