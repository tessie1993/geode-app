package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The hold's timer against a main thread that was held up: touches made meanwhile come before the hold. */
class GestureTimerTest {
    private var clock = 0L
    private val waits = mutableListOf<Long>()

    /** Each wait takes as long as [took] says and hands over what [got] says. */
    private fun await(
        vararg answers: Pair<Long, String?>,
        wait: Long = 400L,
    ): String? =
        awaitInTime(wait, { clock }) { ms ->
            val (took, got) = answers[waits.size]
            waits += ms
            clock += took
            got
        }

    @Test
    fun aTimerOnTimeIsAHold() {
        assertNull(await(405L to null))
        assertEquals(listOf(400L), waits)
    }

    @Test
    fun aSwipeQueuedBehindALateTimerIsStillRead() {
        assertEquals("move", await(5_000L to null, 10L to "move"))
    }

    @Test
    fun aLiftQueuedBehindAStallThatEndsJustAfterTheTimerIsStillRead() {
        assertEquals("up", await(460L to null, 10L to "up"))
    }

    @Test
    fun aFingerThatStayedStillIsAHoldAfterAStallToo() {
        assertNull(await(5_000L to null, 50L to null))
        assertEquals(2, waits.size)
    }

    @Test
    fun aSecondStallWaitsAgain() {
        assertEquals("move", await(5_000L to null, 2_000L to null, 10L to "move"))
    }

    @Test
    fun aSwipeWhoseLandingWasReadLateIsStillRead() {
        // The reader's answer once the hold's deadline has passed is 1 ms; the moves come with the next frame.
        assertEquals("move", await(10L to "move", wait = 1L))
        assertEquals(listOf(CATCH_UP_MS), waits)
    }

    @Test
    fun aTimerThatRunsEarlyWaitsOutTheRest() {
        assertNull(await(100L to null, 300L to null))
        assertEquals(listOf(400L, 300L), waits)
    }
}
