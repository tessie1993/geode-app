package dev.geode.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.test.swipeRight
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** On the Player a swipe over the visual changes the style, a tap opens full screen, and the song's buttons only the song. */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w411dp-h914dp-port")
class PlayerFaceSwipeTest {
    @get:Rule
    val compose = createComposeRule()

    private val done = mutableListOf<String>()

    @Before
    fun show() =
        compose.setContent {
            MaterialTheme {
                PlayerFace(
                    state = PlayerFaceState("Aurora", "Song", "Artist", canPlayPause = true, canPrevious = true, canNext = true),
                    positionMs = { 0L },
                    actions =
                        PlayerFaceActions(
                            onFullScreen = { done += "full screen" },
                            onStep = { done += "style $it" },
                            onFavourite = {},
                            onSeek = {},
                            onLoop = {},
                            onShuffle = {},
                            onPrevious = { done += "song -1" },
                            onPlayPause = { done += "play" },
                            onNext = { done += "song 1" },
                            onRepeat = {},
                            onRandomLook = {},
                            onRecord = {},
                            onDirector = {},
                        ),
                    stage = Modifier.testTag("stage"),
                )
            }
        }

    @Test
    fun aSwipeOnTheVisualStepsTheStyle() {
        compose.onNodeWithTag("stage").performTouchInput { swipeLeft() }
        compose.onNodeWithTag("stage").performTouchInput { swipeRight() }
        assertEquals(listOf("style 1", "style -1"), done)
    }

    @Test
    fun aTapStillOpensFullScreen() {
        compose.onNodeWithTag("stage").performTouchInput { click() }
        assertEquals(listOf("full screen"), done)
    }

    @Test
    fun theButtonsPlayTheMusic() {
        for (button in listOf("Previous", "Play", "Next")) compose.onNodeWithContentDescription(button).performClick()
        assertEquals(listOf("song -1", "play", "song 1"), done)
        compose.onNodeWithContentDescription("Next style").assertDoesNotExist()
    }

    @Test
    fun theStylesNameStepsItForTalkBack() {
        val actions = compose.onNodeWithText("Aurora").fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals(listOf("Next style", "Previous style"), actions.map { it.label })
        compose.runOnIdle { actions.forEach { it.action() } }
        assertEquals(listOf("style 1", "style -1"), done)
    }
}
