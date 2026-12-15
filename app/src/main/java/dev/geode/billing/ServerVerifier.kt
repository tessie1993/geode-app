package dev.geode.billing

import dev.geode.BuildConfig
import dev.geode.RingLog
import dev.geode.pro.BillingRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/** What the verification backend said about one purchase token (backend/README.md, "Client contract"). */
enum class ServerAnswer {
    /** `200` with `entitled: true`. */
    ENTITLED,

    /** `200` with `state: "refunded"`: the only answer that takes Pro away. */
    REFUNDED,

    /** `200` otherwise (pending, not this product, over the install cap): grants nothing, revokes nothing. */
    NOT_ENTITLED,

    /** Any error, a timeout, no network: says nothing, and the cached entitlement stands. */
    NO_ANSWER,
}

/**
 * The optional second opinion on a purchase Play handed over: the `verifyPurchase` function in
 * `backend/`, which asks Google Play's servers and so also learns of a refund that Play's list on
 * the device has not caught up with. Off unless the build names its URL
 * (`BuildConfig.VERIFY_PURCHASE_URL`); then it is the one request the app makes outside Cast.
 *
 * It cannot stop a modified copy of the app from ignoring every check made on the device,
 * this one included; nothing that runs on the user's phone can.
 */
fun interface ServerVerifier {
    suspend fun check(purchaseToken: String): ServerAnswer

    companion object {
        /** This build's verifier, or null when it names no HTTPS URL or bills against the fake. */
        fun forThisBuild(installId: () -> String): ServerVerifier? =
            BuildConfig.VERIFY_PURCHASE_URL
                .trim()
                .takeIf { it.startsWith("https://") && !BillingBuild.usesFake }
                ?.let { HttpServerVerifier(it, BuildConfig.APPLICATION_ID, installId) }

        /** How a purchase token is remembered ([CachedEntitlement.refundedToken]): never the token itself. */
        fun tokenHash(purchaseToken: String): String =
            MessageDigest
                .getInstance("SHA-256")
                .digest(purchaseToken.toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it) }

        private val STATE = Regex(""""state"\s*:\s*"([a-z]+)"""")
        private val ENTITLED = Regex(""""entitled"\s*:\s*true""")

        /** The contract's reading of an HTTP [status] and [body]. */
        fun answerOf(
            status: Int,
            body: String,
        ): ServerAnswer =
            when {
                status != HttpURLConnection.HTTP_OK -> ServerAnswer.NO_ANSWER
                STATE.find(body)?.groupValues?.get(1) == "refunded" -> ServerAnswer.REFUNDED
                ENTITLED.containsMatchIn(body) -> ServerAnswer.ENTITLED
                STATE.containsMatchIn(body) -> ServerAnswer.NOT_ENTITLED
                // A 200 that is not the contract's answer (a captive portal's page) says nothing.
                else -> ServerAnswer.NO_ANSWER
            }

        // The backend's own patterns (verify.ts); what passes them needs no JSON escaping.
        private val TOKEN = Regex("^[A-Za-z0-9._~=+/-]{16,2000}$")
        private val INSTALL_ID = Regex("^[A-Za-z0-9_-]{16,64}$")

        /** The request body, or null for a token or install id the backend would refuse anyway. */
        fun requestBody(
            packageName: String,
            purchaseToken: String,
            installId: String,
        ): String? {
            if (!TOKEN.matches(purchaseToken) || !INSTALL_ID.matches(installId)) return null
            return """{"packageName":"$packageName","productId":"${BillingRepository.PRO_PRODUCT_ID}",""" +
                """"purchaseToken":"$purchaseToken","installId":"$installId"}"""
        }
    }
}

private class HttpServerVerifier(
    private val url: String,
    private val packageName: String,
    private val installId: () -> String,
) : ServerVerifier {
    override suspend fun check(purchaseToken: String): ServerAnswer =
        withContext(Dispatchers.IO) {
            val body = ServerVerifier.requestBody(packageName, purchaseToken, installId()) ?: return@withContext ServerAnswer.NO_ANSWER
            runCatching { post(body) }
                .onFailure { RingLog.note(TAG, "verifyPurchase: ${it.javaClass.simpleName}") }
                .getOrDefault(ServerAnswer.NO_ANSWER)
        }

    private fun post(body: String): ServerAnswer {
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = TIMEOUT_MS
            connection.readTimeout = TIMEOUT_MS
            connection.instanceFollowRedirects = false
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            val status = connection.responseCode
            if (status != HttpURLConnection.HTTP_OK) {
                RingLog.note(TAG, "verifyPurchase: HTTP $status")
                return ServerAnswer.NO_ANSWER
            }
            val text = connection.inputStream.use { String(it.readNBytes(MAX_ANSWER_BYTES), Charsets.UTF_8) }
            return ServerVerifier.answerOf(status, text)
        } finally {
            connection.disconnect()
        }
    }

    private companion object {
        const val TAG = "ServerVerifier"
        const val TIMEOUT_MS = 10_000
        const val MAX_ANSWER_BYTES = 4096
    }
}
