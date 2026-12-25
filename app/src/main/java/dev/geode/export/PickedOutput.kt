package dev.geode.export

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import dev.geode.R
import dev.geode.RingLog
import dev.geode.data.RecordFiles
import dev.geode.data.pendingRows
import dev.geode.data.publishPending
import dev.geode.util.bestEffort
import java.io.File
import java.io.IOException

/** A finished render found no room anywhere and waits for the save sheet; [message] tells the user so. */
internal class RenderKeptException(
    message: String,
    cause: Throwable,
) : IOException(message, cause)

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
    private val context: Context,
    val uri: Uri,
    private var staged: File?,
) {
    private val resolver: ContentResolver = context.contentResolver

    /** The staged render was set aside for the save sheet: no longer this render's to delete. */
    private var kept = false

    /** Where the render's bytes are until [commit]: its staged file, or the document itself. */
    val written: Uri get() = staged?.let(Uri::fromFile) ?: uri

    /** What the render writes into; null when it cannot be opened. */
    fun open(): ParcelFileDescriptor? {
        val file = staged ?: return resolver.openFileDescriptor(uri, "w")
        val mode = ParcelFileDescriptor.MODE_READ_WRITE or ParcelFileDescriptor.MODE_CREATE or ParcelFileDescriptor.MODE_TRUNCATE
        return ParcelFileDescriptor.open(file, mode)
    }

    /**
     * The finished render becomes the document; returns where it is. A staged render that cannot be copied over the
     * document goes to the Videos library as [fileName] instead: by then it is the only whole copy there is. When the
     * library will not take it either it waits where an unplaced recording does, so the next start's save sheet offers
     * it, and this throws, saying so.
     */
    fun commit(fileName: String): Uri {
        val render = staged ?: return uri
        val saved =
            runCatching {
                copyOver(render)
                uri
            }.getOrElse { e ->
                RingLog.note(TAG, "the chosen file did not take the render, saving to Videos", e)
                toLibrary(render, fileName) ?: throw setAside(render, fileName, e)
            }
        render.delete()
        return saved
    }

    /** The render over the picked document. A half copy is emptied again: the room it took is what the next try needs. */
    private fun copyOver(render: File) {
        if (!fits(render)) throw IOException("no room for the render")
        var opened = false
        try {
            copy(render, uri, "wt") { opened = true }
        } catch (e: IOException) {
            if (opened) bestEffort(TAG, "empty the half-written document") { resolver.openOutputStream(uri, "wt")?.close() }
            throw e
        }
    }

    /**
     * Whether the document's own storage has room for the render once the old video is gone. Opening the document
     * empties it, so a copy that cannot fit must not start. Known only for the phone's own storage, which the staged
     * render shares; true anywhere else.
     */
    private fun fits(render: File): Boolean {
        val shared = uri.authority == PHONE_STORAGE && !onCard(uri)
        return !shared || render.length() - (sizeOf(resolver, uri) ?: 0L) <= render.usableSpace
    }

    /** Moves the finished render out of the cache to wait for the save sheet; returns what to tell the user. */
    private fun setAside(
        render: File,
        fileName: String,
        why: Throwable,
    ): IOException {
        val waiting = RecordFiles(context).park(render, fileName.removeSuffix(".mp4"), lengthOf(render), null)
        // Still in the cache, where the next start sweeps it: nothing was kept.
        if (waiting.file == render) return IOException(why.message, why)
        staged = waiting.file
        kept = true
        return RenderKeptException(context.getString(R.string.export_error_kept), why)
    }

    private fun lengthOf(video: File): Long =
        runCatching {
            MediaMetadataRetriever().use { reader ->
                reader.setDataSource(video.path)
                reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
            }
        }.getOrNull() ?: 0L

    /** The render is opened first, for opening the document empties it. */
    private fun copy(
        from: File,
        to: Uri,
        mode: String,
        onOpened: () -> Unit = {},
    ) {
        from.inputStream().use { input ->
            val out = resolver.openOutputStream(to, mode) ?: throw IOException("the chosen file cannot be written")
            onOpened()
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

    /**
     * Drops what this render made: its staged file, or the document it was handed empty. Never a file that was there
     * before, nor a finished render [commit] set aside.
     */
    fun discard() {
        if (kept) return
        val file = staged
        if (file != null) {
            file.delete()
        } else {
            bestEffort(TAG, "delete the unfinished document") { DocumentsContract.deleteDocument(resolver, uri) }
        }
    }

    companion object {
        private const val TAG = "PickedOutput"

        /** The document provider of the phone's own storage and its cards. */
        private const val PHONE_STORAGE = "com.android.externalstorage.documents"

        /** `GeodeContainer`'s scratch sweep deletes every cache file with this prefix at start. */
        private const val STAGED_PREFIX = "studio-out-"

        fun of(
            context: Context,
            uri: Uri,
        ): PickedOutput {
            val staged = if (isNew(context.contentResolver, uri)) null else File.createTempFile(STAGED_PREFIX, ".mp4", context.cacheDir)
            return PickedOutput(context.applicationContext, uri, staged)
        }

        /** Whether [uri] is an empty document, as the picker has just created it. One whose size is unknown is not. */
        fun isNew(
            resolver: ContentResolver,
            uri: Uri,
        ): Boolean = sizeOf(resolver, uri) == 0L

        /** Deletes the document the picker created for a render that ended before it wrote there. */
        fun dropUnused(
            resolver: ContentResolver,
            uri: Uri,
        ) {
            if (isNew(resolver, uri)) bestEffort(TAG, "delete the unused document") { DocumentsContract.deleteDocument(resolver, uri) }
        }

        /** Whether [uri] is on a card or a drive. Any other document counts as the phone's: a cloud's waits there to be sent. */
        fun onCard(uri: Uri): Boolean {
            val document = runCatching { DocumentsContract.getDocumentId(uri) }.getOrNull().orEmpty()
            return uri.authority == PHONE_STORAGE && !document.startsWith("primary:")
        }

        /** The bytes in the document [uri]; null when it does not say. */
        fun sizeOf(
            resolver: ContentResolver,
            uri: Uri,
        ): Long? =
            runCatching {
                resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
                    if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null
                }
            }.getOrNull()
    }
}
