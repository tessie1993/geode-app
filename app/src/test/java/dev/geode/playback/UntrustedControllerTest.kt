package dev.geode.playback

import androidx.annotation.OptIn
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import com.google.common.util.concurrent.Futures
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.util.concurrent.ExecutionException

/** What a controller [LibraryAccess] does not let browse gets from the session: transport, and nothing to read. */
@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
class UntrustedControllerTest {
    private val untrusted = PlaybackService.TRANSPORT_ONLY

    /**
     * #1551: Media3 strips the item, its metadata and the timeline from what it sends a controller
     * without these commands, so skipping through the queue shows it no titles.
     */
    @Test
    fun itCanReadNoTrackWhateverIsPlaying() {
        listOf(
            Player.COMMAND_GET_CURRENT_MEDIA_ITEM,
            Player.COMMAND_GET_METADATA,
            Player.COMMAND_GET_TIMELINE,
            Player.COMMAND_GET_TRACKS,
            Player.COMMAND_GET_TEXT,
        ).forEach { assertFalse("command $it", untrusted.contains(it)) }
    }

    @Test
    fun itKeepsTheTransport() {
        listOf(
            Player.COMMAND_PLAY_PAUSE,
            Player.COMMAND_STOP,
            Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM,
            Player.COMMAND_SEEK_TO_NEXT,
            Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM,
            Player.COMMAND_SEEK_TO_PREVIOUS,
            Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM,
        ).forEach { assertTrue("command $it", untrusted.contains(it)) }
    }

    @Test
    fun itCanChangeNeitherTheQueueNorTheItems() {
        listOf(
            Player.COMMAND_SET_MEDIA_ITEM,
            Player.COMMAND_CHANGE_MEDIA_ITEMS,
            Player.COMMAND_SEEK_TO_MEDIA_ITEM,
            Player.COMMAND_SET_PLAYLIST_METADATA,
        ).forEach { assertFalse("command $it", untrusted.contains(it)) }
    }

    /** #1536: the saved queue is not even read for it. */
    @Test
    fun itsPlayOnAnEmptyPlayerLoadsNoSavedQueue() {
        var loads = 0
        val refused =
            resumptionFor(allowed = false) {
                loads++
                Futures.immediateFuture("queue")
            }
        assertEquals(0, loads)
        val failure = assertThrows(ExecutionException::class.java) { refused.get() }
        assertTrue(failure.cause is SecurityException)
    }

    @Test
    fun aControllerThatMayBrowseGetsTheSavedQueue() {
        val saved = Futures.immediateFuture("queue")
        assertSame(saved, resumptionFor(allowed = true) { saved })
    }

    @Test
    fun onlyVerifiedSystemSurfacesAndPlayInstalledGoogleBrowsersMayBrowse() {
        val stranger =
            CallerFacts(
                packageName = "com.example.remote",
                trusted = false,
                packageVerified = true,
                systemApp = false,
                installer = "com.android.vending",
            )
        assertFalse(LibraryAccess.mayBrowse(stranger))
        assertTrue(LibraryAccess.mayBrowse(stranger.copy(trusted = true)))
        assertTrue(LibraryAccess.mayBrowse(stranger.copy(systemApp = true)))
        assertFalse(LibraryAccess.mayBrowse(stranger.copy(systemApp = true, packageVerified = false)))
        val auto = stranger.copy(packageName = "com.google.android.projection.gearhead")
        assertTrue(LibraryAccess.mayBrowse(auto))
        assertFalse(LibraryAccess.mayBrowse(auto.copy(installer = null)))
        assertFalse(LibraryAccess.mayBrowse(auto.copy(initiator = "com.android.shell")))
    }
}
