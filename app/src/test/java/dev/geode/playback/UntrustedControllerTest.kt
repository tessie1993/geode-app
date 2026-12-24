package dev.geode.playback

import androidx.annotation.OptIn
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.MediaSession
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

/** What a controller [LibraryAccess] does not let browse gets from the session: nothing. */
@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
class UntrustedControllerTest {
    /**
     * #1551: whatever commands a controller is given, Media3 sends it the platform session's token when it
     * is accepted, which shows it the track and the queue. So it is not accepted.
     */
    @Test
    fun itIsNotConnected() {
        val answer = connectionFor(allowed = false) { error("no commands are made for it") }
        assertFalse(answer.isAccepted)
    }

    @Test
    fun aControllerThatMayBrowseIsConnectedWithTheLibrary() {
        val library = MediaSession.ConnectionResult.DEFAULT_SESSION_AND_LIBRARY_COMMANDS
        val answer = connectionFor(allowed = true) { library }
        assertTrue(answer.isAccepted)
        assertEquals(library, answer.availableSessionCommands)
        assertTrue(answer.availablePlayerCommands.contains(Player.COMMAND_PLAY_PAUSE))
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
