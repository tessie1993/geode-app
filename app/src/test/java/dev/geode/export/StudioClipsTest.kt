package dev.geode.export

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.test.core.app.ApplicationProvider
import dev.geode.data.EditorProjectStore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import java.io.File

/** A provider that holds one document per path and notes every delete and every `call` (a document delete is one). */
class RecordingProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    private fun file(uri: Uri) = File(requireNotNull(context).cacheDir, "doc-" + uri.lastPathSegment)

    override fun query(
        uri: Uri,
        projection: Array<String>?,
        selection: String?,
        selectionArgs: Array<String>?,
        sortOrder: String?,
    ): Cursor = MatrixCursor(arrayOf(OpenableColumns.SIZE)).apply { addRow(arrayOf<Any>(file(uri).length())) }

    override fun openFile(
        uri: Uri,
        mode: String,
    ): ParcelFileDescriptor {
        opened += mode
        val document = ParcelFileDescriptor.open(file(uri), ParcelFileDescriptor.parseMode(mode))
        if (uri != full) return document
        document.close()
        // Opened, so already emptied, and then it takes no byte.
        return ParcelFileDescriptor.open(file(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun delete(
        uri: Uri,
        selection: String?,
        selectionArgs: Array<String>?,
    ): Int {
        deleted += uri
        return 1
    }

    override fun call(
        method: String,
        arg: String?,
        extras: Bundle?,
    ): Bundle? {
        calls += method
        return Bundle()
    }

    override fun getType(uri: Uri): String? = null

    override fun insert(
        uri: Uri,
        values: ContentValues?,
    ): Uri? = if (libraryTakes) Uri.withAppendedPath(uri, "row.mp4") else null

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<String>?,
    ): Int = 1

    companion object {
        const val AUTHORITY = "dev.geode.test.docs"
        val deleted = mutableListOf<Uri>()
        val calls = mutableListOf<String>()
        val opened = mutableListOf<String>()

        /** The document whose every write fails, as on a full or vanished drive. */
        var full: Uri? = null

        /** Whether the Videos library makes a row for a new video. */
        private var libraryTakes = true

        fun uri(name: String): Uri = Uri.parse("content://$AUTHORITY/$name")

        fun install(context: Context) {
            deleted.clear()
            calls.clear()
            opened.clear()
            full = null
            libraryTakes = true
            val left = context.cacheDir.listFiles().orEmpty()
            left.forEach { it.delete() }
            Robolectric.setupContentProvider(RecordingProvider::class.java, AUTHORITY)
        }

        /** The Videos library, which takes a new video as `doc-row.mp4`, or none; only for a test that writes there. */
        fun installLibrary(takes: Boolean = true) {
            libraryTakes = takes
            Robolectric.setupContentProvider(RecordingProvider::class.java, MediaStore.AUTHORITY)
        }
    }
}

/**
 * #1548: a project restored from a backup can list any URI as a render. Only one the app itself listed is deleted
 * (or handed to another app); for any other the delete touches nothing.
 */
@RunWith(RobolectricTestRunner::class)
class StudioClipsTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val mine = RecordingProvider.uri("mine.mp4").toString()
    private val theirs = RecordingProvider.uri("someone-elses-document").toString()

    @Before
    fun provider() = RecordingProvider.install(context)

    private fun project(
        id: String,
        uri: String,
    ) = File(context.filesDir, "${EditorProjectStore.PROJECTS_DIR}/$id/${EditorProjectStore.PROJECT_FILE}")
        .apply { parentFile?.mkdirs() }
        .writeText("""{"renders":[{"uri":"$uri"}]}""")

    @Test
    fun `a render the app listed is deleted and one it never listed is not`() {
        StudioClips.created(context, mine)

        assertFalse(StudioClips.delete(context, theirs))
        assertTrue(RecordingProvider.deleted.isEmpty())

        assertTrue(StudioClips.delete(context, mine))
        assertEquals(listOf(Uri.parse(mine)), RecordingProvider.deleted)
        assertFalse("a deleted render is no longer the app's", StudioClips.isAppCreated(context, mine))
    }

    @Test
    fun `what the projects list before a restore is the app's, what a restore brings is not`() {
        project("before", mine)
        StudioClips.seedFrom(context)
        // The restore swaps the project folders; the seed has already run and does not run again.
        project("restored", theirs)

        assertTrue(StudioClips.isAppCreated(context, mine))
        assertFalse(StudioClips.isAppCreated(context, theirs))
        assertFalse(StudioClips.delete(context, theirs))
        assertTrue(RecordingProvider.deleted.isEmpty())
    }

    @Test
    fun `a uri that carries a second line is never noted`() {
        StudioClips.created(context, "$mine\n$theirs")
        assertFalse(StudioClips.isAppCreated(context, theirs))
        assertFalse(StudioClips.isAppCreated(context, mine))
    }
}
