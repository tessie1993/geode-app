package dev.geode.journey

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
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
 * QA #18: on a phone the old Export dialog's options pushed
 * its Start button below the dialog's edge, so a render could not be started. Studio › Render is
 * now one page whose options scroll above a pinned RenderBar; this checks the bar's Render button
 * is on screen. It does not start a render: with nothing playing the button is disabled, and a
 * render belongs in an export test of its own.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class ExportJourneyTest {
    private val hilt = HiltAndroidRule(this)
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(hilt).around(Onboarded()).around(compose)

    @Test
    fun renderButtonIsReachable() {
        compose.awaitEmptyPlayer()
        compose.tap("Studio")
        compose.tap("Render")

        // The bar's button names the size it renders ("Render 1080p video"); the "Render" tab above the page has Role.Tab.
        val button =
            hasText("Render ", substring = true) and
                hasText(" video", substring = true) and
                SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Button)
        compose.awaitNode(button)
        compose.onAllNodes(button).onFirst().assertIsDisplayed()
    }
}
