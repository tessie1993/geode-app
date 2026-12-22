package dev.geode.account

import dev.geode.billing.HttpReply
import dev.geode.billing.SignedPurchase
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

/** The requests [AccountServer] makes and what it makes of the replies, over a transport that is a lambda. */
@OptIn(ExperimentalCoroutinesApi::class)
class AccountServerTest {
    private val token = "abcdefghijklmnop.AO-J1Oz_example-purchase-token_0123456789"
    private val sent = mutableListOf<Triple<String, String, String?>>()

    private fun TestScope.server(reply: suspend () -> HttpReply) =
        AccountServer(
            "com.beatrealms3d.app",
            { method, idToken, json ->
                sent += Triple(method, idToken, json)
                reply()
            },
            StandardTestDispatcher(testScheduler),
        )

    @Test
    fun `a link names the purchase and the user`() =
        runTest {
            assertTrue(server { HttpReply(200, """{"linked":true,"state":"purchased"}""") }.link("id", token))
            val json = """{"packageName":"com.beatrealms3d.app","productId":"beatrealms3d_pro","purchaseToken":"$token"}"""
            assertEquals(listOf(Triple("POST", "id", json)), sent)
        }

    @Test
    fun `a purchase that is another account's is not asked about again`() =
        runTest {
            assertTrue(server { HttpReply(409, """{"error":"linked_to_another_account"}""") }.link("id", token))
        }

    @Test
    fun `errors, no network and a server that never answers are tried another time`() =
        runTest {
            listOf(401, 429, 503).forEach { status -> assertFalse(server { HttpReply(status, "{}") }.link("id", token)) }
            assertFalse(server { throw IOException("offline") }.link("id", token))
            assertFalse(server { awaitCancellation() }.link("id", token))
        }

    @Test
    fun `a token that is not one Play makes is never sent`() =
        runTest {
            server { error("sent") }.link("id", "\"},{\"")
            assertEquals(0, sent.size)
        }

    @Test
    fun `an account counts as deleted only when the server says so`() =
        runTest {
            assertTrue(server { HttpReply(200, """{"deleted":true}""") }.delete("id"))
            assertEquals(Triple("DELETE", "id", null), sent.single())
            assertFalse(server { HttpReply(200, "<html>Welcome to the hotel</html>") }.delete("id"))
            assertFalse(server { HttpReply(503, """{"error":"unavailable"}""") }.delete("id"))
            assertFalse(server { throw IOException("offline") }.delete("id"))
        }

    @Test
    fun `the purchase token is read from what Play signed`() {
        assertEquals(token, SignedPurchase.purchaseTokenOf("""{"productId":"beatrealms3d_pro","purchaseToken":"$token"}"""))
        assertNull(SignedPurchase.purchaseTokenOf(""))
    }

    @Test
    fun `sign-in needs every setting and an https address`() {
        val config = AccountConfig("key", "1:2:android:3", "project", "web-client", "https://example.com/account")
        assertTrue(config.isComplete)
        assertFalse(config.copy(apiKey = "").isComplete)
        assertFalse(config.copy(webClientId = "").isComplete)
        assertFalse(config.copy(accountUrl = "http://example.com/account").isComplete)
    }
}
