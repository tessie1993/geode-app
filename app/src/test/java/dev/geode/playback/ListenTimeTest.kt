package dev.geode.playback

import androidx.media3.common.Player
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

/** Listening is counted from the player's own events, with no UI session polling it. */
@OptIn(ExperimentalCoroutinesApi::class)
class ListenTimeTest {
    private val heard = mutableMapOf<String, Long>()
    private var disk = 0
    private var playing: String? = null

    private fun TestScope.listenTime(clock: () -> Long = { currentTime }) =
        ListenTime(
            ListenBatch(addToHistory = { uri, ms -> heard.merge(uri, ms, Long::plus) }, writeToDisk = { disk++ }),
            backgroundScope,
            { playing },
            clock,
        )

    @Test
    fun `each track gets the time it sounded, across a track change and a pause`() =
        runTest {
            val listenTime = listenTime()
            playing = "a"
            listenTime.onIsPlayingChanged(true)
            advanceTimeBy(90_300)
            playing = "b"
            listenTime.onMediaItemTransition(null, Player.MEDIA_ITEM_TRANSITION_REASON_AUTO)
            advanceTimeBy(20_500)
            playing = null
            listenTime.onIsPlayingChanged(false)
            advanceTimeBy(600_000)
            assertEquals(mapOf("a" to 90_300L, "b" to 20_500L), heard)

            playing = "b"
            listenTime.onIsPlayingChanged(true)
            advanceTimeBy(1_500)
            listenTime.release()
            assertEquals(22_000L, heard["b"])
        }

    @Test
    fun `a flush counts nothing twice and writes the disk`() =
        runTest {
            val listenTime = listenTime()
            playing = "a"
            listenTime.onIsPlayingChanged(true)
            advanceTimeBy(2_500)
            listenTime.flush()
            listenTime.flush()
            assertEquals(mapOf("a" to 2_500L), heard)
            assertEquals(2, disk)
        }

    @Test
    fun `the clock being set forward is not listening`() =
        runTest {
            var skew = 0L
            val listenTime = listenTime { currentTime + skew }
            playing = "a"
            listenTime.onIsPlayingChanged(true)
            advanceTimeBy(2_500)
            skew = 3_600_000L
            advanceTimeBy(2_000)
            listenTime.flush()
            // The one tick the jump fell in is dropped: 2 s before it, 1.5 s after.
            assertEquals(mapOf("a" to 3_500L), heard)
        }
}
