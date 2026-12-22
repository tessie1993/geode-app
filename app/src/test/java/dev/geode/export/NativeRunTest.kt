package dev.geode.export

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** A native run blocks its thread, so only the poll beside it can stop it: every cancel must reach the job. */
class NativeRunTest {
    private val stopped = CountDownLatch(1)

    /** Stands in for the native job: blocks until it is told to stop, true if it was. */
    private fun blockingJob(): Boolean = stopped.await(TIMEOUT_MS, TimeUnit.MILLISECONDS)

    @Test
    fun `a cancel that landed before the run started still reaches the job`() =
        runBlocking {
            var told = false
            val render =
                CoroutineScope(Dispatchers.Default).launch {
                    // The user cancels while the job is being set up, which has no suspension point.
                    cancel()
                    runPolled(stopped::countDown, { false }, {}) { told = blockingJob() }
                }
            render.join()
            assertTrue("the job was told to stop", told)
        }

    @Test
    fun `a cancel during the run reaches the job and ends the caller as cancelled`() =
        runBlocking {
            val running = CountDownLatch(1)
            var told = false
            var ended: Throwable? = null
            val render =
                launch(Dispatchers.Default) {
                    try {
                        runPolled(stopped::countDown, { false }, {}) {
                            running.countDown()
                            told = blockingJob()
                        }
                    } catch (e: CancellationException) {
                        ended = e
                        throw e
                    }
                }
            assertTrue(running.await(TIMEOUT_MS, TimeUnit.MILLISECONDS))
            render.cancelAndJoin()
            assertTrue("the job was told to stop", told)
            assertTrue(ended is CancellationException)
        }

    @Test
    fun `the cancel flag alone reaches the job, and its result comes back`() =
        runBlocking {
            val result =
                withContext(Dispatchers.Default) {
                    runPolled(stopped::countDown, { true }, {}) { if (blockingJob()) "stopped" else "ran on" }
                }
            assertEquals("stopped", result)
        }

    private companion object {
        const val TIMEOUT_MS = 5_000L
    }
}
