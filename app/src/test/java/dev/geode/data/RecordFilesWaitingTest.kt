package dev.geode.data

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.provider.MediaStore
import androidx.test.core.app.ApplicationProvider
import dev.geode.editor.TrackRef
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import java.io.File

/** A first recording waiting for the save sheet survives a restart, out of reach of the cache's scratch sweep. */
@RunWith(RobolectricTestRunner::class)
class RecordFilesWaitingTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()

    private fun scratch(ms: Long): File = File(context.cacheDir, "studio-record-$ms.mp4").apply { writeText("mp4") }

    @Test
    fun aParkedRecordingLeavesTheCacheAndIsFoundByTheNextProcess() {
        val file = scratch(1L)
        val track = TrackRef("content://song/1", "Song", 1234L)
        val parked = RecordFiles(context).park(file, "Song", 5_000L, track)

        assertFalse(file.exists())
        assertFalse(parked.file.name.startsWith("studio-"))
        assertTrue(parked.file.path.startsWith(context.noBackupFilesDir.path))

        val found = RecordFiles(context).waiting()
        assertNotNull(found)
        assertEquals(parked.file, found!!.file)
        assertEquals("Song", found.title)
        assertEquals(5_000L, found.durationMs)
        assertEquals(track, found.track)
    }

    @Test
    fun withoutItsNoteARecordingStillWaitsUnderTheDefaultName() {
        val parked = RecordFiles(context).park(scratch(2L), "Mic", 10L, null)
        File(parked.file.path.removeSuffix(".mp4") + ".json").delete()

        val found = RecordFiles(context).waiting()
        assertEquals(parked.file, found?.file)
        assertEquals("Recording", found?.title)
        assertNull(found?.track)
    }

    @Test
    fun aRecordingThatCannotBeSavedKeepsItsFileAndNote() {
        Robolectric.buildContentProvider(RefusingProvider::class.java).create(MediaStore.AUTHORITY)
        val files = RecordFiles(context)
        val parked = files.park(scratch(3L), "Song", 5_000L, null)

        assertNull(files.place(parked.file, SaveTarget.VideosLibrary))

        assertTrue(parked.file.exists())
        assertEquals("Song", RecordFiles(context).waiting()?.title)
    }

    /** A Videos library that takes no new row. */
    class RefusingProvider : ContentProvider() {
        override fun onCreate() = true

        override fun insert(
            uri: Uri,
            values: ContentValues?,
        ): Uri? = null

        override fun query(
            uri: Uri,
            projection: Array<out String>?,
            selection: String?,
            selectionArgs: Array<out String>?,
            sortOrder: String?,
        ): Cursor? = null

        override fun getType(uri: Uri): String? = null

        override fun delete(
            uri: Uri,
            selection: String?,
            selectionArgs: Array<out String>?,
        ) = 0

        override fun update(
            uri: Uri,
            values: ContentValues?,
            selection: String?,
            selectionArgs: Array<out String>?,
        ) = 0
    }

    @Test
    fun nothingWaitsOnAFreshInstall() {
        assertNull(RecordFiles(context).waiting())
    }
}
