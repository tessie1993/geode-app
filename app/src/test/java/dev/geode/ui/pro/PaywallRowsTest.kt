package dev.geode.ui.pro

import dev.geode.pro.PaywallTrigger
import dev.geode.pro.ProFeature
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The paywall lists everything Pro opens: a new [ProFeature] without a comparison row fails here. */
class PaywallRowsTest {
    @Test
    fun `every Pro feature has a row in the comparison`() {
        val listed = COMPARE_ROWS.flatMap { it.features }.toSet()
        ProFeature.entries.forEach { assertTrue("${it.name} has no paywall row", it in listed) }
    }

    @Test
    fun `the visual rests behind the full offer and plays on above a locked style's sheet`() {
        assertFalse("closed", PaywallUiState().coversVisual)
        assertTrue(PaywallUiState(trigger = PaywallTrigger.Settings).coversVisual)
        assertTrue(PaywallUiState(trigger = PaywallTrigger.Feature(ProFeature.AUTO_DIRECTOR)).coversVisual)
        assertFalse(PaywallUiState(trigger = PaywallTrigger.Feature(ProFeature.PREMIUM_STYLES, "silk_web")).coversVisual)
    }
}
