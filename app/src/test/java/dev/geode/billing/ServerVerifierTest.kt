package dev.geode.billing

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The client half of backend/README.md's contract: what is sent, and what each answer may do. */
class ServerVerifierTest {
    private val pkg = "com.beatrealms3d.app"
    private val token = "abcdefghijklmnop.AO-J1Oz_token"
    private val installId = "0123456789abcdef0123456789abcdef"

    @Test
    fun `only a 200 that says refunded reads as a refund`() {
        val refunded = """{"entitled":false,"state":"refunded","acknowledged":true,"checkedAt":1}"""
        assertEquals(ServerAnswer.REFUNDED, ServerVerifier.answerOf(200, refunded))
        for (status in listOf(400, 401, 429, 500, 503)) {
            assertEquals("$status", ServerAnswer.NO_ANSWER, ServerVerifier.answerOf(status, refunded))
        }
    }

    @Test
    fun `the other answers grant or say nothing`() {
        val purchased = """{"entitled": true, "state": "purchased", "acknowledged": true, "checkedAt": 1796212800000}"""
        assertEquals(ServerAnswer.ENTITLED, ServerVerifier.answerOf(200, purchased))
        assertEquals(ServerAnswer.NOT_ENTITLED, ServerVerifier.answerOf(200, """{"entitled":false,"state":"pending"}"""))
        val overTheInstallCap = """{"entitled":false,"state":"purchased"}"""
        assertEquals(ServerAnswer.NOT_ENTITLED, ServerVerifier.answerOf(200, overTheInstallCap))
        assertEquals(ServerAnswer.NOT_ENTITLED, ServerVerifier.answerOf(200, """{"entitled":false,"state":"unknown"}"""))
        assertEquals(ServerAnswer.NO_ANSWER, ServerVerifier.answerOf(503, """{"error":"unavailable"}"""))
        assertEquals("a captive portal's page", ServerAnswer.NO_ANSWER, ServerVerifier.answerOf(200, "<html>Sign in</html>"))
        assertEquals(ServerAnswer.NO_ANSWER, ServerVerifier.answerOf(200, ""))
    }

    @Test
    fun `the request names the package, the product, the token and the install`() {
        assertEquals(
            """{"packageName":"$pkg","productId":"beatrealms3d_pro","purchaseToken":"$token","installId":"$installId"}""",
            ServerVerifier.requestBody(pkg, token, installId),
        )
    }

    @Test
    fun `a token or install id that could break out of the JSON is never sent`() {
        assertNull(ServerVerifier.requestBody(pkg, "$token\",\"productId\":\"x", installId))
        assertNull(ServerVerifier.requestBody(pkg, "short", installId))
        assertNull(ServerVerifier.requestBody(pkg, token, "not an id"))
    }

    @Test
    fun `a token is remembered by its hash`() {
        val hash = ServerVerifier.tokenHash(token)
        assertEquals(64, hash.length)
        assertEquals(hash, ServerVerifier.tokenHash(token))
        assertTrue(token !in hash)
    }
}
