package dev.geode.billing

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** What the fake's next purchase does. The debug panel on the paywall switches between these. */
enum class FakePurchaseOutcome {
    SUCCEED,
    PENDING,
    CANCEL,
    FAIL_NETWORK,
    FAIL_UNAVAILABLE,
}

/**
 * The paywall's debug controls over a billing that is not Play. Only debug and sideload builds
 * compile an implementation; the release build has none, so the paywall shows no debug panel there.
 */
interface DebugBilling {
    val testerUnlocked: StateFlow<Boolean>
    val nextOutcome: MutableStateFlow<FakePurchaseOutcome>
    val hasPending: StateFlow<Boolean>

    fun completePending()

    fun unlockWithCode(code: String): Boolean

    fun setOwned(owned: Boolean)
}
