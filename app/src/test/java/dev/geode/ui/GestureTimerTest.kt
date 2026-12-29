package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The hold's timer against slow frames: touches made before the time was up come before the hold. */
class GestureTimerTest {
    private var clock = 0L
    private val waits = mutableListOf<Long>()

    /** When the frame asked for has begun; null until one is asked for. */
    private var frameAt: Long? = null

    /** Each wait takes as long as [took] says and hands over what [got] says; the frame begins [frame] after it is asked for. */
    private fun await(
        vararg answers: Pair<Long, String?>,
        wait: Long = 400L,
        frame: Long = 0L,
    ): String? =
        awaitInTime(
            wait,
            { clock },
            {
                val at = clock + frame
                frameAt = at
                val begun = { clock >= at }
                begun
            },
        ) { ms ->
            val (took, got) = answers[waits.size]
            waits += ms
            clock += took
            got
        }

    @Test
    fun aStillFingerIsAHoldOnceAFrameHasBegun() {
        assertNull(await(400L to null, 8L to null, 8L to null, frame = 16L))
        assertEquals(listOf(400L, FRAME_POLL_MS, FRAME_POLL_MS), waits)
    }

    @Test
    fun aSwipeInTimeAsksForNoFrame() {
        assertEquals("move", await(20L to "move"))
        assertNull(frameAt)
    }

    @Test
    fun aSwipeThatWaitsForTheNextFrameIsReadHoweverLateTheFrameIs() {
        assertEquals("move", await(400L to null, 8L to null, 900L to "move", frame = 900L))
    }

    @Test
    fun aSwipeQueuedBehindALateTimerIsStillRead() {
        assertEquals("move", await(5_000L to null, 8L to "move", frame = 16L))
    }

    @Test
    fun aSwipeWhoseLandingWasReadLateIsStillRead() {
        // The reader's answer once the hold's deadline has passed is 1 ms; the moves come with the next frame.
        assertEquals("move", await(1L to null, 8L to "move", wait = 1L, frame = 16L))
    }

    @Test
    fun aTimerThatRunsEarlyWaitsOutTheRest() {
        assertNull(await(100L to null, 300L to null))
        assertEquals(listOf(400L, 300L), waits)
    }
}
