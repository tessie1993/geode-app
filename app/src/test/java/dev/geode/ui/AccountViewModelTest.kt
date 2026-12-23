package dev.geode.ui

import dev.geode.account.AccountRepository
import dev.geode.account.AccountUser
import dev.geode.account.NoAccountRepository
import dev.geode.account.SignInResult
import dev.geode.pro.BillingRepository
import dev.geode.pro.ProductLoad
import dev.geode.pro.PurchaseStatus
import dev.geode.pro.RestoreResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.UnconfinedTestDispatcher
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
class AccountViewModelTest {
    private val dispatcher = UnconfinedTestDispatcher()
    private val ann = AccountUser("uid-ann", "ann@example.com")

    @Before
    fun setUp() = Dispatchers.setMain(dispatcher)

    @After
    fun tearDown() = Dispatchers.resetMain()

    private class FakeAccount : AccountRepository {
        val user = MutableStateFlow<AccountUser?>(null)
        var onSignIn: suspend () -> SignInResult = { SignInResult.CANCELLED }
        var deletes = true
        var links = 0
        var signIns = 0

        override val available = true

        override fun userStream() = user

        override suspend fun signIn(): SignInResult {
            signIns++
            return onSignIn()
        }

        override suspend fun signOut() {
            user.value = null
        }

        override suspend fun deleteAccount(): Boolean {
            if (deletes) user.value = null
            return deletes
        }

        override suspend fun linkPurchase() {
            links++
        }
    }

    private class FakeBilling : BillingRepository {
        val isPro = MutableStateFlow(false)

        override fun isProStream() = isPro

        override fun getProductStream() = MutableStateFlow<ProductLoad>(ProductLoad.Loading)

        override fun getPurchaseStatusStream() = MutableStateFlow<PurchaseStatus>(PurchaseStatus.Idle)

        override suspend fun refresh() = Unit

        override suspend fun restorePurchases(): RestoreResult = RestoreResult.NothingToRestore

        override suspend fun launchPurchase() = Unit

        override fun clearPurchaseStatus() = Unit
    }

    private val account = FakeAccount()
    private val billing = FakeBilling()

    private fun TestScope.viewModel() =
        AccountViewModel(account, billing).also { vm -> backgroundScope.launch(dispatcher) { vm.uiState.collect {} } }

    @Test
    fun `a purchase is filed once there is both a user and Pro, in either order`() =
        runTest(dispatcher) {
            viewModel()
            account.user.value = ann
            assertEquals(0, account.links)
            billing.isPro.value = true
            assertEquals(1, account.links)
            account.user.value = null
            account.user.value = ann
            assertEquals(2, account.links)
        }

    @Test
    fun `cancelling the picker says nothing, a failure says why`() =
        runTest(dispatcher) {
            val vm = viewModel()
            vm.signIn()
            assertNull(vm.uiState.value.notice)
            account.onSignIn = { SignInResult.NETWORK }
            vm.signIn()
            assertEquals(AccountNotice.NO_NETWORK, vm.uiState.value.notice)
        }

    @Test
    fun `a second tap while signing in is dropped`() =
        runTest(dispatcher) {
            val vm = viewModel()
            val picker = CompletableDeferred<SignInResult>()
            account.onSignIn = { picker.await() }
            vm.signIn()
            vm.signIn()
            assertTrue(vm.uiState.value.busy)
            assertEquals(1, account.signIns)
            picker.complete(SignInResult.SIGNED_IN)
            assertFalse(vm.uiState.value.busy)
        }

    @Test
    fun `an account the server did not delete stays signed in and says so`() =
        runTest(dispatcher) {
            account.user.value = ann
            val vm = viewModel()
            account.deletes = false
            vm.deleteAccount()
            assertEquals(AccountUiState(user = ann, notice = AccountNotice.DELETE_FAILED), vm.uiState.value)
            account.deletes = true
            vm.deleteAccount()
            assertEquals(AccountUiState(notice = AccountNotice.DELETED), vm.uiState.value)
        }

    @Test
    fun `a build without sign-in offers none`() =
        runTest(dispatcher) {
            assertFalse(AccountViewModel(NoAccountRepository, billing).available)
        }
}
