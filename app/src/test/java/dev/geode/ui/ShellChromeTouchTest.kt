package dev.geode.ui

import android.app.Application
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ApplicationProvider
import dev.geode.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** The full-screen controls lie over the visual and fill the screen: a touch between their buttons is still the visual's. */
@RunWith(RobolectricTestRunner::class)
class ShellChromeTouchTest {
    @get:Rule
    val compose = createComposeRule()

    private val chrome = ShellChromeState()
    private var taps = 0
    private var randomLooks = 0

    /** Laid out as Looks lays out its full screen: the visual, the controls over it, the sleep timer on what holds both. */
    private fun show() {
        val controls =
            FullScreenActions(
                onStep = {},
                onPlayPause = {},
                onPrevious = {},
                onNext = {},
                onRecord = {},
                onRandomLook = { randomLooks++ },
                onLeave = {},
                onSeek = {},
            )
        val state = FullScreenState("Style", "Song", playing = true, canPlayPause = true, durationMs = 60_000L)
        compose.setContent {
            MaterialTheme {
                Box(Modifier.fillMaxSize().restartsSleepTimer(chrome)) {
                    Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { taps++ } })
                    FullScreenControls(
                        state = state,
                        awake = chrome.awake,
                        positionMs = { 0L },
                        now = { 0L },
                        actions = controls,
                    )
                }
            }
        }
        compose.waitForIdle()
    }

    private fun tapTheVisual() {
        compose.onRoot().performTouchInput { click(Offset(width * 0.5f, height * 0.35f)) }
        compose.waitForIdle()
    }

    @Test
    fun aTouchBetweenTheButtonsReachesTheVisualAndRestartsTheTimer() {
        show()
        val before = chrome.stamp
        tapTheVisual()
        assertEquals("the visual gets the tap", 1, taps)
        assertNotEquals("the timer starts over", before, chrome.stamp)
    }

    @Test
    fun aTapReachesTheVisualWhileTheControlsSleep() {
        chrome.sleep()
        show()
        tapTheVisual()
        assertEquals("the visual gets the tap that wakes the controls", 1, taps)
    }

    @Test
    fun aButtonOnTheControlsKeepsItsTouch() {
        show()
        val label = ApplicationProvider.getApplicationContext<Application>().getString(R.string.player_random_look)
        compose.onNodeWithContentDescription(label).performTouchInput { click() }
        compose.waitForIdle()
        assertEquals("the button gets the tap", 1, randomLooks)
        assertEquals("the visual does not", 0, taps)
    }
}
