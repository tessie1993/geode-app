package dev.geode.ui

import android.content.Intent
import androidx.core.net.toUri
import dev.geode.editor.TrackRef
import dev.geode.export.RenderEndNotice
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** What is said once a render ends, which videos a batch adds to My videos, and where the notification's tap leads. */
@RunWith(RobolectricTestRunner::class)
class RenderEndTest {
    private val a = BatchTrack("content://a", "A")
    private val b = BatchTrack("content://b", "B")
    private val c = BatchTrack("content://c", "C")

    @After
    fun emptyTheInbox() {
        StudioInbox.request = null
    }

    @Test
    fun aFinishedRenderIsReadyAndACancelledOneSaysNothing() {
        val video = "content://out/1".toUri()
        assertEquals(RenderEnd.Ready(1, 1, video), RenderEnd.of(ExportPhase.Done(video)))
        assertEquals(RenderEnd.Failed("no room"), RenderEnd.of(ExportPhase.Failed("no room")))
        assertNull(RenderEnd.of(ExportPhase.Idle))
    }

    @Test
    fun aLoopSaysThePickedFileOnlyWhenItIsThere() {
        val picked = "content://docs/loop".toUri()
        assertEquals(true, LoopUiState.ended(ExportPhase.Done(picked), picked).customDestination)
        assertEquals("fell back to Videos", false, LoopUiState.ended(ExportPhase.Done("content://media/1".toUri()), picked).customDestination)
        assertEquals("nothing picked", false, LoopUiState.ended(ExportPhase.Done("content://media/1".toUri()), null).customDestination)
        assertEquals(false, LoopUiState.ended(ExportPhase.Failed("no room"), picked).customDestination)
    }

    @Test
    fun aBatchSaysHowManyOfItsVideosAreReady() {
        val batch =
            RenderBatch(listOf(a, b, c))
                .record(BatchOutcome.Saved("content://out/1", "1.mp4"))
                .record(BatchOutcome.Failed("unreadable"))
                .record(BatchOutcome.Saved("content://out/3", "3.mp4"))
        val last = "content://out/3".toUri()
        assertEquals(RenderEnd.Ready(2, 3, last), RenderEnd.of(ExportPhase.Done(last), batch))
    }

    @Test
    fun eachVideoOfABatchIsListedOnceUnderItsOwnSong() {
        val one = RenderBatch(listOf(a, b, c)).record(BatchOutcome.Saved("content://out/1", "1.mp4"))
        assertEquals(listOf(TrackRef(a.uri, "A", 0L) to "content://out/1".toUri()), one.savedAfter(0))

        val all = one.record(BatchOutcome.Failed("unreadable")).record(BatchOutcome.Saved("content://out/3", "3.mp4"))
        assertEquals(listOf(TrackRef(c.uri, "C", 0L) to "content://out/3".toUri()), all.savedAfter(one.outcomes.size))
        assertEquals(emptyList<Any>(), all.savedAfter(all.outcomes.size))
    }

    @Test
    fun aTapOnTheNotificationOpensStudioOnce() {
        val tap = Intent(RenderEndNotice.ACTION_MY_VIDEOS)
        receiveStudioRequest(tap)
        assertEquals(StudioRequest.MyVideos, StudioInbox.request)

        StudioInbox.request = null
        receiveStudioRequest(tap)
        assertNull(StudioInbox.request)
    }

    @Test
    fun anOldNotificationReplayedFromRecentsOpensNothing() {
        receiveStudioRequest(Intent(RenderEndNotice.ACTION_STUDIO_RENDER).addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY))
        assertNull(StudioInbox.request)
    }
}
