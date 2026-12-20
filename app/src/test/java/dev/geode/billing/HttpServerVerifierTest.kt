package dev.geode.billing

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.IOException
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.X509EncodedKeySpec
import java.util.Base64

/** The requests [HttpServerVerifier] makes and what it makes of the replies, over a transport that is a list. */
@OptIn(ExperimentalCoroutinesApi::class)
class HttpServerVerifierTest {
    private val url = "https://verify.example/verifyPurchase"
    private val pkg = "com.beatrealms3d.app"
    private val token = "abcdefghijklmnop.AO-J1Oz_example-purchase-token_0123456789"
    private val now = 1_796_212_800_000L
    private val entitled = HttpReply(200, """{"entitled":true,"state":"purchased","acknowledged":true,"checkedAt":1}""")
    private val refunded = HttpReply(200, """{"entitled":false,"state":"refunded","acknowledged":true,"checkedAt":1}""")

    /** An install key held in software, as the Keystore one would answer. */
    private class SoftwareKey : InstallKey {
        private val pair = KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec("secp256r1")) }.generateKeyPair()
        var signs = true

        override fun publicKey(): ByteArray = pair.public.encoded

        override fun sign(message: ByteArray): ByteArray? {
            if (!signs) return null
            val signature = Signature.getInstance("SHA256withECDSA")
            signature.initSign(pair.private)
            signature.update(message)
            return signature.sign()
        }
    }

    private object NoKey : InstallKey {
        override fun publicKey(): ByteArray? = null

        override fun sign(message: ByteArray): ByteArray? = error("no key to sign with")
    }

    private class Transport(
        vararg replies: Any,
    ) : VerifyTransport {
        private val replies = ArrayDeque(replies.toList())
        val sent = mutableListOf<Pair<String, String>>()

        override suspend fun post(
            url: String,
            json: String,
        ): HttpReply {
            sent += url to json
            return when (val next = replies.removeFirst()) {
                is HttpReply -> next
                is Throwable -> throw next
                else -> awaitCancellation()
            }
        }
    }

    private fun TestScope.verifier(
        transport: VerifyTransport,
        key: InstallKey = NoKey,
    ) = HttpServerVerifier(url, pkg, key, transport, { now }, StandardTestDispatcher(testScheduler))

    private fun field(
        json: String,
        name: String,
    ): String? = Regex(""""$name":"?([^",}]*)"?""").find(json)?.groupValues?.get(1)

    /** The backend's `provenInstallKey` and `BASE64_PATTERN`, on the request [json]. */
    private fun proves(
        json: String,
        signedFor: String = token,
    ): Boolean {
        val base64 = Regex("^[A-Za-z0-9+/]{16,256}={0,2}$")
        val key = field(json, "installKey") ?: return false
        val signature = field(json, "installSignature") ?: return false
        val signedAt = field(json, "installSignedAt") ?: return false
        if (!base64.matches(key) || !base64.matches(signature)) return false
        val public = KeyFactory.getInstance("EC").generatePublic(X509EncodedKeySpec(Base64.getDecoder().decode(key))) as ECPublicKey
        if (public.params.order.bitLength() != 256) return false
        return Signature.getInstance("SHA256withECDSA").run {
            initVerify(public)
            update("install-proof-v1\n$pkg\n$signedFor\n$signedAt".toByteArray())
            verify(Base64.getDecoder().decode(signature))
        }
    }

    @Test
    fun `a request without a key is the three fields the backend requires`() =
        runTest {
            val transport = Transport(entitled)
            assertEquals(ServerAnswer.ENTITLED, verifier(transport).check(token))
            val expected = """{"packageName":"$pkg","productId":"beatrealms3d_pro","purchaseToken":"$token"}"""
            assertEquals(listOf(url to expected), transport.sent)
        }

    @Test
    fun `a request with a key carries a proof the backend's check accepts`() =
        runTest {
            val transport = Transport(entitled)
            val key = SoftwareKey()
            verifier(transport, key).check(token)
            val json = transport.sent.single().second
            val start = """{"packageName":"$pkg","productId":"beatrealms3d_pro","purchaseToken":"$token","installKey":""""
            assertTrue(json, json.startsWith(start))
            assertEquals(Base64.getEncoder().encodeToString(key.publicKey()), field(json, "installKey"))
            assertEquals("a JSON number, as Number.isSafeInteger wants", now.toString(), field(json, "installSignedAt"))
            assertTrue(""""installSignedAt":$now,""" in json)
            assertTrue(proves(json))
            assertFalse("the signature names the purchase", proves(json, signedFor = token + "x"))
            assertTrue("within the backend's 4 KB", json.toByteArray().size < 4096)
        }

    @Test
    fun `a key that cannot sign sends the request without a proof`() =
        runTest {
            val transport = Transport(entitled)
            verifier(transport, SoftwareKey().apply { signs = false }).check(token)
            assertFalse("install" in transport.sent.single().second)
        }

    @Test
    fun `the proof recorded for the backend's test is one this code's message verifies`() {
        assertTrue(proves(BACKEND_FIXTURE))
        val message = InstallProof.message(pkg, token, field(BACKEND_FIXTURE, "installSignedAt")!!.toLong())
        assertEquals("install-proof-v1\n$pkg\n$token\n$now", String(message))
    }

    @Test
    fun `only a 200 that says refunded reads as a refund`() =
        runTest {
            assertEquals(ServerAnswer.REFUNDED, verifier(Transport(refunded)).check(token))
            for (status in listOf(301, 400, 401, 429, 500, 503)) {
                assertEquals("$status", ServerAnswer.NO_ANSWER, verifier(Transport(HttpReply(status, refunded.body))).check(token))
            }
        }

    @Test
    fun `a failed exchange is no answer and never an exception`() =
        runTest {
            val failures = listOf(IOException("unreachable"), SecurityException("no INTERNET"), IllegalStateException("anything"))
            for (failure in failures) {
                assertEquals("$failure", ServerAnswer.NO_ANSWER, verifier(Transport(failure)).check(token))
            }
            assertEquals("a key that throws", ServerAnswer.NO_ANSWER, verifier(Transport(entitled), throwingKey).check(token))
        }

    private val throwingKey =
        object : InstallKey {
            override fun publicKey(): ByteArray = error("keystore")

            override fun sign(message: ByteArray): ByteArray = error("keystore")
        }

    @Test
    fun `a backend that never replies is given up on`() =
        runTest {
            val transport = Transport(Unit)
            assertEquals(ServerAnswer.NO_ANSWER, verifier(transport).check(token))
            assertEquals(25_000L, currentTime)
            assertEquals(1, transport.sent.size)
        }

    @Test
    fun `cancelling the caller cancels the request`() =
        runTest {
            val transport = Transport(Unit)
            val asking = async { verifier(transport).check(token) }
            runCurrent()
            assertEquals(1, transport.sent.size)
            asking.cancelAndJoin()
            assertThrows(CancellationException::class.java) { asking.getCompleted() }
        }

    @Test
    fun `a token the backend would refuse is not sent`() =
        runTest {
            val transport = Transport()
            for (bad in listOf("short", "quote\"in-a-purchase-token", "x".repeat(2001))) {
                assertEquals(ServerAnswer.NO_ANSWER, verifier(transport).check(bad))
            }
            assertTrue(transport.sent.isEmpty())
        }

    @Test
    fun `a stale proof is signed again once, with the server's time`() =
        runTest {
            val serverTime = now + 3_600_000
            val stale = HttpReply(400, """{"error":"stale_install_proof","serverTime":$serverTime}""")
            val transport = Transport(stale, refunded)
            assertEquals(ServerAnswer.REFUNDED, verifier(transport, SoftwareKey()).check(token))
            assertEquals(2, transport.sent.size)
            val again = transport.sent[1].second
            assertEquals(serverTime.toString(), field(again, "installSignedAt"))
            assertTrue(proves(again))

            val stillStale = Transport(stale, stale)
            assertEquals(ServerAnswer.NO_ANSWER, verifier(stillStale, SoftwareKey()).check(token))
            assertEquals("once, not until it works", 2, stillStale.sent.size)
        }

    @Test
    fun `only the backend's own refusal is a stale proof`() {
        assertEquals(5L, HttpServerVerifier.staleProofServerTime(HttpReply(400, """{"error": "stale_install_proof", "serverTime": 5}""")))
        assertNull(HttpServerVerifier.staleProofServerTime(HttpReply(400, """{"error":"invalid_request"}""")))
        assertNull(HttpServerVerifier.staleProofServerTime(HttpReply(200, """{"error":"stale_install_proof","serverTime":5}""")))
        assertNull(HttpServerVerifier.staleProofServerTime(HttpReply(400, """{"error":"stale_install_proof"}""")))
        val absurd = """{"error":"stale_install_proof","serverTime":12345678901234567}"""
        assertNull(HttpServerVerifier.staleProofServerTime(HttpReply(400, absurd)))
    }

    @Test
    fun `no verifier is wired without an https URL or under fake billing`() {
        assertNull("the default build", HttpServerVerifier.forBuild(url = "", usesFake = false))
        assertNull("cleartext", HttpServerVerifier.forBuild(url = "http://verify.example/verifyPurchase", usesFake = false))
        assertNull(HttpServerVerifier.forBuild(url = url, usesFake = true))
        assertNotNull(HttpServerVerifier.forBuild(url = url, usesFake = false))
    }

    @Test
    fun `the transport refuses a URL that is not https before connecting`() =
        runTest {
            val refused = runCatching { HttpsVerifyTransport.post("http://127.0.0.1:9/verify", "{}") }.exceptionOrNull()
            assertEquals("not https", (refused as IOException).message)
        }

    @Test
    fun `a reply is read up to its bound and no further`() {
        assertEquals("{}", readBounded(ByteArrayInputStream("{}".toByteArray())))
        assertEquals("x".repeat(8), readBounded(ByteArrayInputStream(ByteArray(8) { 'x'.code.toByte() }), maxBytes = 8))
        assertThrows(IOException::class.java) { readBounded(ByteArrayInputStream(ByteArray(9)), maxBytes = 8) }
    }

    private companion object {
        /** A request this code built; backend/functions/test/verify.test.ts sends the same text to the function. */
        const val BACKEND_FIXTURE =
            """{"packageName":"com.beatrealms3d.app","productId":"beatrealms3d_pro",""" +
                """"purchaseToken":"abcdefghijklmnop.AO-J1Oz_example-purchase-token_0123456789",""" +
                """"installKey":"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE8a1vn9506lTB/kopFihiHjJ2W965qDROnOTeZJg+PTkEb/UmL2yo1RkpMXtt""" +
                """N0YcNM3RJvAev29ltFylalLV7w==",""" +
                """"installSignedAt":1796212800000,""" +
                """"installSignature":"MEUCIQCkqEPtYZNWJw3V1UJiM9GjGpozWYyOoHnkIYVHfc9PEgIgSLyzSLKme/hdkRHuLNpRDHJqfZoZUM7tb/a43h0SFoI="}"""
    }
}
