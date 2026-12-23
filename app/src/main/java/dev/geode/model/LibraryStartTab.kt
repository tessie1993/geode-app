package dev.geode.model

/**
 * The page Library opens on (Settings › Watermark & buttons › Library): [HOME] is its categories over what was played last.
 * Duplicates is not offered: it is a clean-up page, not a way into the music.
 */
enum class LibraryStartTab {
    HOME,
    TRACKS,
    ALBUMS,
    ARTISTS,
    FOLDERS,
    PLAYLISTS,
    ;

    companion object {
        fun fromName(name: String?): LibraryStartTab = entries.firstOrNull { it.name == name } ?: HOME
    }
}
