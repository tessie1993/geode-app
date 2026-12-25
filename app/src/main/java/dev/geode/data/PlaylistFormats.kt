package dev.geode.data

import android.net.Uri
import android.os.Environment
import android.provider.DocumentsContract
import dev.geode.engine.bridge.LibraryNative
import dev.geode.engine.bridge.TagsNative
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import java.text.Normalizer

data class PlaylistEntry(
    val location: String,
    val title: String = "",
    val durationMs: Long = PlaylistFormats.UNKNOWN_DURATION,
    val baseName: String = "",
)

sealed interface PlaylistParse {
    data class Parsed(
        val name: String,
        val entries: List<PlaylistEntry>,
    ) : PlaylistParse

    data class Unreadable(
        val why: String,
    ) : PlaylistParse
}

/** A file an entry can match: its name, its folder's path ("" when the provider gives none) and the track's uri. */
data class PlaylistCandidate(
    val fileName: String,
    val folder: String,
    val uri: String,
)

data class PlaylistResolution(
    val uris: List<String>,
    val missing: List<PlaylistEntry>,
    val ambiguous: List<PlaylistEntry>,
)

/**
 * The shell's side of a picked M3U, PLS or XSPF file. Reading the formats is native (`core/library/Playlist`);
 * this only splits its text and hands native the library's file names and folders to match the entries to.
 */
object PlaylistFormats {
    const val UNKNOWN_DURATION = -1L

    private const val RECORD = '\u001e'
    private const val FIELD = '\u001f'
    private const val EXTERNAL_STORAGE_DOCUMENTS = "com.android.externalstorage.documents"

    fun parse(
        fileName: String,
        text: String,
    ): PlaylistParse {
        val records = String(TagsNative.playlistParse(fileName.toByteArray(), text.toByteArray()), Charsets.UTF_8).split(RECORD)
        val head = records.first().split(FIELD)
        if (head.first() != "O") return PlaylistParse.Unreadable(head.getOrElse(1) { "" })
        val entries =
            records.drop(1).map { record ->
                val fields = record.split(FIELD)
                PlaylistEntry(
                    location = fields[0],
                    title = fields[1],
                    durationMs = fields[2].toLong(),
                    baseName = fields[3],
                )
            }
        return PlaylistParse.Parsed(head.getOrElse(1) { "" }, entries)
    }

    /** What an entry can match: the app's own tracks first, then every track MediaStore lists. */
    fun candidates(
        library: List<LibraryTrack>,
        device: List<DeviceTrack>,
    ): List<PlaylistCandidate> =
        library.map { PlaylistCandidate(it.fileName, documentFolder(it.uri), it.uri) } +
            device.map { PlaylistCandidate(it.fileName, it.folder, it.uri) }

    /**
     * The folder of the shared-storage document at [uri], spelled as MediaStore spells it so that one file in both
     * libraries reads as one; "" for any other provider, whose ids say nothing of a path.
     */
    private fun documentFolder(uri: String): String {
        val parsed = Uri.parse(uri)
        if (parsed.authority != EXTERNAL_STORAGE_DOCUMENTS) return ""
        val id = runCatching { DocumentsContract.getDocumentId(parsed) }.getOrNull() ?: return ""
        val volume = id.substringBefore(':', "")
        if (volume.isEmpty()) return ""
        val root = if (volume == "primary") Environment.getExternalStorageDirectory().path else "/storage/$volume"
        return "$root/${id.substringAfter(':')}".substringBeforeLast('/')
    }

    /**
     * The entries matched to [tracks] by file name and folder, native's rule (`core/library/TrackRules`,
     * `resolvePlaylistEntries`); null when native failed.
     */
    fun resolve(
        entries: List<PlaylistEntry>,
        tracks: List<PlaylistCandidate>,
    ): PlaylistResolution? {
        val records =
            TrackWire.records(
                LibraryNative.trackResolveEntries(
                    entries.map { composed(it.location) }.toTypedArray(),
                    tracks.flatMap { listOf(composed(it.fileName), composed(it.folder), it.uri) }.toTypedArray(),
                ),
            )
        if (records.size < 3) return null
        val uris = records[0].filter { it.isNotEmpty() }
        val missing = records[1].mapNotNull { it.toIntOrNull()?.let(entries::getOrNull) }
        val ambiguous = records[2].mapNotNull { it.toIntOrNull()?.let(entries::getOrNull) }
        return PlaylistResolution(uris, missing, ambiguous)
    }

    /** [name] with its accents joined to their letters: a Mac writes them apart, and native compares bytes. */
    private fun composed(name: String): String = Normalizer.normalize(name, Normalizer.Form.NFC)
}
