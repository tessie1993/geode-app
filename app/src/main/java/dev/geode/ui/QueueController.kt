package dev.geode.ui

import android.app.Application
import android.net.Uri
import androidx.core.net.toUri
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import dev.geode.data.MediaStoreSource
import dev.geode.engine.bridge.GeodeNative
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import dev.geode.model.OpenedAudio
import dev.geode.model.QueueTrack
import dev.geode.model.QueueUiState
import dev.geode.playback.MediaArtwork
import dev.geode.playback.PlaybackQueue
import dev.geode.playback.QueueOps
import dev.geode.playback.setPlayOrder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

data class AbLoop(
    val startMs: Long,
    val endMs: Long? = null,
)

internal class QueueController(
    private val application: Application,
    private val mediaStore: MediaStoreSource,
    private val host: Host,
) {
    interface Host {
        val player: Player
        val libraryTracks: List<LibraryTrack>
        val deviceTracks: List<DeviceTrack>

        fun onQueueStarted(startUri: Uri)

        fun skipFaded(action: () -> Unit)

        fun refreshUi()
    }

    private val player: Player get() = host.player

    private val _queue = MutableStateFlow(QueueUiState())
    val queue: StateFlow<QueueUiState> = _queue

    private val _abLoop = MutableStateFlow<AbLoop?>(null)
    val abLoop: StateFlow<AbLoop?> = _abLoop

    private var lastBrowseContext: List<QueueTrack> = emptyList()

    // Host exposes no coroutine scope, so title resolution owns a small IO scope of its own,
    // cancelled in release().
    private val resolveScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    // Bumped by every open()/playFrom() so a title resolution batch from a superseded call can
    // detect it is stale and skip applying its results.
    private var openGeneration = 0

    // Starts true so the first poll publishes whatever the process-wide player already holds.
    private var queueStale = true

    /**
     * Marks the queue stale only when the player says its contents, order or position changed.
     * It only sets a flag: a title resolution batch replaces items one by one, and rebuilding the
     * whole queue for each of those events would cost more than the poll this replaced.
     * Repeat mode is left out because [playOrder] ignores it.
     */
    private val queueListener =
        object : Player.Listener {
            override fun onEvents(
                player: Player,
                events: Player.Events,
            ) {
                val changed =
                    events.containsAny(
                        Player.EVENT_TIMELINE_CHANGED,
                        Player.EVENT_MEDIA_ITEM_TRANSITION,
                        Player.EVENT_SHUFFLE_MODE_ENABLED_CHANGED,
                    )
                if (changed) queueStale = true
            }
        }

    init {
        player.addListener(queueListener)
    }

    /** Detaches from the player, which outlives this controller's session. */
    fun release() {
        player.removeListener(queueListener)
        resolveScope.cancel()
    }

    fun playTrack(uri: String) = playFrom(PlaybackQueue.contextFor(uri, lastBrowseContext, host.deviceTracks, host.libraryTracks), uri)

    fun playFrom(
        tracks: List<QueueTrack>,
        startUri: String,
    ) {
        val window = PlaybackQueue.window(tracks, startUri)
        if (window.tracks.isEmpty()) return
        lastBrowseContext = tracks
        val generation = ++openGeneration
        val unresolved = mutableListOf<Uri>()
        val known = knownTracks()
        val items =
            window.tracks.map { track ->
                if (track.title.isNotBlank()) {
                    mediaItemFor(track)
                } else {
                    val uri = track.uri.toUri()
                    val quick = quickMediaItem(uri, known)
                    if (quick.unresolved) unresolved += uri
                    quick.item
                }
            }
        player.setMediaItems(items, window.startIndex, 0L)
        player.prepare()
        player.play()
        host.onQueueStarted(window.tracks[window.startIndex].uri.toUri())
        if (unresolved.isNotEmpty()) resolveTitlesAsync(unresolved, generation)
    }

    /** Plays what [load] returns from its first track, unless another queue was started while it loaded. */
    suspend fun playLoaded(load: suspend () -> List<QueueTrack>) {
        val generation = openGeneration
        val tracks = load()
        if (generation == openGeneration) playAll(tracks)
    }

    fun playAll(
        tracks: List<QueueTrack>,
        shuffled: Boolean = false,
    ) {
        val order = if (shuffled) tracks.shuffled() else tracks
        order.firstOrNull()?.let { playFrom(order, it.uri) }
    }

    fun open(uris: List<Uri>) {
        if (uris.isEmpty()) return
        val generation = ++openGeneration
        val known = knownTracks()
        val quick = uris.map { quickMediaItem(it, known) }
        player.setMediaItems(quick.map { it.item })
        player.prepare()
        player.play()
        host.onQueueStarted(uris.first())
        val unresolved = uris.filterIndexed { i, _ -> quick[i].unresolved }
        if (unresolved.isNotEmpty()) resolveTitlesAsync(unresolved, generation)
    }

    /**
     * A file another app opened, alone in the queue under an [OpenedAudio] id so history and resumption
     * leave it out. [name] is only the display title: the player's own read of the file's tags wins over
     * it. No embedded-art extras, so nothing but the player opens the file.
     */
    fun playOpened(
        uri: Uri,
        name: String,
    ) {
        ++openGeneration
        val item =
            MediaItem
                .Builder()
                .setUri(uri)
                .setMediaId(OpenedAudio.mediaId())
                .setMediaMetadata(MediaMetadata.Builder().setDisplayTitle(name).build())
                .build()
        player.setMediaItems(listOf(item))
        player.prepare()
        player.play()
        host.onQueueStarted(uri)
    }

    fun playNext(uri: String) {
        val index = QueueOps.insertNextIndex(player.currentMediaItemIndex, player.mediaItemCount)
        addQuick(index, uri.toUri())
        // Behind the last song of the list this is an append, which a shuffle plays last.
        if (player.shuffleModeEnabled) {
            player.setPlayOrder(QueueOps.playedNext(playOrder(), player.currentMediaItemIndex, index))
        }
    }

    fun enqueue(uri: String) = addQuick(player.mediaItemCount, uri.toUri())

    /** Adds without a ContentResolver query on the main thread: the title is patched in, as [open] does. */
    private fun addQuick(
        index: Int,
        uri: Uri,
    ) {
        val quick = quickMediaItem(uri)
        player.addMediaItem(index, quick.item)
        if (quick.unresolved) resolveTitlesAsync(listOf(uri), openGeneration)
        host.refreshUi()
    }

    /**
     * The item for [uri], built without a ContentResolver query: its title if known, else a
     * placeholder that [resolveTitlesAsync] replaces off the main thread once the item is in the queue.
     * Callers ([playNext], [enqueue], the resume-last-played fallback) run on main.
     */
    fun mediaItemFor(uri: Uri): MediaItem {
        val quick = quickMediaItem(uri)
        if (quick.unresolved) resolveTitlesAsync(listOf(uri), openGeneration)
        return quick.item
    }

    private fun mediaItemFor(
        uri: Uri,
        title: String,
        artist: String = "",
    ): MediaItem =
        MediaItem
            .Builder()
            .setUri(uri)
            // Distinct per track: MediaMetadata.equals ignores extras, so without this two
            // untitled tracks compare equal and the platform session skips the metadata update.
            .setMediaId(uri.toString())
            .setMediaMetadata(
                MediaMetadata
                    .Builder()
                    .setTitle(title)
                    .setArtist(artist.ifBlank { null })
                    .setExtras(MediaArtwork.embeddedArtExtras(uri.toString()))
                    .build(),
            ).build()

    private data class QuickItem(
        val item: MediaItem,
        val unresolved: Boolean,
    )

    /** The songs the app can name, by uri, built at most once per batch and only when a track in it needs a title. */
    private fun knownTracks(): Lazy<Map<String, QueueTrack>> =
        lazy(LazyThreadSafetyMode.NONE) {
            host.deviceTracks.associate { it.uri to PlaybackQueue.queueTrack(it) } +
                host.libraryTracks.associate { it.uri to PlaybackQueue.queueTrack(it) }
        }

    /** One song's name: the library's, which the user may have edited, else the device's own. */
    private fun knownTrack(uri: String): QueueTrack? =
        host.libraryTracks.firstOrNull { it.uri == uri }?.let(PlaybackQueue::queueTrack)
            ?: host.deviceTracks.firstOrNull { it.uri == uri }?.let(PlaybackQueue::queueTrack)

    /**
     * Builds a queue item without touching the ContentResolver: a known title is used
     * as-is, otherwise a placeholder (last path segment, or the uri itself) stands in until
     * [resolveTitlesAsync] patches in the real DISPLAY_NAME off the main thread. A batch passes
     * [library], one map for all its items; a single add scans the list once.
     */
    private fun quickMediaItem(
        uri: Uri,
        library: Lazy<Map<String, QueueTrack>>? = null,
    ): QuickItem {
        val target = uri.toString()
        val known = if (library != null) library.value[target] else knownTrack(target)
        return if (known != null && known.title.isNotBlank()) {
            QuickItem(mediaItemFor(uri, known.title, known.artist), unresolved = false)
        } else {
            QuickItem(mediaItemFor(uri, placeholderTitle(uri)), unresolved = true)
        }
    }

    private fun placeholderTitle(uri: Uri): String =
        uri.lastPathSegment
            ?.substringAfterLast('/')
            ?.substringBeforeLast('.')
            ?.takeIf { it.isNotBlank() }
            ?: uri.toString()

    /**
     * Resolves DISPLAY_NAME for [uris] off the main thread, then patches the results into the
     * still-live queue. Runs on [resolveScope] (IO) rather than blocking the caller, which used
     * to run this ContentResolver query synchronously on the main thread for every item.
     */
    private fun resolveTitlesAsync(
        uris: List<Uri>,
        generation: Int,
    ) {
        resolveScope.launch {
            // Queried concurrently: sequentially this can be hundreds of ContentResolver round
            // trips for a large folder, trickling titles in one at a time over many seconds.
            val resolved = uris.map { uri -> async { uri to metadataQuick(uri) } }.awaitAll()
            withContext(Dispatchers.Main.immediate) {
                // A newer open()/playFrom() replaced the queue before this batch finished;
                // applying these titles now would land on the wrong tracks.
                if (generation != openGeneration) return@withContext
                applyTitles(resolved.associate { (uri, meta) -> uri.toString() to meta })
            }
        }
    }

    /**
     * Patches resolved titles into every queue item with that id (a duplicate uri can appear more
     * than once) in one replace: one pass over the queue and one timeline rebuild, not one per track.
     * The items between keep their own [MediaItem], so the player updates them in place.
     */
    private fun applyTitles(titles: Map<String, Pair<String, String>>) {
        val current = List(player.mediaItemCount) { player.getMediaItemAt(it) }
        val span = QueueOps.patchSpan(current.map { it.mediaId }, titles.keys) ?: return
        val items =
            span.map { i ->
                val item = current[i]
                val meta = titles[item.mediaId] ?: return@map item
                mediaItemFor(item.localConfiguration?.uri ?: item.mediaId.toUri(), meta.first, meta.second)
            }
        player.replaceMediaItems(span.first, span.last + 1, items)
    }

    fun mediaItemFor(track: QueueTrack): MediaItem {
        if (track.title.isBlank()) return mediaItemFor(track.uri.toUri())
        return MediaItem
            .Builder()
            .setUri(track.uri.toUri())
            .setMediaId(track.uri)
            .setMediaMetadata(
                MediaMetadata
                    .Builder()
                    .setTitle(track.title)
                    .setArtist(track.artist.ifBlank { null })
                    .setExtras(MediaArtwork.embeddedArtExtras(track.uri))
                    .build(),
            ).build()
    }

    private suspend fun metadataQuick(uri: Uri): Pair<String, String> {
        val name = mediaStore.displayName(uri)?.substringBeforeLast('.')
        return (name ?: application.getString(dev.geode.R.string.library_untitled_track)) to ""
    }

    private fun playOrder(): List<Int> {
        if (!player.shuffleModeEnabled) return (0 until player.mediaItemCount).toList()
        val timeline = player.currentTimeline
        return QueueOps.playOrder(
            count = player.mediaItemCount,
            first = timeline.getFirstWindowIndex(true),
            next = { i -> timeline.getNextWindowIndex(i, Player.REPEAT_MODE_OFF, true) },
        )
    }

    /**
     * Called by the session's 500 ms poll. It used to rebuild every [QueueTrack] on Main each tick;
     * now it rebuilds only after [queueListener] saw a change, so an idle queue costs one flag check.
     */
    fun refreshQueue() {
        if (queueStale) rebuildQueue()
    }

    private fun rebuildQueue() {
        queueStale = false
        val order = playOrder()
        val tracks =
            order.mapIndexed { position, i ->
                val item = player.getMediaItemAt(i)
                QueueTrack(
                    uri =
                        item.localConfiguration
                            ?.uri
                            ?.toString()
                            .orEmpty(),
                    title =
                        (item.mediaMetadata.title ?: item.mediaMetadata.displayTitle)?.toString()
                            ?: item.localConfiguration
                                ?.uri
                                ?.lastPathSegment
                                ?.substringAfterLast('/')
                                ?.substringBeforeLast('.')
                            ?: application.getString(dev.geode.R.string.playlist_untitled_track, position + 1),
                    artist =
                        item.mediaMetadata.artist
                            ?.toString()
                            .orEmpty(),
                )
            }
        val next = QueueUiState(tracks, order.indexOf(player.currentMediaItemIndex))
        if (next != _queue.value) _queue.value = next
    }

    fun removeQueueItem(index: Int) {
        val timelineIndex = QueueOps.timelineIndexOf(playOrder(), index)
        if (timelineIndex < 0) return
        player.removeMediaItem(timelineIndex)
        rebuildQueue()
    }

    fun moveQueueItem(
        from: Int,
        to: Int,
    ) {
        val order = playOrder()
        val timelineFrom = QueueOps.timelineIndexOf(order, from)
        val timelineTo = QueueOps.timelineIndexOf(order, to)
        if (timelineFrom < 0 || timelineTo < 0 || timelineFrom == timelineTo) return
        // Shuffled, the rows are the play order: moving the song in the list would leave its row where it is.
        if (player.shuffleModeEnabled) {
            player.setPlayOrder(QueueOps.rowMoved(order, from, to))
        } else {
            player.moveMediaItem(timelineFrom, timelineTo)
        }
        rebuildQueue()
    }

    fun playQueueIndex(index: Int) {
        val timelineIndex = QueueOps.timelineIndexOf(playOrder(), index)
        if (timelineIndex >= 0) {
            player.seekTo(timelineIndex, 0L)
            player.play()
        }
    }

    fun next() {
        if (player.mediaItemCount == 0) return
        host.skipFaded {
            clearAbLoop()
            if (player.hasNextMediaItem()) player.seekToNextMediaItem() else player.seekTo(0, 0L)
        }
    }

    fun previous() {
        if (player.mediaItemCount == 0) return
        if (player.currentPosition > PlaybackQueue.PREV_RESTART_MS) {
            player.seekTo(0L)
            return
        }
        host.skipFaded {
            clearAbLoop()
            if (player.hasPreviousMediaItem()) {
                player.seekToPreviousMediaItem()
            } else {
                player.seekTo(player.mediaItemCount - 1, 0L)
            }
        }
    }

    fun seekToMs(positionMs: Long) {
        if (player.duration > 0) player.seekTo(positionMs.coerceIn(0L, player.duration))
    }

    fun seekTo(fraction: Float) {
        val d = player.duration
        if (d > 0) player.seekTo((d * fraction).toLong())
    }

    fun cycleAbLoop() {
        val loop = _abLoop.value
        val next = GeodeNative.abLoopCycle(loop?.startMs ?: NO_POINT, loop?.endMs ?: NO_POINT, player.currentPosition)
        _abLoop.value = if (next[0] < 0) null else AbLoop(next[0], next[1].takeIf { it >= 0 })
    }

    fun clearAbLoop() {
        _abLoop.value = null
    }

    fun enforceAbLoop() {
        val loop = _abLoop.value ?: return
        val to = GeodeNative.abLoopSeek(loop.startMs, loop.endMs ?: NO_POINT, player.currentPosition)
        if (to >= 0) player.seekTo(to)
    }

    private companion object {
        /** Native's mark for an A-B point not set. */
        const val NO_POINT = -1L
    }
}
