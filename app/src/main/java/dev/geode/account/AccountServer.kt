package dev.geode.account

import dev.geode.RingLog
import dev.geode.billing.HttpReply
import dev.geode.billing.httpsExchange
import dev.geode.pro.BillingRepository
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** Carries one signed-in request to the backend; a seam so tests never touch the network. */
fun interface AccountTransport {
    /** Sends [method] with [json], if any, as the user [idToken] names; throws when no reply was read. */
    suspend fun send(
        method: String,
        idToken: String,
        json: String?,
    ): HttpReply
}

/** The `account` function (backend/README.md, "Account contract"). Throws nothing but cancellation. */
class AccountServer(
    private val packageName: String,
    private val transport: AccountTransport,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) {
    /** True when the server settled it, whichever way; false says ask again another time. */
    suspend fun link(
        idToken: String,
        purchaseToken: String,
    ): Boolean {
        // The backend's own pattern; it also means the token needs no JSON escaping.
        if (!TOKEN.matches(purchaseToken)) return true
        val json =
            """{"packageName":"$packageName","productId":"${BillingRepository.PRO_PRODUCT_ID}","purchaseToken":"$purchaseToken"}"""
        val status = send("POST", idToken, json)?.status
        return status == HTTP_OK || status == HTTP_CONFLICT
    }

    suspend fun delete(idToken: String): Boolean {
        val reply = send("DELETE", idToken, null) ?: return false
        // The body too: a captive portal also answers 200.
        return reply.status == HTTP_OK && DELETED.containsMatchIn(reply.body)
    }

    @Suppress("TooGenericExceptionCaught")
    private suspend fun send(
        method: String,
        idToken: String,
        json: String?,
    ): HttpReply? =
        try {
            withTimeoutOrNull(TOTAL_TIMEOUT_MS) { withContext(io) { transport.send(method, idToken, json) } }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            RingLog.note(TAG, "no answer: ${e.javaClass.simpleName}")
            null
        }

    companion object {
        private const val TAG = "AccountServer"
        private const val TOTAL_TIMEOUT_MS = 25_000L
        private const val HTTP_OK = 200

        /** The purchase is another account's; asking again changes nothing. */
        private const val HTTP_CONFLICT = 409
        private val TOKEN = Regex("^[A-Za-z0-9._~=+/-]{16,2000}$")
        private val DELETED = Regex(""""deleted"\s*:\s*true""")

        fun over(
            url: String,
            packageName: String,
        ): AccountServer =
            AccountServer(
                packageName,
                { method, idToken, json -> httpsExchange(url, method, json, mapOf("Authorization" to "Bearer $idToken")) },
            )
    }
}
