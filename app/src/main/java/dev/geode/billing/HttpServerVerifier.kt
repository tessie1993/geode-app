package dev.geode.billing

import dev.geode.BuildConfig
import dev.geode.RingLog
import dev.geode.pro.BillingRepository
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.IOException
import java.io.InputStream
import java.net.URI
import javax.net.ssl.HttpsURLConnection

/** What came back from one POST. */
class HttpReply(
    val status: Int,
    val body: String,
)

/** Carries one request to the backend; a seam so tests never touch the network. */
fun interface VerifyTransport {
    /** POSTs [json] to [url] and returns the reply, whatever its status; throws when none was read. */
    suspend fun post(
        url: String,
        json: String,
    ): HttpReply
}

/**
 * [ServerVerifier] over HTTPS, as backend/README.md's "Client contract" describes. Every failure
 * (no network, a timeout, an oversized or unexpected reply, a Keystore that will not sign) is
 * [ServerAnswer.NO_ANSWER]: nothing here throws into billing except cancellation.
 */
class HttpServerVerifier(
    private val url: String,
    private val packageName: String,
    private val installKey: InstallKey,
    private val transport: VerifyTransport,
    private val clock: WallClock,
    private val io: CoroutineDispatcher = Dispatchers.IO,
) : ServerVerifier {
    @Suppress("TooGenericExceptionCaught")
    override suspend fun check(purchaseToken: String): ServerAnswer {
        // The backend's own pattern; it also means the token needs no JSON escaping.
        if (!TOKEN.matches(purchaseToken)) return ServerAnswer.NO_ANSWER
        return try {
            withTimeoutOrNull(TOTAL_TIMEOUT_MS) { withContext(io) { ask(purchaseToken) } } ?: ServerAnswer.NO_ANSWER
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            RingLog.note(TAG, "no answer: ${e.javaClass.simpleName}")
            ServerAnswer.NO_ANSWER
        }
    }

    private suspend fun ask(purchaseToken: String): ServerAnswer {
        val first = transport.post(url, requestJson(purchaseToken, clock.nowMs()))
        // This device's clock is off: sign once more with the server's time.
        val serverTime = staleProofServerTime(first) ?: return ServerVerifier.answerOf(first.status, first.body)
        val second = transport.post(url, requestJson(purchaseToken, serverTime))
        return ServerVerifier.answerOf(second.status, second.body)
    }

    internal fun requestJson(
        purchaseToken: String,
        signedAtMs: Long,
    ): String {
        val proof = InstallProof.by(installKey, packageName, purchaseToken, signedAtMs)
        val install =
            proof?.let { ""","installKey":"${it.key}","installSignedAt":${it.signedAtMs},"installSignature":"${it.signature}"""" }
        return """{"packageName":"$packageName","productId":"${BillingRepository.PRO_PRODUCT_ID}",""" +
            """"purchaseToken":"$purchaseToken"${install.orEmpty()}}"""
    }

    companion object {
        private const val TAG = "ServerVerifier"
        private const val TOTAL_TIMEOUT_MS = 25_000L
        private const val HTTP_BAD_REQUEST = 400
        private val TOKEN = Regex("^[A-Za-z0-9._~=+/-]{16,2000}$")
        private val STALE = Regex(""""error"\s*:\s*"stale_install_proof"""")
        private val SERVER_TIME = Regex(""""serverTime"\s*:\s*(\d{1,16})(?!\d)""")

        /** The server's clock from a `stale_install_proof` refusal, or null for any other reply. */
        internal fun staleProofServerTime(reply: HttpReply): Long? {
            if (reply.status != HTTP_BAD_REQUEST || !STALE.containsMatchIn(reply.body)) return null
            return SERVER_TIME
                .find(reply.body)
                ?.groupValues
                ?.get(1)
                ?.toLongOrNull()
        }

        /**
         * The verifier for this build, or null, which sends nothing anywhere: without a
         * `VERIFY_URL` (the default), with one that is not HTTPS, and under fake billing.
         */
        fun forBuild(
            url: String = BuildConfig.VERIFY_URL,
            usesFake: Boolean = BillingBuild.usesFake,
            packageName: String = BuildConfig.APPLICATION_ID,
        ): ServerVerifier? =
            if (usesFake || !url.startsWith("https://")) {
                null
            } else {
                HttpServerVerifier(url, packageName, KeystoreInstallKey, HttpsVerifyTransport, WallClock.SYSTEM)
            }
    }
}

/** [VerifyTransport] on the platform's `HttpsURLConnection`; blocks, so call it off the main thread. */
object HttpsVerifyTransport : VerifyTransport {
    override suspend fun post(
        url: String,
        json: String,
    ): HttpReply = httpsExchange(url, "POST", json)
}

private const val HTTP_CONNECT_TIMEOUT_MS = 10_000
private const val HTTP_READ_TIMEOUT_MS = 10_000
private const val HTTP_ERRORS_FROM = 400

/** One request to the backend, with [json] as its body if there is one; blocks, and throws when no reply was read. */
internal suspend fun httpsExchange(
    url: String,
    method: String,
    json: String?,
    headers: Map<String, String> = emptyMap(),
): HttpReply {
    val connection = URI(url).toURL().openConnection() as? HttpsURLConnection ?: throw IOException("not https")
    return suspendCancellableCoroutine { waiting ->
        // Closing the socket is what ends a blocked connect or read.
        waiting.invokeOnCancellation { connection.disconnect() }
        waiting.resumeWith(runCatching { exchange(connection, method, json?.toByteArray(Charsets.UTF_8), headers) })
    }
}

private fun exchange(
    connection: HttpsURLConnection,
    method: String,
    body: ByteArray?,
    headers: Map<String, String>,
): HttpReply =
    try {
        connection.requestMethod = method
        connection.connectTimeout = HTTP_CONNECT_TIMEOUT_MS
        connection.readTimeout = HTTP_READ_TIMEOUT_MS
        connection.instanceFollowRedirects = false
        connection.useCaches = false
        connection.setRequestProperty("Accept", "application/json")
        // The platform's default names the device model and OS build.
        connection.setRequestProperty("User-Agent", "geode-verify")
        headers.forEach(connection::setRequestProperty)
        if (body != null) {
            connection.doOutput = true
            connection.setFixedLengthStreamingMode(body.size)
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use { it.write(body) }
        }
        val status = connection.responseCode
        val stream = if (status >= HTTP_ERRORS_FROM) connection.errorStream else connection.inputStream
        HttpReply(status, stream?.use(::readBounded).orEmpty())
    } finally {
        connection.disconnect()
    }

private const val MAX_REPLY_BYTES = 4096

/** [stream] as text; a reply longer than any the contract has is an error, not something to buffer. */
internal fun readBounded(
    stream: InputStream,
    maxBytes: Int = MAX_REPLY_BYTES,
): String {
    val bytes = stream.readNBytes(maxBytes + 1)
    if (bytes.size > maxBytes) throw IOException("reply too large")
    return String(bytes, Charsets.UTF_8)
}
