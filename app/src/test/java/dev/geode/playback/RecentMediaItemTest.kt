package dev.geode.playback

import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.LibraryResult
import dev.geode.data.SessionStore
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * After a boot System UI asks for the recent media item, and Media3 answers it with the resumed track in a
 * [LibraryResult], which throws on an item with no id, or one that does not say whether it is browsable and
 * playable: the resume card then never appears.
 */
@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
class RecentMediaItemTest {
    @Test
    fun everyResumedTrackIsAnItemMedia3Accepts() {
        val tracks =
            listOf(
                SessionStore.SavedTrack("content://media/1", "Track 1", "Artist"),
                SessionStore.SavedTrack("content://media/2", "", ""),
            )
        val resumed = PlaybackService.resumptionOf(SessionStore.Saved(tracks, 1, 30_000L))

        val answered = LibraryResult.ofItemList(resumed.mediaItems, null).value.orEmpty()

        assertEquals(tracks.map { it.uri }, answered.map { it.mediaId })
        assertEquals(listOf(true, true), answered.map { it.mediaMetadata.isPlayable })
        assertEquals(listOf(false, false), answered.map { it.mediaMetadata.isBrowsable })
        assertEquals(1, resumed.startIndex)
        assertEquals(30_000L, resumed.startPositionMs)
    }
}
