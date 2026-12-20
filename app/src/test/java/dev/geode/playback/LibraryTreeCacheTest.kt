package dev.geode.playback

import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import java.time.Duration

/**
 * The scanned library is kept for a browse, not for the service's life: one scan serves the reads of a browse, and
 * the rows are let go once nothing has read them for a while or a browser starts again at the root.
 */
@RunWith(RobolectricTestRunner::class)
class LibraryTreeCacheTest {
    private var scans = 0

    private val tree =
        LibraryTree(ApplicationProvider.getApplicationContext<Context>()) {
            scans++
            listOf(LibraryTree.Row("content://media/external/audio/media/1", "Title", "Artist", "Album"))
        }

    private fun idle(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    @Test
    fun oneScanServesABrowse() {
        tree.children(LibraryTree.TRACKS)
        tree.children(LibraryTree.ALBUMS)
        idle(LibraryTree.TRACKS_HOLD_MS / 2)
        tree.children(LibraryTree.ARTISTS)
        assertEquals(1, scans)
    }

    @Test
    fun aReadKeepsTheRowsForAnotherHold() {
        tree.children(LibraryTree.TRACKS)
        idle(LibraryTree.TRACKS_HOLD_MS - 1)
        tree.children(LibraryTree.TRACKS)
        idle(LibraryTree.TRACKS_HOLD_MS - 1)
        tree.children(LibraryTree.TRACKS)
        assertEquals(1, scans)
    }

    @Test
    fun theRowsAreLetGoOnceNothingReadsThem() {
        tree.children(LibraryTree.TRACKS)
        idle(LibraryTree.TRACKS_HOLD_MS)
        assertEquals(1, tree.children(LibraryTree.TRACKS).size)
        assertEquals(2, scans)
    }

    @Test
    fun reEnteringAtTheRootScansAgain() {
        tree.children(LibraryTree.TRACKS)
        tree.invalidate()
        tree.children(LibraryTree.TRACKS)
        assertEquals(2, scans)
    }
}
