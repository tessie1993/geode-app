package dev.geode.export

import android.content.Context
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import androidx.test.core.app.ApplicationProvider
import dev.geode.R
import dev.geode.data.RecordFiles
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File

/**
 * #1554: the picker hands a render either a new, empty document or a file the user already had. A failed or
 * cancelled render deletes only the first, and never writes the second until the render is whole.
 */
@RunWith(RobolectricTestRunner::class)
class PickedOutputTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()

    @Before
    fun provider() = RecordingProvider.install(context)

    private fun document(
        name: String,
        text: String,
    ): File = File(context.cacheDir, "doc-$name").apply { writeText(text) }

    private fun write(
        pfd: ParcelFileDescriptor?,
        text: String,
    ) = ParcelFileDescriptor.AutoCloseOutputStream(requireNotNull(pfd)).use { it.write(text.toByteArray()) }

    @Test
    fun `a cancelled render leaves a file that was already there as it was`() {
        val existing = document("holiday.mp4", "the user's video")
        val output = PickedOutput.of(context, RecordingProvider.uri("holiday.mp4"))

        write(output.open(), "half a render")
        output.discard()

        assertEquals("the user's video", existing.readText())
        assertTrue("no delete reached the provider", RecordingProvider.calls.isEmpty() && RecordingProvider.deleted.isEmpty())
        assertTrue("the document was never opened", RecordingProvider.opened.isEmpty())
    }

    @Test
    fun `a render that never wrote takes its empty document with it, and no other`() {
        document("new.mp4", "")
        document("holiday.mp4", "the user's video")

        PickedOutput.dropUnused(context.contentResolver, RecordingProvider.uri("holiday.mp4"))
        assertTrue("a file that holds something stays", RecordingProvider.calls.isEmpty())

        PickedOutput.dropUnused(context.contentResolver, RecordingProvider.uri("new.mp4"))
        assertEquals("the empty one goes", 1, RecordingProvider.calls.size)
    }

    @Test
    fun `a finished render replaces a file that was already there`() {
        val existing = document("holiday.mp4", "the user's video, which is longer than the render")
        val output = PickedOutput.of(context, RecordingProvider.uri("holiday.mp4"))

        write(output.open(), "the render")
        assertEquals("the user's video, which is longer than the render", existing.readText())
        assertEquals(RecordingProvider.uri("holiday.mp4"), output.commit("render.mp4"))

        assertEquals("the render", existing.readText())
        val left = context.cacheDir.listFiles().orEmpty()
        assertFalse("nothing staged is left", left.any { it.name.startsWith("studio-out-") })
    }

    @Test
    fun `a render the chosen file did not take is saved to the Videos library`() {
        document("holiday.mp4", "the user's video")
        RecordingProvider.installLibrary()
        RecordingProvider.full = RecordingProvider.uri("holiday.mp4")
        val output = PickedOutput.of(context, RecordingProvider.uri("holiday.mp4"))

        write(output.open(), "the render")
        val saved = output.commit("render.mp4")

        assertEquals(Uri.withAppendedPath(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "row.mp4"), saved)
        assertEquals("the render", File(context.cacheDir, "doc-row.mp4").readText())
        val left = context.cacheDir.listFiles().orEmpty()
        assertFalse("nothing staged is left", left.any { it.name.startsWith("studio-out-") })
    }

    @Test
    fun `a render nothing takes waits for the save sheet`() {
        document("holiday.mp4", "the user's video")
        RecordingProvider.installLibrary(takes = false)
        RecordingProvider.full = RecordingProvider.uri("holiday.mp4")
        val output = PickedOutput.of(context, RecordingProvider.uri("holiday.mp4"))

        write(output.open(), "the render")
        val failure = runCatching { output.commit("render.mp4") }.exceptionOrNull()
        assertEquals(context.getString(R.string.export_error_kept), failure?.message)
        val read = requireNotNull(context.contentResolver.openInputStream(output.written))
        assertEquals("the render", read.use { it.readBytes().decodeToString() })

        // What both exporters do with the failure.
        output.discard()
        val waiting = requireNotNull(RecordFiles(context).waiting())
        assertEquals("render", waiting.title)
        assertEquals("the render", waiting.file.readText())
        waiting.file.delete()
    }

    @Test
    fun `a render that is gone never empties the user's file`() {
        val existing = document("holiday.mp4", "the user's video")
        val output = PickedOutput.of(context, RecordingProvider.uri("holiday.mp4"))

        write(output.open(), "the render")
        // What the system does to the cache when storage runs low.
        File(requireNotNull(output.written.path)).delete()
        assertTrue(runCatching { output.commit("render.mp4") }.isFailure)

        assertEquals("the user's video", existing.readText())
    }

    @Test
    fun `a finished render can be read before it replaces the user's file`() {
        val existing = document("holiday.mp4", "the user's video")
        val output = PickedOutput.of(context, RecordingProvider.uri("holiday.mp4"))

        write(output.open(), "the render")
        // How the exporter reads it for the loudness check.
        val read = requireNotNull(context.contentResolver.openAssetFileDescriptor(output.written, "r"))
        val text = ParcelFileDescriptor.AutoCloseInputStream(read.parcelFileDescriptor).use { it.readBytes().decodeToString() }
        assertEquals("the render", text)
        // A cancel during that check.
        output.discard()

        assertEquals("the user's video", existing.readText())
        assertTrue("the document was never opened", RecordingProvider.opened.isEmpty())
    }

    @Test
    fun `a cancelled render deletes the empty document the picker made for it`() {
        document("new.mp4", "")
        val uri = RecordingProvider.uri("new.mp4")
        assertTrue(PickedOutput.isNew(context.contentResolver, uri))
        val output = PickedOutput.of(context, uri)

        write(output.open(), "half a render")
        output.discard()

        assertEquals(1, RecordingProvider.calls.size)
    }

    @Test
    fun `a document whose size nobody answers is not taken for a new one`() {
        assertFalse(PickedOutput.isNew(context.contentResolver, android.net.Uri.parse("content://dev.geode.test.nobody/x")))
    }
}
