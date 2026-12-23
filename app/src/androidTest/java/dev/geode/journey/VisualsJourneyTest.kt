package dev.geode.journey

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.ui.GeodeGameActivity
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * The Looks tab: the Customize tab's controls work, and Presets saves the current look.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class VisualsJourneyTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(HiltAndroidRule(this)).around(Onboarded()).aroundApp(compose)

    private fun openVisuals() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.awaitNode(hasContentDescription(LIVE_VISUAL))
    }

    /**
     * Kaleidoscope is one of Shape's Basics, which the Shape tab opens on. Not through Customize's search: with a
     * query, the results page never let Compose go idle on the CI emulator, and every later step waited for it until
     * the job timed out.
     */
    private fun openCustomizeShape() {
        openVisuals()
        compose.tap("Customize")
        compose.tap("Shape")
    }

    /** The slider's name row, its label and its value merged into one node. */
    private fun kaleidoscopeRow(value: String) = hasText("Kaleidoscope") and hasText(value)

    /** The slider itself: named Kaleidoscope, and a slider (it takes a progress). */
    private val kaleidoscopeSlider = hasContentDescription("Kaleidoscope") and SemanticsMatcher.keyIsDefined(SemanticsActions.SetProgress)

    /**
     * Kaleidoscope is one slider (owner, 2026-11-12), in place of the checkbox and its Folds menu: it starts
     * Off, and a move to 8 reads "8", the folds the styles draw.
     */
    @Test
    fun kaleidoscopeSliderStartsOffAndSetsTheFolds() {
        openCustomizeShape()
        compose.awaitNode(kaleidoscopeRow("Off"))
        val slider = compose.onAllNodes(kaleidoscopeSlider).onFirst()
        slider.performScrollTo()
        slider.performSemanticsAction(SemanticsActions.SetProgress) { it(8f) }
        compose.awaitNode(kaleidoscopeRow("8"))
    }

    /**
     * Presets has one save path: "Save as preset" opens a dialog, and the saved look shows under Mine and on All,
     * where the presets of the style on screen come before it.
     */
    @Test
    fun savingTheCurrentLookAddsAPreset() {
        openVisuals()
        compose.tap("Presets")
        compose.tap("Save as preset")
        compose.awaitNode(hasSetTextAction())
        compose.onNode(hasSetTextAction()).setTextWithoutKeyboard("Journey look")
        compose.tap("Save")
        compose.tap("Mine")
        compose.awaitNode(hasText("Journey look"))
        compose.tap("All")
        // The strip is a list too; the presets are the last one.
        compose.onAllNodes(hasScrollToNodeAction()).onLast().performScrollToNode(hasText("Journey look"))
    }

    /**
     * Closing the paywall over a page with a text field leaves the field alone. The window coming back asked Compose
     * for the focus, and under touch only a text field takes it: the keyboard opened by itself, for a field of the
     * locked Pro block at that. A locked block has no semantics, so the view is asked whether text is being typed.
     */
    @Test
    fun closingThePaywallDoesNotOpenAField() {
        openVisuals()
        compose.tap("Customize")
        compose.tap("Colour")
        compose.tap("Your colours")
        compose.tap("Your colours, part of Pro")
        compose.awaitNode(hasText("Restore purchase"))
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { !compose.activity.hasWindowFocus() }
        compose.tap("Close")
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { compose.activity.hasWindowFocus() }
        val typing = { compose.runOnUiThread { compose.activity.currentFocus?.onCheckIsTextEditor() == true } }
        val taken = runCatching { compose.waitUntil(STAYS_MS, typing) }.isSuccess
        assertTrue("a text field took the focus when the paywall closed", !taken)
    }

    private companion object {
        /** How long a field has to take the focus after the window is back. */
        const val STAYS_MS = 3_000L
    }
}
