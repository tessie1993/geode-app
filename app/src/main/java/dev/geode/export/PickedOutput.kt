package dev.geode.export

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import dev.geode.RingLog
import dev.geode.data.pendingRows
import dev.geode.data.publishPending
import dev.geode.util.bestEffort
import java.io.File
import java.io.IOException

/**
 * A document the user picked for a render, as the render writes it. The system picker creates a new, empty document
 * or, when the user taps a file that is already there, hands back that file. Only the first is the render's to
 * delete when it fails or is cancelled.
 *
 * A document that already holds something is therefore never written while the render runs: the render goes to a
 * file in the cache ([staged]) and is copied over the document only once it is whole, so a failed or cancelled
 * render leaves the user's file as it was.
 */
internal class PickedOutput private constructor(
    private val resolver: ContentResolver,
    val uri: Uri,
    private val staged: File?,
) {
    /** Where the render's bytes are until [commit]: its staged file, or the document itself. */
    val written: Uri get() = staged?.let(Uri::fromFile) ?: uri

    /** What the render writes into; null when it cannot be opened. */
    fun open(): ParcelFileDescriptor? =
        if (staged != null) {
            val mode = ParcelFileDescriptor.MODE_READ_WRITE or ParcelFileDescriptor.MODE_CREATE or ParcelFileDescriptor.MODE_TRUNCATE
            ParcelFileDescriptor.open(staged, mode)
        } else {
            resolver.openFileDescriptor(uri, "w")
        }

    /**
     * The finished render becomes the document; returns where it is. A staged render that cannot be copied over the
     * document goes to the Videos library as [fileName] instead: by then it is the only whole copy there is. Throws
     * when the library will not take it either; the staged file is still there then, until [discard].
     */
    fun commit(fileName: String): Uri {
        val render = staged ?: return uri
        val saved =
            runCatching {
                copy(render, uri, "wt")
                uri
            }.getOrElse { e ->
                RingLog.note(TAG, "the chosen file did not take the render, saving to Videos", e)
                toLibrary(render, fileName) ?: throw e
            }
        render.delete()
        return saved
    }

    /** The render is opened first, for opening the document empties it. */
    private fun copy(
        from: File,
        to: Uri,
        mode: String,
    ) {
        from.inputStream().use { input ->
            val out = resolver.openOutputStream(to, mode) ?: throw IOException("the chosen file cannot be written")
            out.use { input.copyTo(it) }
        }
    }

    /** [render] as a new video in the library, or null when it could not be written there (the row is gone then). */
    private fun toLibrary(
        render: File,
        fileName: String,
    ): Uri? {
        val values =
            ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/BeatRealms")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        val row = runCatching { resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values) }.getOrNull() ?: return null
        val rows = resolver.pendingRows()
        val written = runCatching { copy(render, row, "w") }.onFailure { RingLog.note(TAG, "copy to Videos failed", it) }.isSuccess
        if (!written) {
            rows.delete(row)
            return null
        }
        return row.takeIf { publishPending(rows, row) }
    }

    /** Drops what this render made: its staged file, or the document it was handed empty. Never a file that was there before. */
    fun discard() {
        if (staged != null) {
            staged.delete()
        } else {
            bestEffort(TAG, "delete the unfinished document") { DocumentsContract.deleteDocument(resolver, uri) }
        }
    }

    companion object {
        private const val TAG = "PickedOutput"

        /** `GeodeContainer`'s scratch sweep deletes every cache file with this prefix at start. */
        private const val STAGED_PREFIX = "studio-out-"

        fun of(
            context: Context,
            uri: Uri,
        ): PickedOutput {
            val resolver = context.contentResolver
            val staged = if (isNew(resolver, uri)) null else File.createTempFile(STAGED_PREFIX, ".mp4", context.cacheDir)
            return PickedOutput(resolver, uri, staged)
        }

        /** Whether [uri] is an empty document, as the picker has just created it. One whose size is unknown is not. */
        fun isNew(
            resolver: ContentResolver,
            uri: Uri,
        ): Boolean =
            runCatching {
                resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
                    c.moveToFirst() && !c.isNull(0) && c.getLong(0) == 0L
                } ?: false
            }.getOrDefault(false)
    }
}
