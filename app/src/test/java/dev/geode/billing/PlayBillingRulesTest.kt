package dev.geode.billing

import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import dev.geode.pro.BillingError
import dev.geode.pro.PurchaseStatus
import dev.geode.pro.RestoreResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

/** The decisions [PlayBillingRepository] makes on Play's answers, apart from the client itself. */
@OptIn(ExperimentalCoroutinesApi::class)
class PlayBillingRulesTest {
    private val failed = PurchaseStatus.Failed(BillingError.UNKNOWN)

    private fun PurchaseStatus.afterUpdate(
        completed: Boolean = false,
        pending: Boolean = false,
        anyPro: Boolean = completed || pending,
    ) = after(completed, pending, anyPro, fullList = false)

    private fun PurchaseStatus.afterQuery(
        completed: Boolean = false,
        pending: Boolean = false,
    ) = after(completed, pending, anyPro = completed || pending, fullList = true)

    @Test
    fun `a purchase flow that ends with nothing to grant does not stay in progress`() {
        val open = PurchaseStatus.InProgress.afterUpdate()
        assertEquals("an OK result with no purchases waits for the query", PurchaseStatus.InProgress, open)
        assertEquals("and fails when Play lists no Pro", failed, open.settled(isPro = false))
        assertEquals("or completes when it does (a code redeemed in the sheet)", PurchaseStatus.Purchased, open.settled(isPro = true))
        assertEquals("a purchase that failed verification", failed, PurchaseStatus.InProgress.afterUpdate(anyPro = true))
        assertEquals("the same outside a flow", failed, PurchaseStatus.Idle.afterUpdate(anyPro = true))
    }

    @Test
    fun `settling leaves what the query already decided`() {
        assertEquals("already owned, payment pending", PurchaseStatus.Pending, PurchaseStatus.Pending.settled(isPro = false))
        assertEquals(PurchaseStatus.Purchased, PurchaseStatus.Purchased.settled(isPro = true))
        assertEquals(PurchaseStatus.Idle, PurchaseStatus.Idle.settled(isPro = true))
    }

    @Test
    fun `a completed purchase finishes the attempt it belongs to`() {
        assertEquals(PurchaseStatus.Purchased, PurchaseStatus.InProgress.afterUpdate(completed = true))
        assertEquals(PurchaseStatus.Purchased, PurchaseStatus.Pending.afterQuery(completed = true))
        assertEquals("a routine refresh of an owner says nothing", PurchaseStatus.Idle, PurchaseStatus.Idle.afterQuery(completed = true))
    }

    @Test
    fun `a pending payment waits, and a query that no longer lists it stops waiting`() {
        assertEquals(PurchaseStatus.Pending, PurchaseStatus.InProgress.afterUpdate(pending = true))
        assertEquals(PurchaseStatus.Pending, PurchaseStatus.Idle.afterQuery(pending = true))
        assertEquals(PurchaseStatus.Idle, PurchaseStatus.Pending.afterQuery())
    }

    @Test
    fun `a purchase query never ends an attempt whose sheet may still be up`() {
        assertEquals(PurchaseStatus.InProgress, PurchaseStatus.InProgress.afterQuery())
    }

    @Test
    fun `a restore never tells a buyer there is no purchase`() {
        assertEquals(RestoreResult.Restored, restoreResultFor(isPro = true, paid = true, pending = false))
        assertEquals(RestoreResult.PendingFound, restoreResultFor(isPro = false, paid = false, pending = true))
        val unverified = restoreResultFor(isPro = false, paid = true, pending = false)
        assertEquals("a paid purchase this build cannot verify", RestoreResult.Failed(BillingError.UNKNOWN), unverified)
        assertEquals(RestoreResult.NothingToRestore, restoreResultFor(isPro = false, paid = false, pending = false))
    }

    @Test
    fun `a service that drops during setup answers instead of leaving the caller waiting`() {
        val results = mutableListOf<Int>()
        setupListener(results::add).onBillingServiceDisconnected()
        assertEquals(listOf(BillingResponseCode.SERVICE_DISCONNECTED), results)
    }

    @Test
    fun `a service that never answers setup fails like a dropped one once the wait runs out`() =
        runTest {
            val setup = CompletableDeferred<Int>()
            val connected = async { awaitSetup(setup) }

            advanceTimeBy(CONNECT_TIMEOUT_MS - 1)
            runCurrent()
            assertFalse("still inside the wait", connected.isCompleted)

            advanceTimeBy(1)
            runCurrent()
            assertEquals(BillingResponseCode.SERVICE_DISCONNECTED, connected.await())
            assertEquals("worded as a failure the user can retry", BillingError.NETWORK, billingErrorFor(connected.await()))
            assertFalse("the attempt itself is left for the next caller", setup.isCancelled)

            setup.complete(BillingResponseCode.OK)
            assertEquals("which gets its late answer", BillingResponseCode.OK, awaitSetup(setup))
        }

    @Test
    fun `a setup that answers in time reports Play's own code without waiting`() =
        runTest {
            assertEquals(BillingResponseCode.OK, awaitSetup(CompletableDeferred(BillingResponseCode.OK)))
            assertEquals(
                BillingResponseCode.BILLING_UNAVAILABLE,
                awaitSetup(CompletableDeferred(BillingResponseCode.BILLING_UNAVAILABLE)),
            )
            assertEquals(0L, currentTime)
        }

    @Test
    fun `a failed acknowledgement is retried with a doubling wait, three tries in all`() {
        assertEquals(2_000L, acknowledgeRetryDelayMs(BillingResponseCode.SERVICE_UNAVAILABLE, tries = 1))
        assertEquals(4_000L, acknowledgeRetryDelayMs(BillingResponseCode.NETWORK_ERROR, tries = 2))
        assertNull("the third failure waits for the next refresh", acknowledgeRetryDelayMs(BillingResponseCode.ERROR, tries = 3))
        assertNull("a misuse is not retried", acknowledgeRetryDelayMs(BillingResponseCode.DEVELOPER_ERROR, tries = 1))
        assertNull("nor a purchase Play no longer lists", acknowledgeRetryDelayMs(BillingResponseCode.ITEM_NOT_OWNED, tries = 1))
    }

    @Test
    fun `response codes map to the paywall's wording`() {
        assertEquals(BillingError.BILLING_UNAVAILABLE, billingErrorFor(BillingResponseCode.BILLING_UNAVAILABLE))
        assertEquals(BillingError.NETWORK, billingErrorFor(BillingResponseCode.SERVICE_DISCONNECTED))
        assertEquals(BillingError.NETWORK, billingErrorFor(BillingResponseCode.NETWORK_ERROR))
        assertEquals(BillingError.PRODUCT_UNAVAILABLE, billingErrorFor(BillingResponseCode.ITEM_UNAVAILABLE))
        assertEquals("not a country restriction", BillingError.UNKNOWN, billingErrorFor(BillingResponseCode.DEVELOPER_ERROR))
        assertEquals(BillingError.UNKNOWN, billingErrorFor(BillingResponseCode.ERROR))
    }

    @Test
    fun `a payment declined for insufficient funds is worded as such`() {
        val declined = BillingClient.OnPurchasesUpdatedSubResponseCode.PAYMENT_DECLINED_DUE_TO_INSUFFICIENT_FUNDS
        val none = BillingClient.OnPurchasesUpdatedSubResponseCode.NO_APPLICABLE_SUB_RESPONSE_CODE
        assertEquals(BillingError.PAYMENT_DECLINED, billingErrorFor(BillingResponseCode.ERROR, declined))
        assertEquals("otherwise the response code decides", BillingError.NETWORK, billingErrorFor(BillingResponseCode.NETWORK_ERROR, none))
    }
}
