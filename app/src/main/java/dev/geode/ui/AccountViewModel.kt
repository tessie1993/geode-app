package dev.geode.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import dev.geode.account.AccountRepository
import dev.geode.account.AccountUser
import dev.geode.account.SignInResult
import dev.geode.pro.BillingRepository
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

/** What the last account action ended in, worth a line under the row. */
enum class AccountNotice {
    NO_GOOGLE_ACCOUNT,
    NO_NETWORK,
    SIGN_IN_FAILED,
    DELETED,
    DELETE_FAILED,
}

data class AccountUiState(
    val user: AccountUser? = null,
    val busy: Boolean = false,
    val notice: AccountNotice? = null,
)

/** Settings' account row; while the app is open, also files a Pro purchase under whoever is signed in. */
@HiltViewModel
class AccountViewModel
    @Inject
    constructor(
        private val account: AccountRepository,
        billing: BillingRepository,
    ) : ViewModel() {
        /** Whether this build offers sign-in at all. */
        val available: Boolean = account.available

        private val action = MutableStateFlow(AccountUiState())

        val uiState: StateFlow<AccountUiState> =
            combine(account.userStream(), action) { user, current -> current.copy(user = user) }
                .stateIn(viewModelScope, SharingStarted.WhileSubscribed(STOP_TIMEOUT_MS), AccountUiState())

        init {
            if (available) {
                viewModelScope.launch {
                    combine(account.userStream(), billing.isProStream()) { user, isPro -> user != null && isPro }
                        .collect { if (it) account.linkPurchase() }
                }
            }
        }

        fun signIn() =
            run {
                when (account.signIn()) {
                    SignInResult.SIGNED_IN, SignInResult.CANCELLED -> null
                    SignInResult.NO_ACCOUNT -> AccountNotice.NO_GOOGLE_ACCOUNT
                    SignInResult.NETWORK -> AccountNotice.NO_NETWORK
                    SignInResult.FAILED -> AccountNotice.SIGN_IN_FAILED
                }
            }

        fun signOut() =
            run {
                account.signOut()
                null
            }

        fun deleteAccount() = run { if (account.deleteAccount()) AccountNotice.DELETED else AccountNotice.DELETE_FAILED }

        /** One action at a time; a tap while one runs is dropped. */
        private fun run(block: suspend () -> AccountNotice?) {
            if (action.value.busy) return
            action.value = AccountUiState(busy = true)
            viewModelScope.launch { action.value = AccountUiState(notice = block()) }
        }

        private companion object {
            const val STOP_TIMEOUT_MS = 5_000L
        }
    }
