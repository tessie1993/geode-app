package dev.geode.data

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import dev.geode.R
import dev.geode.engine.bridge.TagsNative
import dev.geode.model.LyricLine

data class Lyrics(
    val lines: List<LyricLine>,
    val synced: Boolean,
    val source: String,
) {
    /** Every line's time in the song, ascending. Read only: native reads it in place. */
    val timesMs = LongArray(lines.size) { lines[it].timeMs }

    fun indexAt(positionMs: Long): Int = TagsNative.lyricsIndexAt(timesMs, positionMs)
}

object LyricsLoader {
    /** The .lrc loaded by hand, else the one beside the track, else the lyrics in its own tags. Reads files: IO only. */
    fun load(
        context: Context,
        trackUri: Uri,
    ): Lyrics? = attached(context, trackUri) ?: sidecar(context, trackUri) ?: embedded(context, trackUri)

    /**
     * Where an .lrc the user loaded by hand (Settings › Lyrics) is kept for [trackUri]: in the
     * app's own files, keyed by a hash of the URI, because a track behind a content URI has no
     * folder the app may write a sidecar into. It wins over the sidecar, since the
     * user chose it for this song.
     */
    fun attachedFile(
        context: Context,
        trackUri: Uri,
    ): java.io.File {
        val digest =
            java.security.MessageDigest
                .getInstance("SHA-1")
                .digest(trackUri.toString().toByteArray())
        val name = digest.joinToString("") { "%02x".format(it) }
        return java.io.File(java.io.File(context.filesDir, ATTACHED_DIR), "$name.lrc")
    }

    /** Copies the .lrc at [source] into [attachedFile] for [trackUri]; false when it cannot be read. */
    fun attach(
        context: Context,
        trackUri: Uri,
        source: Uri,
    ): Boolean =
        runCatching {
            val text = context.contentResolver.openInputStream(source)?.use(ReadCap.LYRICS::text) ?: return false
            val file = attachedFile(context, trackUri)
            file.parentFile?.mkdirs()
            file.writeText(text)
            true
        }.getOrDefault(false)

    /** Removes the .lrc [attach] kept for [trackUri]; false when there was none. The sidecar shows again. */
    fun detach(
        context: Context,
        trackUri: Uri,
    ): Boolean = runCatching { attachedFile(context, trackUri).delete() }.getOrDefault(false)

    private fun attached(
        context: Context,
        trackUri: Uri,
    ): Lyrics? =
        runCatching {
            val file = attachedFile(context, trackUri)
            if (file.isFile) parse(file.readText(), context.getString(R.string.lyrics_source_attached)) else null
        }.getOrNull()

    private fun embedded(
        context: Context,
        trackUri: Uri,
    ): Lyrics? =
        runCatching {
            parse(NativeTags.lyrics(context.contentResolver, trackUri), context.getString(R.string.lyrics_source_embedded))
        }.getOrNull()

    private const val ATTACHED_DIR = "lyrics"

    private fun sidecar(
        context: Context,
        trackUri: Uri,
    ): Lyrics? =
        runCatching {
            when (trackUri.scheme) {
                "file" -> {
                    val path = trackUri.path ?: return null
                    val lrc = java.io.File(path.substringBeforeLast('.', path) + ".lrc")
                    val text = lrc.takeIf { it.isFile }?.inputStream()?.use(ReadCap.LYRICS::text) ?: return null
                    parse(text, context.getString(R.string.lyrics_source_sidecar))
                }
                "content" -> {
                    val lrc = folderSibling(context, trackUri) ?: return null
                    context.contentResolver.openInputStream(lrc)?.use {
                        parse(ReadCap.LYRICS.text(it), context.getString(R.string.lyrics_source_sidecar))
                    }
                }
                else -> null
            }
        }.getOrNull()

    /** The .lrc beside [track] in a music folder the user added; null for a uri that came from no folder. */
    private fun folderSibling(
        context: Context,
        track: Uri,
    ): Uri? {
        if (!DocumentsContract.isTreeUri(track)) return null
        val resolver = context.contentResolver
        // A document has no parent of its own to ask: the provider gives the path down from the granted folder.
        val path = DocumentsContract.findDocumentPath(resolver, track)?.path ?: return null
        if (path.size < 2) return null
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(track, path[path.size - 2])
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME)
        val names =
            resolver.query(children, columns, null, null, null)?.use { c ->
                buildMap<String, String> { while (c.moveToNext()) put(c.getString(0), c.getString(1).orEmpty()) }
            } ?: return null
        val lrc = lrcSibling(names, DocumentsContract.getDocumentId(track)) ?: return null
        return DocumentsContract.buildDocumentUriUsingTree(track, lrc)
    }

    /** The id of the .lrc named like [trackId]'s file among one folder's [names] by id, or null. */
    internal fun lrcSibling(
        names: Map<String, String>,
        trackId: String,
    ): String? {
        val name = names[trackId] ?: return null
        val wanted = name.substringBeforeLast('.', name) + ".lrc"
        return names.entries.firstOrNull { it.value.equals(wanted, ignoreCase = true) }?.key
    }

    /** The lines of [text] (an .lrc or plain lyrics), read by core/library/Lyrics; null when there is nothing to show. */
    fun parse(
        text: String,
        source: String,
    ): Lyrics? {
        val wire = String(TagsNative.lyricsParse(text.toByteArray()), Charsets.UTF_8)
        if (wire.isEmpty()) return null
        val rows = wire.split('\n')
        val lines =
            rows.drop(1).filter { it.isNotEmpty() }.map {
                val tab = it.indexOf('\t')
                LyricLine(it.substring(0, tab).toLong(), it.substring(tab + 1))
            }
        return Lyrics(lines, synced = rows[0] == "S", source = source)
    }
}
