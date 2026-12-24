package dev.geode.data

import android.content.Context
import dev.geode.model.LibraryTrack
import java.io.File

/**
 * The tracks whose title looks like an id and whose file, once read again, had no better one. Without it every
 * such file (a folder of "0001.mp3") was opened again each time the app was, for the same answer. One uri per
 * line, only of tracks the library still holds, out of the backup: losing it costs one more read of each file.
 */
internal class SettledTitles(
    private val file: File,
) {
    constructor(context: Context) : this(File(context.noBackupFilesDir, FILE))

    private fun read(): Set<String> =
        runCatching {
            val text = if (file.exists()) StoreFile.TRACKS.text(file) else ""
            text.lines().filterTo(HashSet()) { it.isNotEmpty() }
        }.getOrDefault(HashSet())

    /** The tracks of [numeric] whose file is still to be read. */
    fun unsettled(numeric: List<LibraryTrack>): List<LibraryTrack> {
        if (numeric.isEmpty()) return numeric
        val settled = read()
        return numeric.filter { it.uri !in settled }
    }

    /**
     * Settles each of the [read] uris whose title and artist are the same in [after], the library once the read
     * was applied, as in [numeric], the tracks that looked like ids before it.
     */
    fun settle(
        numeric: List<LibraryTrack>,
        read: List<String>,
        after: List<LibraryTrack>,
    ) {
        val before = numeric.associateBy { it.uri }
        val now = after.associateBy { it.uri }
        val same =
            read.filter { uri ->
                val was = before[uri]
                val held = now[uri]
                was != null && held != null && was.title == held.title && was.artist == held.artist
            }
        val settled = read()
        val next = settled.filterTo(LinkedHashSet<String>()) { it in before } + same
        if (next != settled) AtomicWrite.text(file, next.joinToString("\n"))
    }

    private companion object {
        const val FILE = "settled-titles.txt"
    }
}
