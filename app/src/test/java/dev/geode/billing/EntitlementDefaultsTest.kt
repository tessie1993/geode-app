package dev.geode.billing

import dev.geode.data.prefs.RecordingPrefs
import dev.geode.pro.BillingRepository
import dev.geode.pro.FreeTier
import dev.geode.pro.TrialState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.security.KeyPairGenerator
import java.util.Base64

/**
 * What the stores answer from a prefs file that is empty, partly written or written by hand: never
 * Pro, and never a running trial. The one deliberate exception is the fake-billing build, which
 * trusts an unsigned cache, though only one this installation sealed.
 */
class EntitlementDefaultsTest {
    private val pkg = "com.beatrealms3d.app"
    private val file = RecordingPrefs()
    private val entitlements = PrefsEntitlementStore(file.prefs, InstallBinding { "sealed-here:$it" })
    private val trial = PrefsTrialStore(file.prefs)

    private val noKey = PurchaseVerifier("", pkg)
    private val pair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
    private val keyed = PurchaseVerifier(Base64.getEncoder().encodeToString(pair.public.encoded), pkg)
    private val fakeBuild = PurchaseVerifier("", pkg, allowUnsigned = true)

    private fun trialState(nowMs: Long): TrialState = TrialState.at(trial.startedAtMs(), trial.endNoticeShown(), nowMs, trial.lastSeenMs())

    @Test
    fun `an empty file is neither Pro nor a running trial`() {
        assertEquals(CachedEntitlement.NONE, entitlements.load())
        assertFalse(entitlements.load().vouchesForPro(noKey::isGenuine))
        assertFalse(entitlements.load().vouchesForPro(keyed::isGenuine))
        assertFalse("not even where unsigned caches are trusted", entitlements.load().vouchesForPro(fakeBuild::isGenuine))

        assertNull(trial.startedAtMs())
        assertEquals(TrialState.Available, trialState(nowMs = NOW))
    }

    @Test
    fun `the owned flag written by hand is Pro in no build`() {
        file.values["pro_owned"] = true
        file.values["pro_verified_at"] = Long.MAX_VALUE
        assertFalse(entitlements.load().owned)
        assertFalse(entitlements.load().vouchesForPro(noKey::isGenuine))
        assertFalse(entitlements.load().vouchesForPro(keyed::isGenuine))
        assertFalse("the fake-billing build trusts an unsigned cache, not an unsealed one", entitlements.load().vouchesForPro(fakeBuild::isGenuine))
    }

    @Test
    fun `an unsigned cache the fake-billing build saved itself is Pro there and nowhere else`() {
        entitlements.save(CachedEntitlement(owned = true, verifiedAtMs = NOW))
        assertTrue(entitlements.load().vouchesForPro(fakeBuild::isGenuine))
        assertFalse(entitlements.load().vouchesForPro(noKey::isGenuine))
        assertFalse(entitlements.load().vouchesForPro(keyed::isGenuine))
    }

    @Test
    fun `a purchase that lost its signature, or was never signed by Play, is not Pro`() {
        val json = """{"packageName":"$pkg","productId":"${BillingRepository.PRO_PRODUCT_ID}","purchaseState":0}"""
        entitlements.save(CachedEntitlement(owned = true, verifiedAtMs = NOW, purchaseJson = json))
        assertFalse(entitlements.load().vouchesForPro(keyed::isGenuine))
        assertFalse(entitlements.load().vouchesForPro(noKey::isGenuine))

        entitlements.save(CachedEntitlement(owned = true, verifiedAtMs = NOW, purchaseJson = json, signature = "not-play's"))
        assertFalse(entitlements.load().vouchesForPro(keyed::isGenuine))
        assertFalse("no key refuses everything, it does not skip the check", entitlements.load().vouchesForPro(noKey::isGenuine))
    }

    @Test
    fun `a start time that cannot be one never reads as a running trial`() {
        for (start in listOf(0L, -1L, Long.MIN_VALUE)) {
            file.values[PrefsTrialStore.KEY_STARTED_AT] = start
            assertNull("$start", trial.startedAtMs())
            assertEquals("$start", TrialState.Available, trialState(nowMs = NOW))
        }
        file.values[PrefsTrialStore.KEY_STARTED_AT] = NOW + 1
        assertEquals("a start in the future", TrialState.Ended(endNoticeShown = false), trialState(nowMs = NOW))
        file.values[PrefsTrialStore.KEY_STARTED_AT] = Long.MAX_VALUE
        assertEquals("one whose end overflows", TrialState.Ended(endNoticeShown = false), trialState(nowMs = NOW))
    }

    @Test
    fun `a trial whose clock mark is missing still ends on the hour`() {
        file.values[PrefsTrialStore.KEY_STARTED_AT] = NOW
        assertEquals(0L, trial.lastSeenMs())
        assertEquals(TrialState.Active(NOW + FreeTier.TRIAL_DURATION_MS), trialState(nowMs = NOW))
        assertEquals(TrialState.Ended(endNoticeShown = false), trialState(nowMs = NOW + FreeTier.TRIAL_DURATION_MS))
        assertEquals("a clock before the start", TrialState.Ended(endNoticeShown = false), trialState(nowMs = NOW - 1))
    }

    private companion object {
        const val NOW = 1_700_000_000_000L
    }
}
