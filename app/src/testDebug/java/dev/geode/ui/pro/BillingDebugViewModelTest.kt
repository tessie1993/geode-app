package dev.geode.ui.pro

import dev.geode.billing.FakeBillingRepository
import dev.geode.billing.FakePurchaseOutcome
import dev.geode.pro.BillingRepository
import dev.geode.pro.ProductLoad
import dev.geode.pro.PurchaseStatus
import dev.geode.pro.RestoreResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class BillingDebugViewModelTest {
    private val dispatcher = StandardTestDispatcher()

    @Before
    fun setUp() {
        Dispatchers.setMain(dispatcher)
    }

    @After
    fun tearDown() {
        Dispatchers.resetMain()
    }

    @Test
    fun `the panel drives fake billing`() =
        runTest(dispatcher) {
            val billing = FakeBillingRepository()
            val viewModel = BillingDebugViewModel(billing)
            backgroundScope.launch { viewModel.state.collect {} }
            advanceUntilIdle()
            assertFalse(viewModel.state.value!!.owned)

            viewModel.setOwned(true)
            advanceUntilIdle()
            assertTrue(viewModel.state.value!!.owned)

            viewModel.setOutcome(FakePurchaseOutcome.PENDING)
            advanceUntilIdle()
            assertEquals(FakePurchaseOutcome.PENDING, viewModel.state.value!!.nextOutcome)
        }

    @Test
    fun `no panel when the build bills against Play`() =
        runTest(dispatcher) {
            val viewModel = BillingDebugViewModel(PlayLike)
            backgroundScope.launch { viewModel.state.collect {} }
            advanceUntilIdle()
            assertNull(viewModel.state.value)
            assertFalse(viewModel.enterTesterCode("anything"))
        }

    private object PlayLike : BillingRepository {
        override fun isProStream(): Flow<Boolean> = flowOf(false)

        override fun getProductStream(): Flow<ProductLoad> = flowOf(ProductLoad.Loading)

        override fun getPurchaseStatusStream(): Flow<PurchaseStatus> = flowOf(PurchaseStatus.Idle)

        override suspend fun refresh() = Unit

        override suspend fun restorePurchases(): RestoreResult = RestoreResult.NothingToRestore

        override suspend fun launchPurchase() = Unit

        override fun clearPurchaseStatus() = Unit
    }
}
