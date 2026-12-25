package dev.geode.journey

import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performScrollToNode
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.ui.GeodeGameActivity
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * The Looks tab: Presets saves the current look.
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
