package dev.geode.ui

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Test

/** #1562: links sent in a burst cost one read at a time and deliver only the newest. */
@OptIn(ExperimentalCoroutinesApi::class)
class SharedLinkReadsTest {
    @Test
    fun aBurstReadsOneAtATimeAndSkipsTheLinksInBetween() =
        runTest {
            val gate = CompletableDeferred<Unit>()
            val started = mutableListOf<String>()
            var running = 0
            var mostAtOnce = 0
            val routed = mutableListOf<String>()
            val reads =
                SharedLinkReads(backgroundScope) { data ->
                    // Like the real read (a parse on another dispatcher), it finishes even when its link was replaced.
                    withContext(NonCancellable) {
                        started += data
                        running++
                        mostAtOnce = maxOf(mostAtOnce, running)
                        gate.await()
                        running--
                    }
                    SharedLinkRoute.NotOurs
                }

            reads.submit("link-0") { routed += "link-0" }
            runCurrent()
            (1 until 50).forEach { n -> reads.submit("link-$n") { routed += "link-$n" } }
            runCurrent()
            assertEquals(listOf("link-0"), started)

            gate.complete(Unit)
            runCurrent()
            assertEquals(listOf("link-0", "link-49"), started)
            assertEquals(1, mostAtOnce)
            assertEquals(listOf("link-49"), routed)
        }

    @Test
    fun aLoneLinkIsRoutedAsRead() =
        runTest {
            val routed = mutableListOf<SharedLinkRoute>()
            SharedLinkReads(backgroundScope) { SharedLinkRoute.UnreadablePreset }.submit("geode://preset/x") { routed += it }
            runCurrent()
            assertEquals(listOf<SharedLinkRoute>(SharedLinkRoute.UnreadablePreset), routed)
        }
}
