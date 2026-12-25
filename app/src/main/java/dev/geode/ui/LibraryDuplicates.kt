package dev.geode.ui

import dev.geode.model.DeviceTrack
import kotlin.math.abs

data class DuplicateGroup(
    val title: String,
    val artist: String,
    val tracks: List<DeviceTrack>,
) {
    /**
     * The group's LazyColumn key. Title and artist alone are not unique: one song can split into two groups
     * when its copies differ in length by more than the slack (an album cut and a radio edit, each duplicated),
     * and two keys alike crash the list. A track sits in exactly one group, so its first track's uri is unique
     * and stays put while the list recomposes; the prefix keeps it apart from the track rows, keyed by bare uri.
     */
    val key: String get() = "group:" + tracks.first().uri
}

/** Tracks that look like the same recording: same title and artist once normalised, and lengths within two seconds. */
object LibraryDuplicates {
    private const val DURATION_SLACK_MS = 2_000L

    fun find(tracks: List<DeviceTrack>): List<DuplicateGroup> =
        tracks
            .groupBy { normalise(it.title) to normalise(it.artist) }
            .values
            .flatMap { same -> splitByDuration(same.sortedBy { it.durationMs }) }
            .filter { it.size > 1 }
            .map { group -> DuplicateGroup(group.first().title, group.first().artist, group.sortedBy { it.folder }) }
            .sortedBy { it.title.lowercase() }

    private fun splitByDuration(sorted: List<DeviceTrack>): List<List<DeviceTrack>> {
        val groups = ArrayList<MutableList<DeviceTrack>>()
        for (track in sorted) {
            val open = groups.lastOrNull()
            if (open != null && abs(open.last().durationMs - track.durationMs) <= DURATION_SLACK_MS) {
                open += track
            } else {
                groups += mutableListOf(track)
            }
        }
        return groups
    }

    internal fun normalise(text: String): String =
        text
            .lowercase()
            .replace(COPY_NUMBER, " ")
            .replace(NOISE, " ")
            .replace(SPACES, " ")
            .trim()
            // A title of signs alone ("!!!") is still a title.
            .ifEmpty { text.trim().lowercase() }

    /** "Song (1)": the number a download or a file manager puts after a copy's name. */
    private val COPY_NUMBER = Regex("""[\[(]\d{1,2}[\])]\s*$""")

    // The words in brackets stay: "Song (Instrumental)" is another recording, and each row here offers Delete.
    private val NOISE = Regex("""[^\p{L}\p{N}\s]""")
    private val SPACES = Regex("""\s+""")
}
