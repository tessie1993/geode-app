package dev.geode.journey

import android.content.Context
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.BuildConfig
import dev.geode.billing.CachedEntitlement
import dev.geode.billing.PrefsEntitlementStore
import dev.geode.ui.GeodeGameActivity
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.rules.TestRule
import org.junit.runner.Description
import org.junit.runner.RunWith
import org.junit.runners.model.Statement

/**
 * The Looks tab: the Customize tab's controls work, and Presets saves the current look. As a free user, unless the
 * test is marked [OwnsPro].
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class VisualsJourneyTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain =
        RuleChain
            .outerRule(HiltAndroidRule(this))
            .around(Onboarded())
            .around(ProSeed())
            .aroundApp(compose)

    private fun openVisuals() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.awaitNode(hasContentDescription(LIVE_VISUAL))
    }

    /**
     * Zoom is one of Motion's Basics, which the Motion tab opens on. Not through Customize's search: with a
     * query, the results page never let Compose go idle on the CI emulator, and every later step waited for it until
     * the job timed out.
     */
    private fun openCustomizeMotion() {
        openVisuals()
        compose.tap("Customize")
        compose.tap("Motion")
    }

    /** The slider's name row, its label and its value merged into one node. */
    private fun zoomRow(value: String) = hasText("Zoom") and hasText(value)

    /** The slider itself: named [label], and a slider (it takes a progress). */
    private fun sliderNamed(label: String) = hasContentDescription(label) and SemanticsMatcher.keyIsDefined(SemanticsActions.SetProgress)

    /** A Pro slider starts at the style's own value and keeps a move an owner makes. */
    @Test
    @OwnsPro
    fun aProSliderKeepsAnOwnersMove() {
        openCustomizeMotion()
        compose.awaitNode(zoomRow("Default"))
        // Its plain name, without "part of Pro": the slider is not locked.
        compose.awaitNode(sliderNamed("Zoom"))
        val slider = compose.onAllNodes(sliderNamed("Zoom")).onFirst()
        slider.performScrollTo()
        slider.performSemanticsAction(SemanticsActions.SetProgress) { it(2f) }
        compose.awaitNode(zoomRow("2\u00D7"))
    }

    /**
     * Zoom is Pro (core/viz/panel/CustomizeMap's freeControls does not name it). A free user sees the slider
     * and its value, its name says it is part of Pro, and a tap on it opens the paywall and leaves it as it was.
     */
    @Test
    fun aLockedSliderOpensThePaywallAndStays() {
        openCustomizeMotion()
        compose.awaitNode(zoomRow("Default"))
        compose.awaitNode(sliderNamed(LOCKED_ZOOM))
        val slider = compose.onAllNodes(sliderNamed(LOCKED_ZOOM)).onFirst()
        slider.performScrollTo()
        // A touch, not tap(): a slider has no click action to look for. The middle of the track is not the default.
        slider.performClick()
        compose.awaitNode(customizationTitle)
        compose.tap("Close")
        compose.awaitNoNode(customizationTitle)
        compose.awaitNode(zoomRow("Default"))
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
        /** A locked slider's name for TalkBack. */
        const val LOCKED_ZOOM = "Zoom, part of Pro"

        /** The paywall's headline when a locked Customize control opened it. */
        val customizationTitle = hasText("Shape every detail")

        /** How long a field has to take the focus after the window is back. */
        const val STAYS_MS = 3_000L
    }
}

/** Marks a test whose app comes up owning Pro ([ProSeed]). */
@Target(AnnotationTarget.FUNCTION)
@Retention(AnnotationRetention.RUNTIME)
private annotation class OwnsPro

/**
 * Seeds Pro for a test marked [OwnsPro], as the UI tour and the store clips do: the cached entitlement
 * FakeBillingRepository reads when the app first asks for it, so it goes inside the Hilt rule and before the activity.
 * Every other test stays a free user: Orchestrator starts each on a fresh install.
 */
private class ProSeed : TestRule {
    override fun apply(
        base: Statement,
        description: Description,
    ): Statement =
        object : Statement() {
            override fun evaluate() {
                if (description.getAnnotation(OwnsPro::class.java) != null) {
                    // -Pmuzviz.fakeBilling=false points debug at the real Play Store; nothing to seed then.
                    assumeTrue("owning Pro needs a build billed against the fake store", BuildConfig.USE_FAKE_BILLING)
                    val context = ApplicationProvider.getApplicationContext<Context>()
                    val owned = CachedEntitlement(owned = true, verifiedAtMs = System.currentTimeMillis())
                    PrefsEntitlementStore.of(context).save(owned)
                }
                base.evaluate()
            }
        }
}
