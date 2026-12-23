package dev.geode.billing

import dev.geode.data.prefs.RecordingPrefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread

/** The seal is made at process start, off the main thread; a first read that meets it there shares it. */
class SealWarmUpTest {
    private val file = RecordingPrefs()
    private val made = AtomicInteger()
    private val owned = CachedEntitlement(owned = true, verifiedAtMs = 1_000L, purchaseJson = "{}", signature = "sig")

    private fun keystore() =
        SharedSeal {
            made.incrementAndGet()
            "here:$it"
        }

    @Test
    fun `after the warm-up the first read makes no seal of its own`() {
        PrefsEntitlementStore(file.prefs, keystore()).save(owned)
        made.set(0)
        file.written.clear()

        val nextProcess = keystore()
        PrefsEntitlementStore(file.prefs, nextProcess).warmSeal()
        assertEquals(1, made.get())
        assertTrue("it settles nothing", file.written.isEmpty())
        assertTrue(PrefsEntitlementStore(file.prefs, nextProcess).load().owned)
        assertEquals(1, made.get())
    }

    @Test
    fun `an install without a purchase asks the Keystore nothing`() {
        PrefsEntitlementStore(file.prefs, keystore()).warmSeal()
        assertEquals(0, made.get())
    }

    @Test
    fun `a first read during the warm-up waits for its seal instead of making a second`() {
        val sealing = CountDownLatch(1)
        val finish = CountDownLatch(1)
        val slow =
            SharedSeal {
                made.incrementAndGet()
                sealing.countDown()
                finish.await(WAIT_S, TimeUnit.SECONDS)
                "here:$it"
            }
        val warmUp = thread { slow.seal("p") }
        assertTrue(sealing.await(WAIT_S, TimeUnit.SECONDS))
        val read = FutureTask { slow.seal("p") }
        val reader = thread { read.run() }
        // Until the reader is held up by the warm-up, or (the bug) asked for a seal of its own.
        while (reader.isAlive && reader.state != Thread.State.BLOCKED && made.get() == 1) Thread.yield()
        finish.countDown()
        assertEquals("here:p", read.get(WAIT_S, TimeUnit.SECONDS))
        warmUp.join()
        assertEquals(1, made.get())
    }

    @Test
    fun `a Keystore that failed is asked again after a while, not at every read`() {
        var answer: String? = null
        var now = 0L
        val flaky =
            SharedSeal({ now }) {
                made.incrementAndGet()
                answer
            }
        assertNull(flaky.seal("p"))
        answer = "s"
        now = SharedSeal.RETRY_AFTER_NS - 1
        assertNull(flaky.seal("p"))
        assertEquals(1, made.get())
        now = SharedSeal.RETRY_AFTER_NS
        assertEquals("s", flaky.seal("p"))
    }

    @Test
    fun `a purchase prepared off the main thread is read and saved without the Keystore`() {
        val store = PrefsEntitlementStore(file.prefs, keystore())
        store.save(owned)
        store.prepare(SignedPurchase("{acknowledged}", "sig2"))
        made.set(0)
        val held = store.load()
        assertTrue(held.owned)
        store.save(held.after(PlayAnswer.FullList(SignedPurchase("{acknowledged}", "sig2")), 2_000L))
        assertTrue(store.load().owned)
        assertEquals(0, made.get())
    }

    private companion object {
        const val WAIT_S = 10L
    }
}
