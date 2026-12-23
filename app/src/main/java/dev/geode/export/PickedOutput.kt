package dev.geode.export

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import dev.geode.util.bestEffort
import java.io.File
import java.io.IOException

/**
 * A document the user picked for a render, as the render writes it. The system picker creates a new, empty document
 * or, when the user taps a file that is already there, hands back that file. Only the first is the render's to
 * delete when it fails or is cancelled.
 *
 * A document that already holds something is therefore never written while the render runs: the render goes to a
 * file in the cache ([staged]) and is copied over the document only once it is whole, so a failure or a cancel
 * leaves the user's file as it was.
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

    /** The finished render becomes the document. Throws when a staged render cannot be copied over it. */
    fun commit() {
        if (staged == null) return
        try {
            val out = resolver.openOutputStream(uri, "wt") ?: throw IOException("the chosen file cannot be written")
            out.use { staged.inputStream().use { input -> input.copyTo(it) } }
        } finally {
            staged.delete()
        }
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
