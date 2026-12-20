package dev.geode.billing

import dev.geode.pro.BillingRepository
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The offline model for Pro: a purchase whose signature verified stays owned with no expiry, the
 * cache is re-verified against the licence key on every read, and only a successful purchase query
 * from Play that no longer lists Pro as purchased takes it away.
 */
class CachedEntitlementTest {
    private val purchase = SignedPurchase(json = """{"productId":"${BillingRepository.PRO_PRODUCT_ID}"}""", signature = "sig")

    /** Stands in for [PurchaseVerifier] with a key configured: only [purchase] verifies. */
    private val keyed: (String, String) -> Boolean = { json, sig -> json == purchase.json && sig == purchase.signature }

    /** [PurchaseVerifier] in a fake-billing build (`allowUnsigned`) passes everything. */
    private val keyless: (String, String) -> Boolean = { _, _ -> true }

    private val owned = CachedEntitlement(owned = true, verifiedAtMs = 1_000L, purchase.json, purchase.signature)

    @Test
    fun `a verified purchase vouches for Pro with no expiry`() {
        assertTrue(owned.vouchesForPro(keyed))
        assertTrue("however long ago Play confirmed it", owned.copy(verifiedAtMs = 0L).vouchesForPro(keyed))
    }

    @Test
    fun `the cache is re-verified on read, so a tampered or forged one does not vouch`() {
        assertFalse(owned.copy(signature = "forged").vouchesForPro(keyed))
        assertFalse(owned.copy(purchaseJson = """{"productId":"other"}""").vouchesForPro(keyed))
        assertFalse(CachedEntitlement.NONE.vouchesForPro(keyless))
        assertFalse(owned.copy(owned = false).vouchesForPro(keyed))
    }

    @Test
    fun `in a fake-billing build the cache is trusted, as the live check is`() {
        assertTrue(CachedEntitlement(owned = true, verifiedAtMs = 0L).vouchesForPro(keyless))
    }

    @Test
    fun `owned without the signed purchase is not Pro, however recent its date`() {
        assertFalse(CachedEntitlement(owned = true, verifiedAtMs = 10_000L).vouchesForPro(keyed))
        assertFalse(CachedEntitlement(owned = true, verifiedAtMs = 10_000L, signature = purchase.signature).vouchesForPro(keyed))
    }

    @Test
    fun `a date in the future does not make an unsigned cache Pro`() {
        assertFalse(CachedEntitlement(owned = true, verifiedAtMs = Long.MAX_VALUE).vouchesForPro(keyed))
    }

    @Test
    fun `no answer from Play never revokes`() {
        assertSame(owned, owned.after(PlayAnswer.NoAnswer, 99_000L))
        val legacy = CachedEntitlement(owned = true, verifiedAtMs = 10_000L)
        assertSame(legacy, legacy.after(PlayAnswer.NoAnswer, 99_000L))
    }

    @Test
    fun `a purchase-flow update without Pro never revokes`() {
        assertSame(owned, owned.after(PlayAnswer.Update(genuine = null), 99_000L))
    }

    @Test
    fun `one full list without the purchase starts the wait, one a day later revokes`() {
        val grace = CachedEntitlement.REVOKE_GRACE_MS
        val first = owned.after(PlayAnswer.FullList(genuine = null), 99_000L)
        assertTrue("Play's empty cache is not a refund", first.vouchesForPro(keyed))
        assertEquals(99_000L, first.missingSinceMs)

        val waiting = first.after(PlayAnswer.FullList(genuine = null), 99_000L + grace - 1)
        assertTrue(waiting.vouchesForPro(keyed))
        assertEquals("the mark stays where the first list put it", 99_000L, waiting.missingSinceMs)
        assertSame("errors do not run the wait out", first, first.after(PlayAnswer.NoAnswer, 99_000L + grace * 2))

        val after = first.after(PlayAnswer.FullList(genuine = null), 99_000L + grace)
        assertFalse(after.owned)
        assertEquals(99_000L + grace, after.verifiedAtMs)
        assertFalse(after.vouchesForPro(keyless))
    }

    @Test
    fun `the purchase turning up again ends the wait`() {
        val grace = CachedEntitlement.REVOKE_GRACE_MS
        val missing = owned.after(PlayAnswer.FullList(genuine = null), 99_000L)
        val back = missing.after(PlayAnswer.FullList(purchase), 100_000L)
        assertEquals(0L, back.missingSinceMs)
        val again = back.after(PlayAnswer.FullList(genuine = null), 100_000L + grace * 2)
        assertTrue("a later gap waits afresh", again.vouchesForPro(keyed))
    }

    @Test
    fun `a clock moved back does not start the wait again`() {
        val grace = CachedEntitlement.REVOKE_GRACE_MS
        val start = 10 * grace
        var cache = owned.after(PlayAnswer.FullList(genuine = null), start)
        // Most of the day goes by, then the clock is set back to before the first list, again and again.
        cache = cache.after(PlayAnswer.FullList(genuine = null), start + grace - 1_000L)
        repeat(3) {
            cache = cache.after(PlayAnswer.FullList(genuine = null), start - grace)
            assertTrue("the time already waited is not undone, nor is Pro taken early", cache.vouchesForPro(keyed))
            cache = cache.after(PlayAnswer.FullList(genuine = null), start - grace + 400L)
        }
        assertFalse("the last of the day, by a clock that ran, ends it", cache.owned)
    }

    @Test
    fun `a rolled back clock held still buys nothing either`() {
        val grace = CachedEntitlement.REVOKE_GRACE_MS
        val first = owned.after(PlayAnswer.FullList(genuine = null), 5 * grace)
        val back = first.after(PlayAnswer.FullList(genuine = null), 2 * grace)
        assertTrue(back.vouchesForPro(keyed))
        assertFalse(back.after(PlayAnswer.FullList(genuine = null), 3 * grace).owned)
        assertFalse(CachedEntitlement.NONE.after(PlayAnswer.FullList(genuine = null), 5L).owned)
    }

    @Test
    fun `only a refund from the backend takes Pro away, and that purchase grants nothing after`() {
        val token = "token-of-the-refunded-purchase"
        val bought = owned.copy(purchaseJson = """{"productId":"${BillingRepository.PRO_PRODUCT_ID}","purchaseToken":"$token"}""")
        for (answer in listOf(ServerAnswer.NO_ANSWER, ServerAnswer.NOT_ENTITLED, ServerAnswer.ENTITLED)) {
            assertSame("$answer", bought, bought.after(answer, token, 9_000L))
        }
        val refunded = bought.after(ServerAnswer.REFUNDED, token, 9_000L)
        assertFalse(refunded.owned)
        assertTrue(refunded.refuses(token))
        assertFalse(refunded.refuses("another-purchase-token"))
        assertFalse("the token itself is not kept", token in refunded.refundedToken)

        val stillListed = refunded.after(PlayAnswer.FullList(genuine = null), 10_000L)
        assertTrue("Play's lists do not forget it", stillListed.refuses(token))
        assertFalse("the backend taking it back does", refunded.after(ServerAnswer.ENTITLED, token, 11_000L).refuses(token))
    }

    @Test
    fun `a refund of an earlier purchase leaves Pro bought again`() {
        val refunded = owned.after(ServerAnswer.REFUNDED, "the-first-purchase-token", 9_000L)
        assertTrue(refunded.vouchesForPro(keyed))
        assertTrue(refunded.refuses("the-first-purchase-token"))
    }

    @Test
    fun `what Play signed must be a completed Pro purchase`() {
        val pro = BillingRepository.PRO_PRODUCT_ID
        val signedAnything: (String, String) -> Boolean = { _, _ -> true }
        val real =
            """{"orderId":"GPA.1","packageName":"com.beatrealms3d.app","productId":"$pro","purchaseTime":1,""" +
                """"purchaseState":0,"purchaseToken":"t","quantity":1,"acknowledged":true}"""
        assertTrue(owned.copy(purchaseJson = real).vouchesForPro(signedAnything))
        val pending = real.replace("\"purchaseState\":0", "\"purchaseState\": 4")
        assertFalse("a pending payment is signed too", owned.copy(purchaseJson = pending).vouchesForPro(signedAnything))
        val other = real.replace(pro, "tip_jar")
        assertFalse("so is any other product", owned.copy(purchaseJson = other).vouchesForPro(signedAnything))

        assertTrue(SignedPurchase.isCompletedPro("""{"productIds":["tip_jar","$pro"],"purchaseState":0}"""))
        assertFalse(SignedPurchase.isCompletedPro("""{"productIds":["tip_jar"]}"""))
        val unnamed = real.replace(""""productId":"$pro",""", "")
        assertFalse("a signed purchase that names no product is not Pro", owned.copy(purchaseJson = unnamed).vouchesForPro(signedAnything))
        assertFalse(SignedPurchase.isCompletedPro("""{"purchaseState":0}"""))
        assertTrue("the fake's unsigned cache has no JSON", SignedPurchase.isCompletedPro(""))
        assertFalse(
            "a value that spells the field does not pass for it",
            SignedPurchase.isCompletedPro("""{"purchaseToken":"\"productId\":\"$pro\"","productId":"tip_jar"}"""),
        )
    }

    @Test
    fun `a genuine purchase is stored with its signature, so it can be re-verified offline`() {
        val fromList = CachedEntitlement.NONE.after(PlayAnswer.FullList(purchase), 5_000L)
        assertEquals(CachedEntitlement(owned = true, verifiedAtMs = 5_000L, purchase.json, purchase.signature), fromList)
        assertTrue(fromList.vouchesForPro(keyed))

        val legacy = CachedEntitlement(owned = true, verifiedAtMs = 10_000L)
        assertFalse(legacy.vouchesForPro(keyed))
        val upgraded = legacy.after(PlayAnswer.Update(purchase), 20_000L)
        assertTrue("Play's answer brings the purchase the old cache lacked", upgraded.vouchesForPro(keyed))
    }
}
