package dev.geode.data

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/** #1540: lookups against a provider that never answers are cancelled, given up and bounded in number. */
class BoundedLookupsTest {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val release = CountDownLatch(1)

    @After
    fun tearDown() {
        release.countDown()
        scope.cancel()
    }

    private fun hang(): String? {
        release.await(30, TimeUnit.SECONDS)
        return "late"
    }

    @Test
    fun anAnswerInTimeIsReturned() =
        runBlocking {
            assertEquals("name", BoundedLookups(scope, limit = 1, timeoutMs = 5_000).lookup({}) { "name" })
        }

    @Test
    fun aHungLookupIsCancelledAndGivenUp() =
        runBlocking {
            val cancels = AtomicInteger()
            val lookups = BoundedLookups(scope, limit = 1, timeoutMs = 50)
            assertNull(lookups.lookup({ cancels.incrementAndGet() }) { hang() })
            assertEquals(1, cancels.get())
        }

    @Test
    fun hungLookupsHoldTheirPlacesSoNoMoreAreStarted() =
        runBlocking {
            val started = AtomicInteger()
            val lookups = BoundedLookups(scope, limit = 2, timeoutMs = 50)
            val answers =
                List(20) {
                    async {
                        lookups.lookup({}) {
                            started.incrementAndGet()
                            hang()
                        }
                    }
                }.map { it.await() }
            assertTrue(answers.all { it == null })
            assertEquals(2, started.get())

            // Once the hung calls return, their places are free again.
            release.countDown()
            var answer: String? = null
            repeat(100) {
                if (answer == null) {
                    answer = lookups.lookup({}) { "name" }
                    if (answer == null) Thread.sleep(20)
                }
            }
            assertEquals("name", answer)
        }
}
