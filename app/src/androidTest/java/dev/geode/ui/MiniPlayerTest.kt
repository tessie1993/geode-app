package dev.geode.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTouchHeightIsEqualTo
import androidx.compose.ui.test.assertTouchWidthIsEqualTo
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The mini player over the tab bar: the title opens the Player, and each button is a full 48 dp target of its own. */
@RunWith(AndroidJUnit4::class)
class MiniPlayerTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun theTitleOpensThePlayerAndTheButtonsDoNot() {
        val pressed = mutableListOf<String>()
        compose.setContent {
            MaterialTheme {
                MiniPlayer(
                    title = "Night Drive",
                    subtitle = "Neon Chrome Sea",
                    artworkUri = null,
                    isPlaying = true,
                    positionMs = { 30_000L },
                    durationMs = 60_000L,
                    levels = null,
                    onOpenPlayer = { pressed += "player" },
                    onPlayPause = { pressed += "pause" },
                    onNext = { pressed += "next" },
                    onPrevious = { pressed += "previous" },
                )
            }
        }
        for (label in listOf("Previous", "Pause", "Next")) {
            compose
                .onNodeWithContentDescription(label)
                .assertIsDisplayed()
                // The drawn button is Material's 40 dp; what a finger hits is the touch target around it.
                .assertTouchWidthIsEqualTo(48.dp)
                .assertTouchHeightIsEqualTo(48.dp)
                .performClick()
        }
        compose.onNodeWithText("Night Drive").assertIsDisplayed().performClick()
        assertEquals(listOf("previous", "pause", "next", "player"), pressed)
    }
}
