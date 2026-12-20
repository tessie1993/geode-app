package dev.geode.playback

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import dev.geode.R
import dev.geode.data.DeviceTrackQuery
import dev.geode.data.FavouritesStore
import dev.geode.data.HistoryStore
import dev.geode.data.MusicPlaylistStore
import dev.geode.data.TrackLibrary
import dev.geode.engine.bridge.TagsNative
import dev.geode.geodeContainer
import dev.geode.model.DeviceTrack

/**
 * The browse tree Android Auto and other browsers walk. Folder ids are fixed words or `<kind>/<name>`,
 * the name escaped ([folderId]) so it holds no `|`; a playable id is `<parentId>|<uri>` so the parent
 * list can be rebuilt when one of its rows is tapped.
 */
class LibraryTree internal constructor(
    private val context: Context,
    private val scan: (Context) -> List<Row>,
) {
    constructor(context: Context) : this(context, { buildTracks(it) })

    internal data class Row(
        val uri: String,
        val title: String,
        val artist: String,
        val album: String,
    )

    // tracks() used to re-run TrackLibrary + DeviceTrackQuery on every call, and children()/rowsFor()/
    // queueFor() each call it independently, so a single browse of e.g. an album folder scanned the
    // MediaStore several times over. Cache the merged row list per instance (this tree is built once in
    // PlaybackService.onCreate) for as long as a browse goes on: it is dropped when a browser re-enters at
    // the root ([invalidate]) and once nothing has read it for [TRACKS_HOLD_MS], so the whole library is
    // not held, growing stale, for the life of the service after one browse, voice search or queue end.
    @Volatile
    private var cachedTracks: List<Row>? = null

    private val releaser = Handler(Looper.getMainLooper())
    private val release = Runnable { cachedTracks = null }

    fun root(): MediaItem = folder(ROOT, context.getString(R.string.app_name), MediaMetadata.MEDIA_TYPE_FOLDER_MIXED)

    /** Coarse cache invalidation: called when a browser re-enters at the root. */
    fun invalidate() {
        releaser.removeCallbacks(release)
        cachedTracks = null
    }

    fun item(mediaId: String): MediaItem? =
        when {
            mediaId == ROOT -> root()
            mediaId in TOP_LEVEL -> topLevel().firstOrNull { it.mediaId == mediaId }
            mediaId.contains(SEPARATOR) -> playable(mediaId)
            else -> children(mediaId.substringBefore('/')).firstOrNull { it.mediaId == mediaId }
        }

    fun children(parentId: String): List<MediaItem> =
        when (parentId) {
            ROOT -> topLevel()
            ALBUMS -> groups(ALBUMS, tracks().map { it.album }, MediaMetadata.MEDIA_TYPE_ALBUM)
            ARTISTS -> groups(ARTISTS, tracks().map { it.artist }, MediaMetadata.MEDIA_TYPE_ARTIST)
            PLAYLISTS ->
                MusicPlaylistStore(context).list().map { folder(folderId(PLAYLISTS, it.name), it.name, MediaMetadata.MEDIA_TYPE_PLAYLIST) }
            else -> rowsIn(parentId).map { playable(parentId, it) }
        }

    /** The playable rows of [parentId]: empty for a folder of folders or an id the tree never hands out. */
    private fun rowsIn(parentId: String): List<Row> =
        when (parentId) {
            TRACKS -> tracks()
            FAVOURITES -> rowsFor(FavouritesStore(context.geodeContainer.prefsFiles.favourites).all())
            RECENT -> HistoryStore(context).recentlyPlayed(RECENT_LIMIT).map { Row(it.uri, it.title, it.artist, "") }
            else -> if ('/' in parentId) groupRows(parentId) else emptyList()
        }

    /** The playable rows of the folder a tapped id came from, and where the tapped one sits. */
    fun queueFor(mediaId: String): Pair<List<MediaItem>, Int>? {
        val parent = mediaId.substringBefore(SEPARATOR, "")
        if (parent.isEmpty()) return null
        val siblings = children(parent).filter { it.mediaMetadata.isPlayable == true }
        val index = siblings.indexOfFirst { it.mediaId == mediaId }
        // The app caps a tapped list at PlaybackQueue.MAX_QUEUE; a tap on "Tracks" in Android Auto
        // queued the whole library, which the session then rewrote to disk every few seconds.
        return if (index < 0) null else PlaybackQueue.around(siblings, index)
    }

    /**
     * Settings › Playback › At queue end › Play similar: tracks that share [uri]'s artist or album,
     * or sit in a playlist with it, shuffled and without [exclude]. The owner also named the record
     * label, but no tag reader keeps a label yet, so it is not matched.
     */
    fun similarTo(
        uri: String,
        exclude: Set<String>,
    ): List<MediaItem> {
        val rows = tracks()
        val last = rows.firstOrNull { it.uri == uri } ?: return emptyList()
        val playlistMates =
            MusicPlaylistStore(context)
                .list()
                .filter { uri in it.trackUris }
                .flatMapTo(HashSet()) { it.trackUris }
        return rows
            .filter { it.uri != uri && it.uri !in exclude && (last.sharesTagWith(it) || it.uri in playlistMates) }
            .shuffled()
            .take(SIMILAR_LIMIT)
            .map { playable(TRACKS, it) }
    }

    /**
     * The tracks a voice "play X" plays, best match first, as playable rows of [TRACKS]; empty when nothing
     * matches. The matching is native (`core/library/Search`); this only hands it the rows' tags.
     */
    fun search(request: VoiceSearch): List<MediaItem> {
        val asked = arrayOf(request.query, request.focus, request.artist, request.album, request.title)
        // A blank "play music" matches every track: the same cap as a tapped list.
        return nativeSearch(asked, PlaybackQueue.MAX_QUEUE).map { playable(TRACKS, it) }
    }

    /** The first [max] rows the native search finds for [asked] (query, focus, artist, album, title), best first. */
    private fun nativeSearch(
        asked: Array<String?>,
        max: Int,
    ): List<Row> {
        val rows = tracks()
        if (rows.isEmpty()) return emptyList()
        val cells = arrayOfNulls<ByteArray>(rows.size * 3)
        rows.forEachIndexed { i, row ->
            cells[i * 3] = row.title.encodeToByteArray()
            cells[i * 3 + 1] = row.artist.encodeToByteArray()
            cells[i * 3 + 2] = row.album.encodeToByteArray()
        }
        val out = IntArray(rows.size)
        val request = asked.map { it?.encodeToByteArray() }.toTypedArray()
        val count = TagsNative.librarySearch(cells, request, out).coerceIn(0, out.size)
        return (0 until minOf(count, max)).map { rows[out[it]] }
    }

    private fun Row.sharesTagWith(other: Row): Boolean {
        val sameArtist = artist.isNotBlank() && artist.equals(other.artist, ignoreCase = true)
        return sameArtist || (album.isNotBlank() && album.equals(other.album, ignoreCase = true))
    }

    /**
     * The row [mediaId] names in the folder it came from; null for a uri that folder does not list. Only that
     * one item is built. A search result is a library track, so it is looked up there rather than searched again.
     */
    fun playable(mediaId: String): MediaItem? {
        val parent = mediaId.substringBefore(SEPARATOR, "")
        val uri = mediaId.substringAfter(SEPARATOR, "")
        if (parent.isEmpty() || uri.isEmpty()) return null
        val rows = if (parent.startsWith("$SEARCH/")) tracks() else rowsIn(parent)
        return rows.firstOrNull { it.uri == uri }?.let { playable(parent, it) }
    }

    private fun topLevel(): List<MediaItem> =
        listOf(
            folder(TRACKS, context.getString(R.string.library_tab_tracks), MediaMetadata.MEDIA_TYPE_FOLDER_MIXED),
            folder(ALBUMS, context.getString(R.string.library_tab_albums), MediaMetadata.MEDIA_TYPE_FOLDER_ALBUMS),
            folder(ARTISTS, context.getString(R.string.library_tab_artists), MediaMetadata.MEDIA_TYPE_FOLDER_ARTISTS),
            folder(PLAYLISTS, context.getString(R.string.library_tab_playlists), MediaMetadata.MEDIA_TYPE_FOLDER_PLAYLISTS),
            folder(FAVOURITES, context.getString(R.string.auto_favourites), MediaMetadata.MEDIA_TYPE_FOLDER_MIXED),
            folder(RECENT, context.getString(R.string.auto_recently_played), MediaMetadata.MEDIA_TYPE_FOLDER_MIXED),
        )

    /**
     * Android Auto's and Assistant's search (`MediaLibrarySession.Callback.onSearch` /
     * `onGetSearchResult`): the library screen's own match (native, `core/library/Search`), so case and
     * accents never matter ("beyonce" finds "Beyoncé") and the best match comes first. Each result's
     * parent is `search/<query>`, so a tapped result plays the whole result list from that row,
     * the way a tapped row in a browsed folder does.
     */
    fun search(query: String): List<MediaItem> {
        val parent = searchParent(query)
        return searchRows(parent.substringAfter('/', "")).map { playable(parent, it) }
    }

    /** A blank query is no search: the native match would answer it with the whole library. */
    private fun searchRows(query: String): List<Row> =
        if (query.isBlank()) emptyList() else nativeSearch(arrayOf(query, null, null, null, null), SEARCH_LIMIT)

    private fun groupRows(parentId: String): List<Row> {
        val name = parentId.substringAfter('/', "")
        return when (parentId.substringBefore('/')) {
            SEARCH -> searchRows(name)
            ALBUMS -> tracks().filter { it.album == folderName(name) }
            ARTISTS -> tracks().filter { it.artist == folderName(name) }
            PLAYLISTS ->
                MusicPlaylistStore(context)
                    .list()
                    .firstOrNull { it.name == folderName(name) }
                    ?.trackUris
                    ?.let(::rowsFor)
                    .orEmpty()
            else -> emptyList()
        }
    }

    private fun groups(
        kind: String,
        names: List<String>,
        mediaType: Int,
    ): List<MediaItem> = names.distinct().sortedBy { it.lowercase() }.map { folder(folderId(kind, it), it, mediaType) }

    /** Memoised merge of device tracks and imported documents; Media3 calls its callbacks on its own executor. */
    private fun tracks(): List<Row> {
        val rows =
            cachedTracks ?: synchronized(this) {
                cachedTracks ?: scan(context).also { cachedTracks = it }
            }
        releaser.removeCallbacks(release)
        releaser.postDelayed(release, TRACKS_HOLD_MS)
        return rows
    }

    private fun rowsFor(uris: List<String>): List<Row> {
        val byUri = tracks().associateBy { it.uri }
        return uris.mapNotNull { uri -> byUri[uri] }
    }

    private fun playable(
        parentId: String,
        row: Row,
    ): MediaItem =
        MediaItem
            .Builder()
            .setMediaId("$parentId$SEPARATOR${row.uri}")
            .setUri(row.uri)
            .setMediaMetadata(
                MediaMetadata
                    .Builder()
                    .setTitle(row.title)
                    .setArtist(row.artist.ifBlank { null })
                    .setAlbumTitle(row.album.ifBlank { null })
                    .setIsBrowsable(false)
                    .setIsPlayable(true)
                    .setMediaType(MediaMetadata.MEDIA_TYPE_MUSIC)
                    .setExtras(MediaArtwork.embeddedArtExtras(row.uri))
                    .build(),
            ).build()

    private fun folder(
        id: String,
        title: String,
        mediaType: Int,
    ): MediaItem =
        MediaItem
            .Builder()
            .setMediaId(id)
            .setMediaMetadata(
                MediaMetadata
                    .Builder()
                    .setTitle(title)
                    .setIsBrowsable(true)
                    .setIsPlayable(false)
                    .setMediaType(mediaType)
                    .build(),
            ).build()

    companion object {
        const val ROOT = "root"
        const val TRACKS = "tracks"
        const val ALBUMS = "albums"
        const val ARTISTS = "artists"
        const val PLAYLISTS = "playlists"
        const val FAVOURITES = "favourites"
        const val RECENT = "recent"
        const val SEARCH = "search"
        private const val SEPARATOR = "|"
        private const val SEARCH_LIMIT = 50

        /**
         * `<kind>/<name>` with the name's `%` and `|` escaped, so a playable id under it still splits on its
         * first `|`. A name without either keeps the id it always had.
         */
        internal fun folderId(
            kind: String,
            name: String,
        ): String = "$kind/" + name.replace("%", "%25").replace(SEPARATOR, "%7C")

        /** The name [folderId] escaped. Every `%` in an escaped name starts `%25` or `%7C`, so the order is safe. */
        internal fun folderName(escaped: String): String = escaped.replace("%7C", SEPARATOR).replace("%25", "%")

        /** The id search results hang under; the separator is taken out so the id still splits. */
        private fun searchParent(query: String): String = "$SEARCH/" + query.replace(SEPARATOR, " ").trim()

        /** How long the scanned library is kept after its last read: a browse's taps apart, not the service's life. */
        internal const val TRACKS_HOLD_MS = 60_000L

        private const val RECENT_LIMIT = 50
        private const val SIMILAR_LIMIT = 50
        private val TOP_LEVEL = setOf(TRACKS, ALBUMS, ARTISTS, PLAYLISTS, FAVOURITES, RECENT)

        /** Device tracks first, then imported documents the MediaStore does not index; app-side title edits win. */
        private fun buildTracks(context: Context): List<Row> {
            val overrides = TrackLibrary(context).list().associateBy { it.uri }
            val device = DeviceTrackQuery.query(context).map { it.row(overrides) }
            val seen = device.mapTo(HashSet()) { it.uri }
            val imported = overrides.values.filter { it.uri !in seen }.map { Row(it.uri, it.title, it.artist, it.album) }
            return device + imported
        }

        private fun DeviceTrack.row(overrides: Map<String, dev.geode.model.LibraryTrack>): Row {
            val stored = overrides[uri]
            return Row(
                uri,
                stored?.title?.ifBlank { null } ?: title,
                stored?.artist?.ifBlank { null } ?: artist,
                stored?.album?.ifBlank { null } ?: album,
            )
        }
    }
}
