package dev.geode.journey

import android.Manifest
import android.content.Context
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.inspector.WindowInspector
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import androidx.test.rule.GrantPermissionRule
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.data.GeodePrefsFiles
import dev.geode.data.LookStore
import dev.geode.ui.GeodeGameActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/** Finding the way: a tab tapped again, a list left and come back to, and a swipe on a phone too busy to read it in time. */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class NavigationJourneyTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(HiltAndroidRule(this)).around(Onboarded()).aroundApp(compose)

    @get:Rule
    val music: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.READ_MEDIA_AUDIO)

    @After
    fun release() = TestTrack.removeFromLibrary()

    @Test
    fun theLibraryTabTappedAgainGoesToItsFirstPage() {
        TestTrack.addToLibrary(TONE_SECONDS)
        compose.awaitEmptyPlayer()
        compose.tap("Library")
        compose.tap("Tracks")
        compose.awaitNoNode(hasText("Duplicates"))
        compose.tap("Library")
        compose.awaitNode(hasText("Duplicates"))
    }

    /** The grid used to go back to the style on screen each time the page was drawn anew. */
    @Test
    fun stylesKeepsItsPlaceWhilePresetsIsOpen() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.awaitNode(stylesGrid)
        compose.onNode(stylesGrid).performSemanticsAction(SemanticsActions.ScrollToIndex) { it(FAR_DOWN) }
        compose.waitForIdle()
        val left = place()
        assertTrue("the grid scrolled: $left", left > 0f)
        compose.tap("Presets")
        compose.awaitNode(hasText("Save as preset"))
        compose.tap("Styles")
        compose.awaitNode(stylesGrid)
        compose.awaitNoNode(hasText("Save as preset"))
        assertEquals(left, place())
    }

    /**
     * Android hands over the moves of a slow frame as one event with the last one's time. A swipe read that way is past the
     * hold's time at its end, and used to start a recording: for a free user, the Pro screen.
     */
    @Test
    fun aSwipeReadInOneGoAfterASlowFrameStepsTheStyle() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.tap(hasContentDescription(UiTour.FULL_SCREEN) and hasClickAction())
        compose.awaitNoNode(hasText("Presets"))
        compose.waitForIdle()
        assertEquals("no style chosen yet", null, savedLook())
        onMain { lateSwipe() }
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { savedLook() != null || compose.paywallUp() }
        assertTrue("the Pro screen opened", !compose.paywallUp())
    }

    /** A swipe to the left begun [LATE_MS] ago, all of its moves in one event. */
    private fun lateSwipe() {
        val window = WindowInspector.getGlobalWindowViews().last { it.isShown }
        val y = window.height / 2f
        val from = window.width * SWIPE_FROM
        val step = window.width * SWIPE_WIDTH / MOVES
        val down = SystemClock.uptimeMillis() - LATE_MS

        fun send(event: MotionEvent) {
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            window.dispatchTouchEvent(event)
            event.recycle()
        }
        send(MotionEvent.obtain(down, down, MotionEvent.ACTION_DOWN, from, y, 0))
        val moves = MotionEvent.obtain(down, down + MOVE_MS, MotionEvent.ACTION_MOVE, from - step, y, 0)
        for (i in 2..MOVES) moves.addBatch(down + i * MOVE_MS, from - i * step, y, 1f, 1f, 0)
        // The finger rested at the end of its way until the app could look.
        moves.addBatch(down + LATE_MS, from - MOVES * step, y, 1f, 1f, 0)
        send(moves)
        send(MotionEvent.obtain(down, down + LATE_MS, MotionEvent.ACTION_UP, from - MOVES * step, y, 0))
    }

    private fun place(): Float =
        compose
            .onNode(stylesGrid)
            .fetchSemanticsNode()
            .config[SemanticsProperties.VerticalScrollAxisRange]
            .value()

    private fun savedLook(): String? =
        ApplicationProvider
            .getApplicationContext<Context>()
            .getSharedPreferences(GeodePrefsFiles.VIZ, Context.MODE_PRIVATE)
            .getString(LookStore.KEY_LIVE_STATE, null)

    private fun ComposeTestRule.paywallUp() = onAllNodes(hasText(UiTour.PAYWALL_RESTORE)).fetchSemanticsNodes().isNotEmpty()

    private companion object {
        /** The one thing on Looks › Styles that scrolls up and down to an item. */
        val stylesGrid =
            SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange) and
                SemanticsMatcher.keyIsDefined(SemanticsActions.ScrollToIndex) and isLaidOut

        /** Longer than the 30 s under which the library hides a song. */
        const val TONE_SECONDS = 60.0
        const val FAR_DOWN = 120
        const val LATE_MS = 2_500L
        const val MOVE_MS = 20L
        const val MOVES = 8
        const val SWIPE_FROM = 0.8f
        const val SWIPE_WIDTH = 0.6f
    }
}
