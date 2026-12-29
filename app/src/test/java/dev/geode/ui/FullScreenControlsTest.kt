package dev.geode.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The buttons over the full-screen visual play the music, upright and on its side; none of them steps the style. */
@RunWith(RobolectricTestRunner::class)
class FullScreenControlsTest {
    @get:Rule
    val compose = createComposeRule()

    private val done = mutableListOf<String>()

    private fun show(state: FullScreenState) = show { state }

    private fun show(state: () -> FullScreenState) =
        compose.setContent {
            MaterialTheme {
                FullScreenControls(
                    state = state(),
                    awake = true,
                    positionMs = { 0L },
                    now = { 0L },
                    actions =
                        FullScreenActions(
                            onPlayPause = { done += "play" },
                            onPrevious = { done += "song -1" },
                            onNext = { done += "song 1" },
                            onRecord = { done += "record" },
                            onRandomLook = { done += "random" },
                            onLeave = { done += "leave" },
                            onSeek = {},
                        ),
                )
            }
        }

    private val song =
        FullScreenState(
            styleName = "Neon Chrome Sea",
            song = "Journey tone",
            playing = true,
            canPlayPause = true,
            canPrevious = true,
            canNext = true,
            durationMs = 60_000L,
        )

    private fun theButtonsPlayTheMusic() {
        show(song)
        for (button in listOf("Previous", "Pause", "Next")) compose.onNodeWithContentDescription(button).performClick()
        assertEquals(listOf("song -1", "play", "song 1"), done)
        compose.onNodeWithContentDescription("Next style").assertDoesNotExist()
    }

    @Test
    @Config(qualifiers = "w411dp-h914dp-port")
    fun uprightTheButtonsPlayTheMusic() = theButtonsPlayTheMusic()

    @Test
    @Config(qualifiers = "w640dp-h360dp-land")
    fun onItsSideTheButtonsPlayTheMusic() = theButtonsPlayTheMusic()

    @Test
    fun withoutASongTheRandomLookStillWorks() {
        show(song.copy(song = null, canPlayPause = false, canPrevious = false, canNext = false))
        compose.onNodeWithContentDescription("Next").assertIsNotEnabled()
        compose.onNodeWithContentDescription("Random look").assertIsEnabled()
    }

    @Test
    fun playStaysInTheMiddleWithoutTheRecordButton() {
        var state by mutableStateOf(song)
        show { state }
        val with = compose.onNodeWithContentDescription("Pause").fetchSemanticsNode().boundsInRoot
        state = song.copy(showRecord = false)
        compose.waitForIdle()
        compose.onNodeWithContentDescription("Record").assertDoesNotExist()
        assertEquals(with, compose.onNodeWithContentDescription("Pause").fetchSemanticsNode().boundsInRoot)
    }
}
