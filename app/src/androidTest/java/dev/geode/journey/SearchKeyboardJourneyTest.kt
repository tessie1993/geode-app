package dev.geode.journey

import android.os.ParcelFileDescriptor
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.view.ViewTreeObserver
import android.view.WindowInsets
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import androidx.test.platform.app.InstrumentationRegistry
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.ui.GeodeGameActivity
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * Library's search as a user has it: the keyboard comes up with the field and stays while the words
 * change, and Back puts the keyboard away and then the search. In the screen tour the keyboard left
 * a tenth of a second after it had come, and no Back closed the search after that.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class SearchKeyboardJourneyTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(HiltAndroidRule(this)).around(Onboarded()).around(compose)

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val field = hasSetTextAction()

    @Test
    fun typedWordsKeepTheKeyboardAndBackClosesTheSearch() = search { instrumentation.sendStringSync(WORDS) }

    /** The way accessibility services and the screen tour put text in a field. */
    @Test
    fun setWordsKeepTheKeyboardAndBackClosesTheSearch() = search { compose.onAllNodes(field).onFirst().setTextWithoutKeyboard(WORDS) }

    private fun search(enter: () -> Unit) {
        shell("settings put secure show_ime_with_hard_keyboard 1")
        shell("ime reset")
        compose.awaitEmptyPlayer()
        compose.tap("Library")
        logFocusMoves()
        compose.tap("Search")
        compose.awaitNode(field)
        // Some of CI's emulators start with Android's keyboard refused for the whole screen, whatever the app asks.
        val up = runCatching { compose.waitUntil(JOURNEY_TIMEOUT_MS) { keyboardUp() } }.isSuccess
        log("keyboard ${if (up) "up" else "refused"}")
        if (!up) {
            (shell("dumpsys input_method") + shell("dumpsys window displays"))
                .lines()
                .filter {
                    IME.containsMatchIn(it)
                }.forEach { Log.i(TAG, it) }
        }

        enter()
        compose.awaitNode(field and hasText(WORDS))
        log("words in")
        val left = up && runCatching { compose.waitUntil(STAYS_MS) { !keyboardUp() } }.isSuccess
        log("keyboard ${if (left) "left" else "stayed"}")

        var backs = 0
        while (backs < MAX_BACKS && searching()) {
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
            backs++
            runCatching { compose.waitUntil(STAYS_MS) { !searching() } }
            log("back $backs: searching=${searching()}")
        }
        assertTrue("the search was still open after $backs presses of Back", !searching())
        assertTrue("the keyboard left while the words were typed", !left)
    }

    private fun shell(command: String) =
        ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command)).use {
            it.readBytes().decodeToString()
        }

    private fun searching() = compose.onAllNodes(field).fetchSemanticsNodes().isNotEmpty()

    private fun keyboardUp() =
        compose.runOnUiThread {
            compose.activity.window.decorView.rootWindowInsets
                ?.isVisible(WindowInsets.Type.ime()) == true
        }

    private fun log(what: String) {
        val focus = compose.runOnUiThread { compose.activity.currentFocus.name() }
        Log.i(TAG, "$what; keyboard=${keyboardUp()} focus=$focus")
    }

    /** Which view takes the focus, and from what call: a view that is not the field's puts the keyboard away. */
    private fun logFocusMoves() =
        compose.runOnUiThread {
            compose.activity.window.decorView.viewTreeObserver.addOnGlobalFocusChangeListener(
                ViewTreeObserver.OnGlobalFocusChangeListener { from, to ->
                    Log.i(TAG, "focus ${from.name()} -> ${to.name()}", Throwable("moved here"))
                },
            )
        }

    private fun View?.name() = this?.javaClass?.simpleName ?: "none"

    private companion object {
        const val TAG = "SearchKeyboard"
        const val WORDS = "tone"
        const val STAYS_MS = 2_000L
        const val MAX_BACKS = 3
        val IME =
            Regex(
                "(?i)policy|mCurMethodId|mSelectedMethodId|mImeHidden|mInputShown|mShowRequested|HardKeyboard|mBoundToMethod|hasSystemDecor|trusted",
            )
    }
}
