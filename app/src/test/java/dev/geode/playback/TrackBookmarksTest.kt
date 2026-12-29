package dev.geode.playback

import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import dev.geode.data.BookmarkStore
import dev.geode.data.MemoryPrefs
import dev.geode.engine.bridge.GeodeNative
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.lang.reflect.Proxy

/** A long track's bookmark is kept and resumed from the player alone, as with the app closed. The rules are native's. */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class TrackBookmarksTest {
    private val store = BookmarkStore(MemoryPrefs())
    private var uri = "content://a"
    private var positionMs = 0L
    private val seeks = mutableListOf<Long>()
    private var enabled = true

    private val player =
        Proxy.newProxyInstance(Player::class.java.classLoader, arrayOf(Player::class.java)) { _, method, args ->
            when (method.name) {
                "getCurrentMediaItem" -> MediaItem.fromUri(uri)
                "getCurrentPosition" -> positionMs
                "getDuration" -> HOUR_MS
                "seekTo" -> {
                    positionMs = args.last() as Long
                    seeks += positionMs
                    null
                }
                else -> error("unexpected ${method.name}")
            }
        } as Player

    private val rules =
        object : TrackBookmarks.Rules {
            override fun verdict(
                positionMs: Long,
                durationMs: Long,
            ) = if (positionMs < EDGE_MS) GeodeNative.BOOKMARK_CLEAR else GeodeNative.BOOKMARK_SAVE

            override fun resumesFrom(positionMs: Long) = positionMs < EDGE_MS
        }

    private fun TestScope.bookmarks() = TrackBookmarks(player, store, backgroundScope, rules) { enabled }

    @Test
    fun `a playing track is saved on the tick and when it stops`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPlaying(true)
            positionMs = 60_000
            advanceTimeBy(TrackBookmarks.SAVE_EVERY_MS + 1)
            assertEquals(60_000L, store.positionFor(uri))
            positionMs = 65_000
            bookmarks.onPlaying(false)
            assertEquals(65_000L, store.positionFor(uri))
            positionMs = 70_000
            advanceTimeBy(TrackBookmarks.SAVE_EVERY_MS * 2)
            assertEquals(65_000L, store.positionFor(uri))
        }

    private fun at(
        uri: String,
        index: Int,
        positionMs: Long,
    ) = Player.PositionInfo(null, index, MediaItem.fromUri(uri), null, index, positionMs, positionMs, -1, -1)

    @Test
    fun `a track that played to its end keeps no bookmark`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPlaying(true)
            positionMs = HOUR_MS - 15_000
            advanceTimeBy(TrackBookmarks.SAVE_EVERY_MS + 1)
            assertEquals(positionMs, store.positionFor(uri))
            // The player answers for the next track by the time it says so.
            val ended = uri
            uri = "content://b"
            positionMs = 0
            bookmarks.onPositionDiscontinuity(at(ended, 0, HOUR_MS), at(uri, 1, 0), Player.DISCONTINUITY_REASON_AUTO_TRANSITION)
            assertNull(store.positionFor(ended))
        }

    @Test
    fun `a track skipped away from is saved where it was left`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPlaying(true)
            val left = uri
            uri = "content://b"
            bookmarks.onPositionDiscontinuity(at(left, 0, 75_000), at(uri, 1, 0), Player.DISCONTINUITY_REASON_SEEK)
            assertEquals(75_000L, store.positionFor(left))
            // A seek inside a track is no farewell to it.
            bookmarks.onPositionDiscontinuity(at(uri, 1, 80_000), at(uri, 1, 0), Player.DISCONTINUITY_REASON_SEEK)
            assertNull(store.positionFor(uri))
        }

    @Test
    fun `a track moved while paused is saved when it is skipped, though it never played`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPositionDiscontinuity(at(uri, 0, 0), at(uri, 0, 90_000), Player.DISCONTINUITY_REASON_SEEK)
            val left = uri
            uri = "content://b"
            bookmarks.onPositionDiscontinuity(at(left, 0, 90_000), at(uri, 1, 0), Player.DISCONTINUITY_REASON_SEEK)
            assertEquals(90_000L, store.positionFor(left))
        }

    @Test
    fun `a track that followed another by itself is saved when it is skipped before the first tick`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPlaying(true)
            uri = "content://b"
            bookmarks.onTrackStarted()
            val left = uri
            uri = "content://c"
            bookmarks.onPositionDiscontinuity(at(left, 1, 15_000), at(uri, 2, 0), Player.DISCONTINUITY_REASON_SEEK)
            assertEquals(15_000L, store.positionFor(left))
        }

    @Test
    fun `a track whose queue another one replaced is saved where it was left`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPlaying(true)
            val left = uri
            uri = "content://b"
            bookmarks.onPositionDiscontinuity(at(left, 0, 75_000), at(uri, 0, 0), Player.DISCONTINUITY_REASON_REMOVE)
            assertEquals(75_000L, store.positionFor(left))
        }

    @Test
    fun `a session released while playing saves where it was`() =
        runTest {
            val bookmarks = bookmarks()
            bookmarks.onPlaying(true)
            positionMs = 60_000
            bookmarks.release()
            assertEquals(60_000L, store.positionFor(uri))
        }

    @Test
    fun `a track starts at its bookmark once, and not when it was started further in`() =
        runTest {
            store.save(uri, 60_000)
            store.save("content://b", 90_000)
            val bookmarks = bookmarks()
            bookmarks.onTrackStarted()
            assertEquals(listOf(60_000L), seeks)
            // The same track coming round again plays from the start.
            positionMs = 0
            bookmarks.onTrackStarted()
            assertEquals(listOf(60_000L), seeks)
            uri = "content://b"
            positionMs = 30_000
            bookmarks.onTrackStarted()
            assertEquals(listOf(60_000L), seeks)
        }

    @Test
    fun `with the option off nothing is saved or resumed`() =
        runTest {
            enabled = false
            store.save("content://b", 90_000)
            val bookmarks = bookmarks()
            positionMs = 60_000
            bookmarks.onPlaying(false)
            assertNull(store.positionFor(uri))
            uri = "content://b"
            positionMs = 0
            bookmarks.onTrackStarted()
            assertEquals(emptyList<Long>(), seeks)
        }

    private companion object {
        const val HOUR_MS = 3_600_000L
        const val EDGE_MS = 10_000L
    }
}
