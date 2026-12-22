package dev.geode.account

import android.content.Context
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.NoCredentialException
import com.google.android.gms.tasks.Task
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.google.android.libraries.identity.googleid.GoogleIdTokenParsingException
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseException
import com.google.firebase.FirebaseNetworkException
import com.google.firebase.FirebaseOptions
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseUser
import com.google.firebase.auth.GoogleAuthProvider
import dev.geode.RingLog
import dev.geode.billing.EntitlementStore
import dev.geode.billing.ForegroundActivityTracker
import dev.geode.billing.ServerVerifier
import dev.geode.billing.SignedPurchase
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * [AccountRepository] on Firebase Authentication, signing in with Google through Credential Manager.
 *
 * Firebase is started from [config] on first use and off the main thread, not by its own provider at
 * app start: the build has no google-services.json for that provider to find.
 */
class FirebaseAccountRepository(
    context: Context,
    private val config: AccountConfig,
    private val activities: ForegroundActivityTracker,
    private val entitlements: EntitlementStore,
    private val server: AccountServer,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) : AccountRepository {
    private val appContext = context.applicationContext
    private val credentials by lazy { CredentialManager.create(appContext) }
    private val linking = Mutex()

    /** As long as the process: a deletion the server has begun must reach the sign-out after its screen closes. */
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    /** The user and purchase the server last settled in this process, so each pair is asked about once. */
    private var linked: Pair<String, String>? = null

    private val auth: FirebaseAuth by lazy {
        val options =
            FirebaseOptions
                .Builder()
                .setApiKey(config.apiKey)
                .setApplicationId(config.appId)
                .setProjectId(config.projectId)
                .build()
        FirebaseAuth.getInstance(FirebaseApp.initializeApp(appContext, options))
    }

    override val available: Boolean = true

    override fun userStream(): Flow<AccountUser?> =
        callbackFlow {
            val listener = FirebaseAuth.AuthStateListener { trySend(it.currentUser?.toAccountUser()) }
            auth.addAuthStateListener(listener)
            awaitClose { auth.removeAuthStateListener(listener) }
        }.distinctUntilChanged().flowOn(io)

    override suspend fun signIn(): SignInResult {
        val activity = activities.current ?: return SignInResult.FAILED
        val option = GetSignInWithGoogleOption.Builder(config.webClientId).build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        return try {
            val credential = credentials.getCredential(activity, request).credential
            if (credential !is CustomCredential || credential.type != GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
                return SignInResult.FAILED
            }
            val idToken = GoogleIdTokenCredential.createFrom(credential.data).idToken
            withContext(io) { auth }.signInWithCredential(GoogleAuthProvider.getCredential(idToken, null)).awaitResult()
            SignInResult.SIGNED_IN
        } catch (ignored: GetCredentialCancellationException) {
            SignInResult.CANCELLED
        } catch (ignored: NoCredentialException) {
            SignInResult.NO_ACCOUNT
        } catch (e: GetCredentialException) {
            failed("sign-in", e, SignInResult.FAILED)
        } catch (e: GoogleIdTokenParsingException) {
            failed("sign-in", e, SignInResult.FAILED)
        } catch (e: FirebaseNetworkException) {
            failed("sign-in", e, SignInResult.NETWORK)
        } catch (e: FirebaseException) {
            failed("sign-in", e, SignInResult.FAILED)
        }
    }

    override suspend fun signOut() {
        withContext(io) { auth }.signOut()
        try {
            // So the next sign-in asks which account again.
            credentials.clearCredentialState(ClearCredentialStateRequest())
        } catch (e: ClearCredentialException) {
            RingLog.note(TAG, "clear credentials: ${e.javaClass.simpleName}")
        }
    }

    override suspend fun deleteAccount(): Boolean = scope.async { deleteThenSignOut() }.await()

    private suspend fun deleteThenSignOut(): Boolean {
        val user = withContext(io) { auth }.currentUser ?: return false
        val idToken = idTokenOf(user) ?: return false
        if (!server.delete(idToken)) return false
        // Someone else may have signed in while the server was answering.
        if (auth.currentUser?.uid == user.uid) signOut()
        return true
    }

    override suspend fun linkPurchase() =
        linking.withLock {
            val user = withContext(io) { auth }.currentUser ?: return@withLock
            val cached = withContext(io) { entitlements.load() }
            val purchaseToken = SignedPurchase.purchaseTokenOf(cached.purchaseJson)
            if (!cached.owned || purchaseToken == null) return@withLock
            val pair = user.uid to ServerVerifier.tokenHash(purchaseToken)
            if (pair == linked) return@withLock
            val idToken = idTokenOf(user) ?: return@withLock
            if (server.link(idToken, purchaseToken)) linked = pair
        }

    private suspend fun idTokenOf(user: FirebaseUser): String? =
        try {
            user.getIdToken(false).awaitResult().token
        } catch (e: FirebaseException) {
            failed("id token", e, null)
        }

    /** The kind of failure only: Google's and Firebase's messages can name the account. */
    private fun <T> failed(
        what: String,
        e: Exception,
        result: T,
    ): T {
        RingLog.note(TAG, "$what: ${e.javaClass.simpleName}")
        return result
    }

    private companion object {
        const val TAG = "Account"
    }
}

private fun FirebaseUser.toAccountUser() = AccountUser(uid, listOf(email, displayName).firstOrNull { !it.isNullOrBlank() }.orEmpty())

private suspend fun <T> Task<T>.awaitResult(): T =
    suspendCancellableCoroutine { waiting ->
        addOnCompleteListener { done ->
            val error = done.exception
            when {
                error != null -> waiting.resumeWithException(error)
                done.isCanceled -> waiting.cancel()
                else -> waiting.resume(done.result)
            }
        }
    }
