package dev.geode.journey

import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import androidx.test.platform.app.InstrumentationRegistry
import com.google.common.truth.Truth.assertThat
import com.google.common.truth.Truth.assertWithMessage
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.BuildConfig
import dev.geode.billing.FakeBillingRepository
import dev.geode.pro.BillingRepository
import dev.geode.ui.GeodeGameActivity
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith
import javax.inject.Inject

/**
 * The Pro gate as a free user meets it: a locked style opens the paywall, closing it changes
 * nothing, and buying Pro (against FakeBillingRepository, which debug builds bill through)
 * unlocks the style so the next tap goes straight through.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class PaywallJourneyTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    private val hilt = HiltAndroidRule(this)

    @Inject
    lateinit var billing: BillingRepository

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(hilt).around(Onboarded()).aroundApp(compose)

    private val stylesTitle = hasText("Every visual style, unlocked")

    @Before
    fun needsFakeBilling() {
        // -Pmuzviz.fakeBilling=false points debug at the real Play Store; nothing to fake then.
        assumeTrue(BuildConfig.USE_FAKE_BILLING)
    }

    /**
     * Silk styles are Pro: ten styles are free (FreeTier). A tap loads a style; a Pro one
     * plays on the visual while the paywall offers it. Silk is one of the family chips over the styles.
     */
    private fun tapLockedStyle() {
        compose.tap("Styles")
        compose.tap("Silk")
        compose.tap("Halvorsen Web")
    }

    private fun openVisualsStyles() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.awaitNode(hasContentDescription(LIVE_VISUAL))
    }

    @Test
    fun lockedStyleOpensThePaywallAndCloseDismissesIt() {
        openVisualsStyles()
        tapLockedStyle()
        compose.awaitNode(stylesTitle)
        compose.tap("Close")
        compose.awaitNoNode(stylesTitle)
    }

    /**
     * The fake store sells nothing until the tester code is entered, and the code is not in the repo:
     * CI passes it as the `testerCode` instrumentation argument (a secret). Without it this skips.
     */
    @Test
    fun buyingProUnlocksTheStyle() {
        val code = InstrumentationRegistry.getArguments().getString("testerCode")
        assumeTrue("needs -e testerCode", !code.isNullOrBlank())
        openVisualsStyles()
        tapLockedStyle()
        compose.awaitNode(stylesTitle)
        compose.awaitNode(hasText("Debug billing (fake)"))

        // The code grants Pro at once, as a purchase would.
        compose.onNode(hasText("Tester code")).setTextWithoutKeyboard(code!!)
        compose.tap("Unlock")
        compose.tap("Start creating")
        compose.awaitNoNode(stylesTitle)

        // Buying from the paywall the tap opened chooses that style: no second trip to the list.
        compose.awaitNode(hasText("Halvorsen Web"))
        assertThat(compose.onAllNodes(stylesTitle).fetchSemanticsNodes()).isEmpty()
    }

    /**
     * The whole life of a purchase on the screen, needing no tester code: the store reports it while the paywall is up,
     * and the tapped style is the user's; the store takes it back (a refund), and the same tap asks for Pro again.
     */
    @Test
    fun aPurchaseOpensTheStyleAndARefundLocksItAgain() {
        hilt.inject()
        val store = billing as FakeBillingRepository
        openVisualsStyles()
        tapLockedStyle()
        compose.awaitNode(stylesTitle)
        compose.runOnUiThread { store.setOwned(true) }
        compose.tap("Start creating")
        compose.awaitNoNode(stylesTitle)
        compose.tap("Halvorsen Web")
        assertWithMessage("an owner is offered Pro").that(compose.onAllNodes(stylesTitle).fetchSemanticsNodes()).isEmpty()

        compose.runOnUiThread { store.setOwned(false) }
        compose.tap("Halvorsen Web")
        compose.awaitNode(stylesTitle)
    }

    /**
     * Closing the paywall over a page with a text field (Settings' search) leaves the field alone. The window coming
     * back asked Compose for the focus, and under touch only a text field takes it: the keyboard opened by itself.
     * The view is asked whether text is being typed.
     */
    @Test
    fun closingThePaywallDoesNotOpenAField() {
        compose.awaitEmptyPlayer()
        compose.openSettings()
        compose.awaitNode(hasSetTextAction())
        compose.tap("Go Pro")
        compose.awaitNode(hasText("Restore purchase"))
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { !compose.activity.hasWindowFocus() }
        compose.tap("Close")
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { compose.activity.hasWindowFocus() }
        val typing = { compose.runOnUiThread { compose.activity.currentFocus?.onCheckIsTextEditor() == true } }
        val taken = runCatching { compose.waitUntil(STAYS_MS, typing) }.isSuccess
        assertWithMessage("a text field took the focus when the paywall closed").that(taken).isFalse()
    }

    private companion object {
        /** How long a field has to take the focus after the window is back. */
        const val STAYS_MS = 3_000L
    }
}
