@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.lifecycle.compose.LifecycleStartEffect
import kotlinx.coroutines.delay

/**
 * Whether the controls over the full-screen visual are awake. They wake on [wake] (a tap on the visual, a new track,
 * entering full screen) and fall asleep a while later, so the screen belongs to the visual; [hide] puts them to sleep
 * at once. A fade of zero means they never sleep. While [held] (a PiP window, which shows the visual alone) nothing
 * wakes them.
 *
 * Every start of the activity wakes them ([rememberShellChrome]). While [covered] the timer waits, so a cold start's
 * countdown begins when the app shows.
 */
@Stable
internal class ShellChromeState {
    private var shown by mutableStateOf(true)

    /** Asleep because the timer ran out, not because the user sent them away: they may not know how to get them back. */
    var faded by mutableStateOf(false)
        private set

    /** Set by [rememberShellChrome] while a PiP window is up; a wake then waits until it ends. */
    internal var held by mutableStateOf(false)

    val awake: Boolean get() = shown && !held

    /** Set while the boot intro or a first-run page covers the shell: nothing under it is seen yet. */
    internal var covered by mutableStateOf(false)

    /** Whether the sleep timer runs: awake and in view. Turning true starts it from the top. */
    internal val counting: Boolean get() = awake && !covered

    /** Bumped on every wake, so the sleep timer starts over. */
    internal var stamp by mutableLongStateOf(0L)
        private set

    fun wake() {
        shown = true
        faded = false
        stamp++
    }

    /** A touch on the controls: awake ones start their sleep timer over, so they never fade mid-reach. */
    fun touched() {
        if (awake) stamp++
    }

    fun hide() {
        shown = false
        faded = false
    }

    internal fun sleep() {
        shown = false
        faded = true
    }
}

/**
 * The shell's chrome state, asleep [fadeSeconds] after each wake (the user's Settings value,
 * 0 = never), stretched by the accessibility timeout the user set so TalkBack users are not raced.
 * Any change in [wakeKeys] (the screen, the track) wakes it, and so does every start of the
 * activity. While [held] it stays asleep; while [covered] it stays awake and the timer waits.
 * While [pinned] (the tour is pointing at it) it is awake and does not fade.
 */
@Composable
internal fun rememberShellChrome(
    fadeSeconds: Float,
    held: Boolean,
    pinned: Boolean,
    covered: Boolean,
    vararg wakeKeys: Any?,
): ShellChromeState {
    val state = remember { ShellChromeState() }
    SideEffect {
        state.held = held
        state.covered = covered
    }
    LifecycleStartEffect(state) {
        state.wake()
        onStopOrDispose { }
    }
    val a11y = LocalAccessibilityManager.current
    // In the same frame as the new screen or track, not an effect a frame later.
    // A remember must hold a value; true, not the stamp, whose read would recompose on every touch.
    remember(pinned, *wakeKeys) {
        state.wake()
        true
    }
    LaunchedEffect(state.counting, state.stamp, fadeSeconds, pinned) {
        if (!state.counting || fadeSeconds <= 0f || pinned) return@LaunchedEffect
        val base = (fadeSeconds * MILLIS_PER_SECOND).toLong()
        val timeout = a11y?.calculateRecommendedTimeoutMillis(base, containsIcons = true, containsControls = true) ?: base
        delay(timeout)
        state.sleep()
    }
    return state
}

private const val MILLIS_PER_SECOND = 1000f

/**
 * Restarts [chrome]'s sleep timer on any touch down inside, without taking the touch: watched on
 * the Initial pass, so the buttons and swipes under it work as before. It belongs on what holds both the
 * controls and the visual, never on the controls: they fill the screen over the visual, and Compose gives a
 * touch to the topmost of two overlapping siblings that listens, so the visual would get none.
 */
internal fun Modifier.restartsSleepTimer(chrome: ShellChromeState): Modifier =
    pointerInput(chrome) {
        awaitPointerEventScope {
            while (true) {
                val event = awaitPointerEvent(PointerEventPass.Initial)
                if (event.changes.any { it.changedToDown() }) chrome.touched()
            }
        }
    }
