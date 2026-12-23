package dev.geode.account

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf

/** The signed-in user, as Settings shows them. */
data class AccountUser(
    val uid: String,
    /** The email address, or the name of an account that has none. */
    val label: String,
)

enum class SignInResult {
    SIGNED_IN,
    CANCELLED,

    /** The device has no Google account to sign in with. */
    NO_ACCOUNT,
    NETWORK,
    FAILED,
}

/**
 * The optional account. Nothing in the app needs one: Pro comes from Google Play with or without it,
 * and signing in only files the purchase under the user on the backend.
 */
interface AccountRepository {
    /** False in a build with no [AccountConfig]; the UI then shows nothing about accounts. */
    val available: Boolean

    /** The signed-in user, or null. */
    fun userStream(): Flow<AccountUser?>

    /** Opens Google's account picker over the resumed activity. */
    suspend fun signIn(): SignInResult

    suspend fun signOut()

    /** Deletes the account on the server, then signs out here. False when the server did not confirm it. */
    suspend fun deleteAccount(): Boolean

    /** Files this device's Pro purchase under the signed-in user; does nothing without both. */
    suspend fun linkPurchase()
}

/** Builds without an [AccountConfig]. */
object NoAccountRepository : AccountRepository {
    override val available: Boolean = false

    override fun userStream(): Flow<AccountUser?> = flowOf(null)

    override suspend fun signIn(): SignInResult = SignInResult.FAILED

    override suspend fun signOut() = Unit

    override suspend fun deleteAccount(): Boolean = false

    override suspend fun linkPurchase() = Unit
}
