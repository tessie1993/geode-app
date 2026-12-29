package dev.geode.ui

import android.net.Uri
import android.os.Looper
import android.view.KeyEvent
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.PlaybackException
import dev.geode.ui.theme.LocalTelevision
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** The app's own player for a finished video: its controls, what it says when it cannot play, and what it tells the music. */
@RunWith(RobolectricTestRunner::class)
class VideoPlayerTest {
    @get:Rule
    val compose = createComposeRule()

    private var elsewhere = 0
    private var closed = 0

    private fun face(
        playing: Boolean = true,
        problem: VideoProblem? = null,
    ) {
        compose.setContent {
            MaterialTheme {
                VideoPlayerFace(
                    title = "Loop one",
                    playing = playing,
                    problem = problem,
                    positionMs = { 5_000L },
                    durationMs = 65_000L,
                    onPlayPause = {},
                    onSeek = {},
                    onOpenElsewhere = { elsewhere++ },
                    onClose = { closed++ },
                ) {}
            }
        }
    }

    private fun picture(label: String) =
        compose.onNode(SemanticsMatcher("a tap here: $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label })

    /** In steps, as frames come: what a tap changed is drawn a frame after it. */
    private fun pass(ms: Long) =
        repeat((ms / STEP_MS).toInt()) {
            compose.mainClock.advanceTimeBy(STEP_MS)
            compose.waitForIdle()
        }

    @Test
    fun theControlsLeaveAPlayingVideoAndATapBringsThemBack() {
        compose.mainClock.autoAdvance = false
        face()
        pass(1_000L)
        compose.onNodeWithContentDescription("Pause").assertExists()
        pass(10_000L)
        compose.onNodeWithContentDescription("Pause").assertDoesNotExist()
        picture("Show controls").performClick()
        pass(1_000L)
        compose.onNodeWithContentDescription("Pause").assertExists()
        compose.onNodeWithText("0:05 / 1:05").assertExists()
    }

    @Test
    fun aPausedVideoKeepsItsControls() {
        compose.mainClock.autoAdvance = false
        face(playing = false)
        pass(60_000L)
        compose.onNodeWithContentDescription("Play").assertExists()
        compose.onNodeWithContentDescription("Close").performClick()
        pass(100L)
        assertEquals(1, closed)
    }

    @Test
    fun aRemoteReachesTheControls() {
        lateinit var focus: FocusManager
        lateinit var input: InputModeManager
        compose.setContent {
            focus = LocalFocusManager.current
            input = LocalInputModeManager.current
            CompositionLocalProvider(LocalTelevision provides true) {
                MaterialTheme { VideoPlayerFace("Loop one", true, null, { 5_000L }, 65_000L, {}, {}, {}, {}) {} }
            }
        }
        compose.runOnIdle { input.requestInputMode(InputMode.Keyboard) }
        repeat(4) { compose.runOnIdle { focus.moveFocus(FocusDirection.Down) } }
        compose.onNodeWithContentDescription("Pause").assertIsFocused()
        repeat(4) { compose.runOnIdle { focus.moveFocus(FocusDirection.Up) } }
        compose.onNodeWithContentDescription("Close").assertIsFocused()
    }

    @Test
    fun playAndPauseKeysAreTheVideos() {
        assertEquals(false, videoPlaysAfter(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, playing = true))
        assertEquals(true, videoPlaysAfter(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, playing = false))
        assertEquals(true, videoPlaysAfter(KeyEvent.KEYCODE_MEDIA_PLAY, playing = true))
        assertEquals(false, videoPlaysAfter(KeyEvent.KEYCODE_MEDIA_PAUSE, playing = false))
        assertEquals("the volume is not the player's", null, videoPlaysAfter(KeyEvent.KEYCODE_VOLUME_UP, playing = true))
    }

    @Test
    fun aVideoThatCannotPlayHereIsOfferedToAnotherApp() {
        face(playing = false, problem = VideoProblem.UNPLAYABLE)
        compose.onNodeWithText("BeatRealms cannot play this video. Another app may be able to.").assertExists()
        compose.onNodeWithText("Open in another app").performClick()
        compose.runOnIdle { assertEquals(1, elsewhere) }
        compose.onNodeWithContentDescription("Play").assertDoesNotExist()
    }

    @Test
    fun aFileThatIsGoneIsNotOfferedToAnotherApp() {
        face(playing = false, problem = VideoProblem.MISSING)
        compose.onNodeWithText("This video is not on your device any more.").assertExists()
        compose.onNodeWithText("Open in another app").assertDoesNotExist()
        compose.onNodeWithContentDescription("Open in another app").assertDoesNotExist()
    }

    @Test
    fun onlyAFileNotFoundIsAMissingVideo() {
        fun of(code: Int) = videoProblem(PlaybackException("x", null, code))
        assertEquals(VideoProblem.MISSING, of(PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND))
        assertEquals(VideoProblem.UNPLAYABLE, of(PlaybackException.ERROR_CODE_DECODER_INIT_FAILED))
        assertEquals(VideoProblem.UNPLAYABLE, of(PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED))
    }

    private class Owner : LifecycleOwner {
        val registry = LifecycleRegistry.createUnsafe(this)

        override val lifecycle: Lifecycle get() = registry
    }

    /** The real player, on a file that is not there: it pauses the music once, says so, and does not start by itself again. */
    @Test
    fun theMusicIsPausedOnceAndNotOnTheWayBackToTheApp() {
        val owner = Owner().apply { registry.currentState = Lifecycle.State.RESUMED }
        var musicPauses = 0
        compose.setContent {
            CompositionLocalProvider(LocalLifecycleOwner provides owner) {
                MaterialTheme { VideoPlayerDialog(Uri.parse("file:///gone.mp4"), "Loop one", { musicPauses++ }, { closed++ }) }
            }
        }
        compose.waitUntil(10_000L) {
            shadowOf(Looper.getMainLooper()).idle()
            compose.onAllNodes(hasText("This video is not on your device any more.")).fetchSemanticsNodes().isNotEmpty()
        }
        assertEquals(1, musicPauses)

        compose.runOnIdle { owner.registry.currentState = Lifecycle.State.CREATED }
        compose.runOnIdle { owner.registry.currentState = Lifecycle.State.RESUMED }
        compose.waitForIdle()
        compose.onNodeWithContentDescription("Close").assertExists()
        assertEquals(1, musicPauses)
        assertEquals(0, closed)
    }

    private companion object {
        const val STEP_MS = 100L
    }
}
