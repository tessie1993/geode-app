package dev.geode.ui

import androidx.compose.material3.MaterialTheme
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

/** Over the full-screen visual the song and the look each have their own two buttons, upright and on its side. */
@RunWith(RobolectricTestRunner::class)
class FullScreenControlsTest {
    @get:Rule
    val compose = createComposeRule()

    private val done = mutableListOf<String>()

    private fun show(state: FullScreenState) =
        compose.setContent {
            MaterialTheme {
                FullScreenControls(
                    state = state,
                    awake = true,
                    positionMs = { 0L },
                    now = { 0L },
                    actions =
                        FullScreenActions(
                            onStep = { done += "style $it" },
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
            stepLabels = "Next style" to "Previous style",
        )

    private fun songAndStyleStepApart() {
        show(song)
        for (button in listOf("Previous", "Next", "Previous style", "Next style")) {
            compose.onNodeWithContentDescription(button).performClick()
        }
        assertEquals(listOf("song -1", "song 1", "style -1", "style 1"), done)
    }

    @Test
    @Config(qualifiers = "w411dp-h914dp-port")
    fun uprightTheSongAndTheStyleStepApart() = songAndStyleStepApart()

    @Test
    @Config(qualifiers = "w640dp-h360dp-land")
    fun onItsSideTheSongAndTheStyleStepApart() = songAndStyleStepApart()

    @Test
    fun withoutASongOnlyTheStyleSteps() {
        show(song.copy(song = null, canPlayPause = false, canPrevious = false, canNext = false))
        compose.onNodeWithContentDescription("Next").assertIsNotEnabled()
        compose.onNodeWithContentDescription("Next style").assertIsEnabled()
    }

    @Test
    fun theArrowsSettingHidesOnlyTheStylesArrows() {
        show(song.copy(showArrows = false))
        compose.onNodeWithContentDescription("Next style").assertDoesNotExist()
        compose.onNodeWithContentDescription("Next").assertIsEnabled()
    }
}
