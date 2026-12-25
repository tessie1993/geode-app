package dev.geode.data

import android.app.Application
import android.content.SharedPreferences
import android.database.ContentObserver
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.widget.Toast
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys
import dev.geode.engine.bridge.LibraryNative
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import dev.geode.util.bestEffort
import dev.geode.util.setLocalSource
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.job
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.util.concurrent.atomic.AtomicInteger

/** Outcome of [MusicLibraryRepository.importPlaylistFile], shown to the user as a single result. */
sealed interface PlaylistImportResult {
    data class Imported(
        val name: String,
        val addedCount: Int,
        val unresolvedCount: Int,
        val ambiguousCount: Int,
    ) : PlaylistImportResult

    /** [why] is a diagnostic for logs, not shown to the user; the screen always shows one generic message. */
    data class Failed(
        val why: String,
    ) : PlaylistImportResult
}

data class LibraryState(
    val tracks: List<LibraryTrack> = emptyList(),
    val playlists: List<MusicPlaylist> = emptyList(),
    val smartPlaylists: List<SmartPlaylist> = emptyList(),
)

/**
 * The library's tracks by uri, built on [compute] and only when the tracks themselves changed: a folder scan publishes
 * a library per batch, and every playlist edit publishes one with the same tracks.
 */
internal fun Flow<LibraryState>.trackOverrides(compute: CoroutineDispatcher = Dispatchers.Default): Flow<Map<String, LibraryTrack>> =
    map { it.tracks }
        .distinctUntilChanged { old, new -> old === new }
        .map { tracks -> tracks.associateBy { it.uri } }
        .flowOn(compute)

/**
 * One rescan per burst of MediaStore changes: a scan of a folder notifies once per file, and each
 * rescan is a whole query, so the library waits until the collection has been quiet for [quietMs].
 */
@OptIn(FlowPreview::class)
internal fun Flow<Unit>.libraryRescans(quietMs: Long = RESCAN_QUIET_MS): Flow<Unit> = debounce(quietMs)

private const val RESCAN_QUIET_MS = 1_000L

internal const val KEY_ROOTS = "roots"

/**
 * What a folder scan takes from a documents provider, which is another app and may list anything:
 * at most [perDirectory] entries of one folder, [visited] entries in all and [kept] audio files. A
 * scan that meets one of them stops there and says so ([walkTreeBounded] answers true).
 */
internal data class TreeScanLimits(
    val perDirectory: Int = 10_000,
    val visited: Int = 100_000,
    val kept: Int = 50_000,
)

/** One row of a folder listing: [mimeType] is null for a folder, as `DocumentFile.getType` has it. */
internal class TreeEntry(
    val documentId: String,
    val name: String?,
    val mimeType: String?,
    val isDirectory: Boolean,
)

/** A folder's first rows; [truncated] when the provider had more than were asked for. */
internal class TreeListing(
    val entries: List<TreeEntry>,
    val truncated: Boolean,
)

/**
 * Walks the tree under [rootId] within [limits], handing each audio file to [keep] as it is found, so
 * nothing but the folders on the current path is held. [list] reads at most `max` rows of a folder,
 * [actions] says what each row is (`LibraryNative.trackWalkActions`, which also bounds the depth),
 * and [isActive] is asked between rows. True when a limit cut the walk short.
 */
internal fun walkTreeBounded(
    rootId: String,
    limits: TreeScanLimits,
    isActive: () -> Boolean,
    list: (documentId: String, max: Int) -> TreeListing,
    actions: (entries: List<TreeEntry>, parentDepth: Int) -> IntArray,
    keep: (TreeEntry) -> Unit,
): Boolean {
    var visited = 0
    var kept = 0
    var partial = false

    fun walk(
        documentId: String,
        depth: Int,
    ) {
        val room = minOf(limits.perDirectory, limits.visited - visited)
        if (room <= 0) {
            partial = true
            return
        }
        val listing = list(documentId, room)
        // take: a lister that returned more than it was asked for is still held to the limit.
        val entries = listing.entries.take(room)
        if (listing.truncated || entries.size < listing.entries.size) partial = true
        visited += entries.size
        val what = actions(entries, depth)
        entries.forEachIndexed { at, entry ->
            if (kept >= limits.kept) {
                // Full with rows still unread: whatever they are, the scan did not see them.
                partial = true
                return
            }
            if (!isActive()) return
            when (what.getOrNull(at)) {
                LibraryNative.WALK_DESCEND -> walk(entry.documentId, depth + 1)
                LibraryNative.WALK_KEEP_AUDIO -> {
                    kept++
                    keep(entry)
                }
            }
        }
    }
    walk(rootId, 0)
    return partial
}

/** The music folders saved in `geode-library`, for a caller with no repository at hand. */
internal fun savedMusicFolders(context: android.content.Context): Set<String> =
    context
        .getSharedPreferences(GeodePrefsFiles.LIBRARY, android.content.Context.MODE_PRIVATE)
        .getStringSet(KEY_ROOTS, emptySet())
        .orEmpty()

internal val MEDIA_ROOTS_PREF_KEYS =
    prefKeys(GeodePrefsFiles.LIBRARY) {
        device(PrefType.STRING_SET, KEY_ROOTS)
    }

// The tags rawFor asks the reader for, in the order native's `geode_track_tag_fallbacks` takes them.
private val RAW_TAGS =
    intArrayOf(
        android.media.MediaMetadataRetriever.METADATA_KEY_TITLE,
        android.media.MediaMetadataRetriever.METADATA_KEY_ARTIST,
        android.media.MediaMetadataRetriever.METADATA_KEY_ALBUM,
        android.media.MediaMetadataRetriever.METADATA_KEY_GENRE,
        android.media.MediaMetadataRetriever.METADATA_KEY_YEAR,
        android.media.MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER,
    )

@OptIn(ExperimentalCoroutinesApi::class)
internal class MusicLibraryRepository(
    private val application: Application,
    private val libraryPrefs: SharedPreferences,
    private val scope: CoroutineScope,
    private val playlistEdits: CoroutineDispatcher = Dispatchers.IO.limitedParallelism(1),
) : LibraryRepository {
    private val trackLibrary = TrackLibrary(application)
    private val musicPlaylists = MusicPlaylistStore(application)
    private val smartPlaylists = SmartPlaylistStore(application)
    private val settledTitles by lazy { SettledTitles(application) }

    private val _library = MutableStateFlow(LibraryState())
    override val library: StateFlow<LibraryState> = _library

    override val trackOverrides: StateFlow<Map<String, LibraryTrack>> =
        _library.trackOverrides().stateIn(scope, SharingStarted.Eagerly, emptyMap())

    fun refresh() {
        // In the playlist edits' lane: a list read before an edit can then never be published after it.
        scope.launch(playlistEdits) {
            val playlists = musicPlaylists.list()
            val smart = smartPlaylists.list()
            // Published here and not from another thread, which would let an edit in between. The tracks are read
            // and published under writeTracks' lock, so an import that wrote first is in them, not lost to them.
            synchronized(trackLibrary) {
                val tracks = trackLibrary.list()
                _library.update { it.copy(tracks = tracks, playlists = playlists, smartPlaylists = smart) }
            }
        }
    }

    /** What the tag reader and the platform say about one file; native's fallback chain turns it into a track. */
    private class RawFile(
        val uri: String,
        val tags: Array<String?>,
        val displayName: String,
        val sizeBytes: Long,
        val lastPathSegment: String?,
        /** False when the file did not open, so its missing tags say nothing. */
        val opened: Boolean,
    )

    private val _deviceTracks = MutableStateFlow<List<DeviceTrack>>(emptyList())

    override val deviceTracks: StateFlow<List<DeviceTrack>> = _deviceTracks

    private val _deviceTracksLoaded = MutableStateFlow(false)

    /**
     * False until the first MediaStore query has answered. [deviceTracks] starts empty, and an
     * empty list before the query is "not read yet", not "no music": the library's empty state
     * (Rescan, choose a folder, listen to another app) waits for this.
     */
    override val deviceTracksLoaded: StateFlow<Boolean> = _deviceTracksLoaded

    private val libraryPrefsStore = LibraryPrefsStore(libraryPrefs)

    private val _minTrackSeconds = MutableStateFlow(libraryPrefsStore.minTrackSeconds())

    /** Settings › Library folders' "Hide tracks shorter than"; see [dev.geode.data.MinTrackLength]. */
    override val minTrackSeconds: StateFlow<Int> = _minTrackSeconds

    override fun setMinTrackSeconds(seconds: Int) {
        libraryPrefsStore.setMinTrackSeconds(seconds)
        _minTrackSeconds.value = libraryPrefsStore.minTrackSeconds()
        refreshDeviceTracks()
    }

    private val _hiddenShortTracks = MutableStateFlow(0)

    override val hiddenShortTracks: StateFlow<Int> = _hiddenShortTracks

    // The newest scan asked for; scans run side by side, and one asked for earlier may finish later.
    private val deviceScans = AtomicInteger()

    override fun refreshDeviceTracks() {
        val scanId = deviceScans.incrementAndGet()
        scope.launch(Dispatchers.IO) {
            val scan = DeviceTrackQuery.scan(application, _minTrackSeconds.value)
            // Checked and published under one lock: a scan published after a newer one is stale.
            synchronized(deviceScans) {
                if (scanId != deviceScans.get()) return@launch
                _deviceTracks.value = scan.tracks
                _hiddenShortTracks.value = scan.hiddenShort
                _deviceTracksLoaded.value = true
            }
        }
    }

    /**
     * A file MediaStore indexes while the app runs (a download, a copy over USB, a scan finishing)
     * reaches the library without a restart: every change to the audio collection queues a rescan,
     * one per burst ([libraryRescans]). Ends with [scope], which unregisters the observer.
     */
    init {
        scope.launch { mediaStoreChanges().libraryRescans().collect { refreshDeviceTracks() } }
    }

    private fun mediaStoreChanges(): Flow<Unit> =
        callbackFlow {
            val observer =
                object : ContentObserver(Handler(Looper.getMainLooper())) {
                    override fun onChange(selfChange: Boolean) {
                        trySend(Unit)
                    }
                }
            val resolver = application.contentResolver
            resolver.registerContentObserver(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, true, observer)
            awaitClose { resolver.unregisterContentObserver(observer) }
        }

    private fun rawFor(uri: Uri): RawFile {
        // title, artist, album, genre, year, track number: as the reader gave them, null for none.
        val tags = arrayOfNulls<String>(RAW_TAGS.size)
        var opened = false
        runCatching {
            val r = android.media.MediaMetadataRetriever()
            try {
                r.setLocalSource(application, uri)
                RAW_TAGS.forEachIndexed { at, key -> tags[at] = r.extractMetadata(key) }
                opened = true
            } finally {
                bestEffort(TAG, "r.release()") { r.release() }
            }
        }
        val openable = openableInfoFor(uri)
        return RawFile(uri.toString(), tags, openable.first, openable.second, uri.lastPathSegment, opened)
    }

    private fun openableInfoFor(uri: Uri): Pair<String, Long> =
        runCatching {
            val cols = arrayOf(android.provider.OpenableColumns.DISPLAY_NAME, android.provider.OpenableColumns.SIZE)
            application
                .contentResolver
                .query(uri, cols, null, null, null)
                ?.use { c ->
                    if (!c.moveToFirst()) return@use null
                    val ni = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                    val si = c.getColumnIndex(android.provider.OpenableColumns.SIZE)
                    val name = if (ni >= 0 && !c.isNull(ni)) c.getString(ni).orEmpty() else ""
                    val size = if (si >= 0 && !c.isNull(si)) c.getLong(si) else 0L
                    name to size
                }
        }.getOrNull() ?: ("" to 0L)

    /** One track per file, the whole batch in one native call (`core/library/TrackRules`, `tagFallbacks`). */
    private fun libraryTracksFor(files: List<RawFile>): List<LibraryTrack> {
        if (files.isEmpty()) return emptyList()
        val cells =
            files.flatMap { f -> f.tags.toList() + listOf(f.uri, f.displayName, f.lastPathSegment) }
        return TrackWire.tracks(
            LibraryNative.trackTagFallbacks(
                cells.toTypedArray(),
                files.map { it.sizeBytes }.toLongArray(),
                application.getString(dev.geode.R.string.library_untitled_track),
            ),
        )
    }

    override fun importTracks(uris: List<Uri>) {
        if (uris.isEmpty()) return
        scope.launch(Dispatchers.IO) {
            val files =
                uris.map { uri ->
                    application.contentResolver.persistGrant(uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    // Taken separately: a picker that granted read only would otherwise refuse both flags.
                    application.contentResolver.persistGrant(uri, android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    rawFor(uri)
                }
            val tracks = libraryTracksFor(files)
            if (tracks.isNotEmpty()) writeTracks { it.addAll(tracks) }
        }
    }

    fun trackOverride(uri: String): LibraryTrack? = _library.value.tracks.firstOrNull { it.uri == uri }

    override suspend fun trackInfoFor(uriStr: String): LibraryTrack =
        trackOverride(uriStr) ?: withContext(Dispatchers.IO) { readTrack(uriStr) }

    /** The track as its file has it now, whatever the library holds. */
    private fun readTrack(uri: String): LibraryTrack =
        libraryTracksFor(listOf(rawFor(Uri.parse(uri)))).firstOrNull()
            ?: LibraryTrack(uri = uri, title = application.getString(dev.geode.R.string.library_untitled_track))

    override fun saveTrackInfo(
        uri: String,
        title: String,
        artist: String,
        album: String,
        genre: String,
        year: Int,
        trackNo: Int,
        comment: String,
    ) {
        scope.launch(Dispatchers.IO) { writeTracks { it.updateMetadata(uri, title, artist, album, genre, year, trackNo, comment) } }
    }

    /**
     * Writes the track library and publishes the list it wrote under one lock, so writes on different
     * threads publish in the order they wrote and an older list never replaces a newer one.
     */
    private fun writeTracks(write: (TrackLibrary) -> List<LibraryTrack>?) {
        synchronized(trackLibrary) {
            write(trackLibrary)?.let { merged -> _library.update { it.copy(tracks = merged) } }
        }
    }

    // One tag write at a time: TagLib moves the audio in place, and two of them in one file would tear it.
    private val tagWrites = Mutex()

    /**
     * Writes the edit into the audio file itself; see [TagWriteOutcome] for the result. Only what differs from the
     * file as Android's reader shows it is handed on: that reader gives one artist or genre of a file that holds
     * several, and writing it back would drop the rest. A field blank both here and in the library is one the library
     * never had, not one the user cleared, so the file keeps its own.
     */
    override suspend fun writeTrackInfo(
        uri: String,
        title: String,
        artist: String,
        album: String,
        genre: String,
        year: Int,
        trackNo: Int,
        comment: String,
    ): TagWriteOutcome =
        withContext(Dispatchers.IO) {
            tagWrites.withLock {
                val inFile = readTrack(uri)
                val held = trackOverride(uri) ?: inFile
                val edit =
                    TrackTagEdit(
                        title = title.takeUnless { it.isBlank() || it == inFile.title },
                        artist = changed(artist, held.artist, inFile.artist),
                        album = changed(album, held.album, inFile.album),
                        genre = changed(genre, held.genre, inFile.genre),
                        // No reader here gives the comment: native compares it with the file's.
                        comment = comment.takeUnless { it.isBlank() && held.comment.isBlank() },
                        year = year.takeUnless { it == inFile.year || (it <= 0 && held.year <= 0) },
                        track = trackNo.takeUnless { it == inFile.trackNo || (it <= 0 && held.trackNo <= 0) },
                    )
                NativeTags.write(application.contentResolver, Uri.parse(uri), edit)
            }
        }

    private fun changed(
        text: String,
        held: String,
        inFile: String,
    ): String? = text.takeUnless { it == inFile || (it.isBlank() && held.isBlank()) }

    /** Reads the files whose saved title looks like an id again, each until its file has no better one ([SettledTitles]). */
    fun refreshNumericTitles() {
        scope.launch(Dispatchers.IO) {
            // From the file, not [library]: at start-up nothing is published yet.
            val held = trackLibrary.list()
            val flags = LibraryNative.trackTitleRefresh(held.flatMap { listOf(it.title, it.artist) }.toTypedArray())
            val numeric = held.filterIndexed { at, _ -> flags.getOrNull(at) == 1 }
            val files =
                settledTitles
                    .unsettled(numeric)
                    .mapNotNull { runCatching { rawFor(Uri.parse(it.uri)) }.getOrNull() }
                    // With neither, the "title" would be made up from the uri: no read at all.
                    .filter { !it.tags[0].isNullOrBlank() || it.displayName.isNotBlank() }
            val fresh = libraryTracksFor(files).map { TrackLibrary.Fresh(it.uri, it.title, it.artist) }
            if (fresh.isEmpty()) return@launch
            var after: List<LibraryTrack>? = null
            writeTracks { library -> library.applyFreshTitles(fresh).also { after = it } }
            after?.let { settledTitles.settle(numeric, files.filter { f -> f.opened }.map { f -> f.uri }, it) }
        }
    }

    private val _mediaRoots =
        MutableStateFlow<Set<String>>(libraryPrefs.getStringSet(KEY_ROOTS, emptySet()) ?: emptySet())

    override val mediaRoots: StateFlow<Set<String>> = _mediaRoots

    private val _libraryScanning = MutableStateFlow(false)
    private val scansRunning = AtomicInteger(0)

    // The count and the flag change together, or one scan's end could clear the flag another just set.
    private fun scanCount(delta: Int) = synchronized(scansRunning) { _libraryScanning.value = scansRunning.addAndGet(delta) > 0 }

    private suspend fun <T> scanning(block: suspend () -> T): T {
        scanCount(+1)
        try {
            return block()
        } finally {
            scanCount(-1)
        }
    }

    override val libraryScanning: StateFlow<Boolean> = _libraryScanning

    private val _libraryScanPartial = MutableStateFlow(false)

    /** True when the last folder scan met a [TreeScanLimits] cap and left part of a folder out. */
    val libraryScanPartial: StateFlow<Boolean> = _libraryScanPartial

    override fun importFolder(treeUri: Uri) {
        application.contentResolver.persistGrant(treeUri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
        _mediaRoots.update { it + treeUri.toString() }
        libraryPrefs.edit().putStringSet(KEY_ROOTS, _mediaRoots.value).apply()
        scope.launch(Dispatchers.IO) {
            scanning { reportScan(scanTreeBlocking(treeUri)) }
        }
    }

    /** A scan that stopped at a cap added only part of the folder; the user is told, once per scan. */
    private suspend fun reportScan(outcome: ScanOutcome) {
        _libraryScanPartial.value = outcome == ScanOutcome.PARTIAL
        val message =
            when (outcome) {
                ScanOutcome.COMPLETE -> return
                ScanOutcome.PARTIAL -> dev.geode.R.string.library_scan_partial
                ScanOutcome.FAILED -> dev.geode.R.string.library_scan_failed
            }
        withContext(Dispatchers.Main) {
            Toast.makeText(application, message, Toast.LENGTH_LONG).show()
        }
    }

    override fun removeMediaRoot(uriStr: String) {
        _mediaRoots.update { it - uriStr }
        libraryPrefs.edit().putStringSet(KEY_ROOTS, _mediaRoots.value).apply()
        scope.launch(Dispatchers.IO) {
            // The folder's tracks are document uris built from its tree; without the grant they are dead rows.
            writeTracks { it.removeUnderTree(uriStr) }
            // Gives back the grant importFolder took, unless the preset or Record folder is this one too.
            if (uriStr !in keptFolders(application)) {
                application.contentResolver.releaseGrant(Uri.parse(uriStr), android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
    }

    override fun rescanMediaRoots() {
        if (_libraryScanning.value) return
        scope.launch(Dispatchers.IO) {
            scanning {
                var worst = ScanOutcome.COMPLETE
                for (root in _mediaRoots.value) {
                    worst = maxOf(worst, scanTreeBlocking(Uri.parse(root)))
                }
                reportScan(worst)
            }
        }
    }

    /**
     * Walks a picked folder within [TreeScanLimits], one metadata read per audio file, writing the
     * tracks [SCAN_BATCH] at a time. The listing and the reads are blocking calls into another app,
     * so the walk asks its job between entries and cancels the query it is waiting on: once the
     * session's scope is cancelled it stops, and writes nothing more.
     */
    private suspend fun scanTreeBlocking(treeUri: Uri): ScanOutcome =
        coroutineScope {
            val job = coroutineContext.job
            val signal = CancellationSignal()
            // Unconfined: the signal is cancelled on the cancelling thread, while this one is inside a query.
            val watch =
                launch(Dispatchers.Unconfined) {
                    try {
                        awaitCancellation()
                    } finally {
                        signal.cancel()
                    }
                }
            val found = ArrayList<RawFile>(SCAN_BATCH)
            val root = treeUri.toString()

            fun flush() {
                if (!job.isActive) return
                val tracks = libraryTracksFor(found)
                found.clear()
                // Asked under the write lock: a folder removed mid-scan takes its tracks with it
                // (removeMediaRoot), and a batch still in hand must not put them back.
                if (tracks.isNotEmpty()) writeTracks { if (root in _mediaRoots.value) it.addAll(tracks) else null }
            }

            val outcome =
                runCatching {
                    walkTreeBounded(
                        rootId = treeRootId(treeUri),
                        limits = TreeScanLimits(),
                        isActive = { job.isActive },
                        list = { documentId, max -> listChildren(treeUri, documentId, max, signal) },
                        // One native call per folder listing says what each entry is (`core/library/TrackRules`, `walkAction`).
                        actions = { entries, depth ->
                            LibraryNative.trackWalkActions(
                                Array(entries.size) { entries[it].name },
                                Array(entries.size) { entries[it].mimeType },
                                IntArray(entries.size) { if (entries[it].isDirectory) 1 else 0 },
                                depth,
                            )
                        },
                        keep = { entry ->
                            found += rawFor(DocumentsContract.buildDocumentUriUsingTree(treeUri, entry.documentId))
                            if (found.size >= SCAN_BATCH) flush()
                        },
                    )
                }.fold(
                    onSuccess = { partial -> if (partial) ScanOutcome.PARTIAL else ScanOutcome.COMPLETE },
                    onFailure = { ScanOutcome.FAILED },
                )
            watch.cancel()
            // Outside the runCatching above, which would swallow the cancellation.
            job.ensureActive()
            flush()
            outcome
        }

    private enum class ScanOutcome { COMPLETE, PARTIAL, FAILED }

    /** The document a picked tree uri stands for, as `DocumentFile.fromTreeUri` reads it. */
    private fun treeRootId(treeUri: Uri): String =
        if (DocumentsContract.isDocumentUri(application, treeUri)) {
            DocumentsContract.getDocumentId(treeUri)
        } else {
            DocumentsContract.getTreeDocumentId(treeUri)
        }

    /** The first [max] children of a folder, read row by row: the provider's cursor is never copied whole. */
    private fun listChildren(
        treeUri: Uri,
        documentId: String,
        max: Int,
        signal: CancellationSignal,
    ): TreeListing {
        val entries = ArrayList<TreeEntry>()
        var truncated = false
        application.contentResolver
            .query(DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, documentId), CHILD_COLUMNS, null, null, null, signal)
            ?.use { c ->
                // Rows are counted as read, so one without an id (it cannot be opened or entered) still spends the limit.
                var read = 0
                while (read < max && c.moveToNext()) {
                    read++
                    val id = c.getString(0)
                    val mime = c.getString(2)
                    val directory = mime == DocumentsContract.Document.MIME_TYPE_DIR
                    if (id != null) entries += TreeEntry(id, c.getString(1), mime.takeUnless { directory }, directory)
                }
                truncated = read >= max && c.moveToNext()
            }
        return TreeListing(entries, truncated)
    }

    /**
     * Every playlist edit runs here, one at a time and in the order it was asked for: each one
     * reads the playlist folder, fsyncs a file and reads the folder again for the screen, which is
     * too much for the main thread a tap arrives on. One lane keeps "create, then add" in order.
     */
    private fun editPlaylists(edit: () -> Unit) {
        scope.launch(playlistEdits) {
            edit()
            val playlists = musicPlaylists.list()
            _library.update { it.copy(playlists = playlists) }
        }
    }

    private fun editSmartPlaylists(edit: () -> Unit) {
        scope.launch(playlistEdits) {
            edit()
            val smart = smartPlaylists.list()
            _library.update { it.copy(smartPlaylists = smart) }
        }
    }

    /**
     * A new playlist holding [uris] (each once, in order), written as one file however many there are; a name whose
     * file is already taken gets a free one (native's rule, `MusicPlaylistStore.create`).
     */
    override fun createMusicPlaylist(
        name: String,
        uris: List<String>,
    ) = editPlaylists { musicPlaylists.create(name, uris) }

    override fun renameMusicPlaylist(
        oldName: String,
        newName: String,
    ) = editPlaylists { musicPlaylists.rename(oldName, newName.trim()) }

    override fun moveMusicPlaylistTrack(
        name: String,
        from: Int,
        to: Int,
    ) = editPlaylists { musicPlaylists.move(name, from, to) }

    override fun deleteMusicPlaylist(name: String) = editPlaylists { musicPlaylists.delete(name) }

    override fun addTrackToPlaylist(
        playlist: String,
        uri: String,
    ) = editPlaylists { musicPlaylists.addTrack(playlist, uri) }

    override fun removeTrackFromPlaylist(
        playlist: String,
        uri: String,
    ) = editPlaylists { musicPlaylists.removeTrack(playlist, uri) }

    override fun saveSmartPlaylist(playlist: SmartPlaylist) = editSmartPlaylists { smartPlaylists.save(playlist) }

    override fun deleteSmartPlaylist(name: String) = editSmartPlaylists { smartPlaylists.delete(name) }

    /**
     * Reads an M3U/PLS/XSPF file the user picked, resolves its entries against the imported
     * library and the device's tracks by file name, and creates a new playlist from whatever matched. Entries that name a
     * file nothing in the library has stay unresolved and are only reported, never guessed at.
     */
    override suspend fun importPlaylistFile(uri: Uri): PlaylistImportResult =
        withContext(Dispatchers.IO) {
            val fileName = openableInfoFor(uri).first.ifBlank { uri.lastPathSegment.orEmpty() }
            val text =
                runCatching {
                    application.contentResolver.openInputStream(uri)?.use(ReadCap.PLAYLIST::text)
                }.getOrNull()
            if (text == null) {
                return@withContext PlaylistImportResult.Failed("could not open the picked file")
            }
            when (val parsed = PlaylistFormats.parse(fileName, text)) {
                is PlaylistParse.Unreadable -> PlaylistImportResult.Failed(parsed.why)
                is PlaylistParse.Parsed -> {
                    val device =
                        if (_deviceTracksLoaded.value) {
                            _deviceTracks.value
                        } else {
                            DeviceTrackQuery.scan(application, _minTrackSeconds.value).tracks
                        }
                    val resolution =
                        PlaylistFormats.resolve(parsed.entries, PlaylistFormats.candidates(_library.value.tracks, device))
                            ?: return@withContext PlaylistImportResult.Failed("could not match the entries")
                    val untitled = application.getString(dev.geode.R.string.playlist_untitled)
                    // In the edits' lane, so the free name it picks is still free when it is written.
                    val name =
                        withContext(playlistEdits) {
                            val free = musicPlaylists.importPlaylist(parsed.name, fileName, untitled, resolution.uris)
                            val playlists = musicPlaylists.list()
                            _library.update { it.copy(playlists = playlists) }
                            free
                        } ?: return@withContext PlaylistImportResult.Failed("could not write the playlist")
                    PlaylistImportResult.Imported(
                        name = name,
                        addedCount = resolution.uris.size,
                        unresolvedCount = resolution.missing.size,
                        ambiguousCount = resolution.ambiguous.size,
                    )
                }
            }
        }
}

private const val TAG = "MusicLibraryRepository"

/** Audio files read before their tracks are written: one native call and one library write per batch. */
private const val SCAN_BATCH = 256

private val CHILD_COLUMNS =
    arrayOf(
        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        DocumentsContract.Document.COLUMN_MIME_TYPE,
    )
