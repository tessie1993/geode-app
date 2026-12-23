package dev.geode.journey

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dev.geode.ui.GeodeGameActivity
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * The Looks tab: the Customize tab's controls work, and Presets saves the current look.
 */
@LargeTest
@RunWith(AndroidJUnit4::class)
class VisualsJourneyTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(Onboarded()).around(compose)

    private fun openVisuals() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.awaitNode(hasContentDescription(LIVE_VISUAL))
    }

    /**
     * Kaleidoscope is one of Shape's Basics: the Shape tab, then its Basics group, which starts
     * collapsed like every group (owner, 2026-11-12; the package data is cleared per test, so no
     * group is remembered open). Not through Customize's search: with a query, the results page
     * never let Compose go idle on the CI emulator, and every later step waited for it until the
     * job timed out.
     */
    private fun openCustomizeShape() {
        openVisuals()
        compose.tap("Customize")
        compose.tap("Shape")
        compose.tap("Basics")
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
}
