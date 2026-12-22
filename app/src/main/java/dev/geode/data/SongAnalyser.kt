package dev.geode.data

import android.content.Context
import android.content.res.AssetFileDescriptor
import android.net.Uri
import androidx.annotation.WorkerThread
import dev.geode.engine.bridge.SongMapNative
import dev.geode.util.backgroundThreadFactory
import dev.geode.util.bestEffort
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.Executors

/** What the Auto Director has to work from for the track playing. */
sealed interface SongPlan {
    /** Nothing is playing, or the director is off. */
    data object None : SongPlan

    /** Being heard ahead for the first time; [progress] 0..1, 0 while its length is not known. */
    data class Analysing(
        val progress: Float,
    ) : SongPlan

    data class Ready(
        val sections: Int,
    ) : SongPlan

    /** The track cannot be read ahead (a stream, a damaged file): the director stays out of it. */
    data object Unavailable : SongPlan
}

/**
 * Has each track analysed before the Auto Director plays it, because the director works only from an analysed song.
 * The analysis, its .bin file and the live song are native (core/output/SongScan, core/viz/director/SongMap); this
 * opens the track, runs the job in slices on one low-priority thread, and hands the finished map over for the track
 * still playing. The next track in the queue is then analysed too, so its first frame is already directed.
 *
 * One instance per process, built by `GeodeContainer`. Called on the main thread.
 */
class SongAnalyser(
    private val context: Context,
    private val scope: CoroutineScope,
) {
    private val worker = Executors.newSingleThreadExecutor(backgroundThreadFactory("geode-song-map")).asCoroutineDispatcher()
    private var job: Job? = null

    private val state = MutableStateFlow<SongPlan>(SongPlan.None)
    val plan: StateFlow<SongPlan> = state.asStateFlow()

    /** [track] began (null: nothing to direct), [durationMs] long (0: not known yet); [next] follows it in the queue. */
    fun play(
        track: Uri?,
        durationMs: Long,
        next: Uri?,
    ) {
        job?.cancel()
        bestEffort(TAG, "clear the live song") { SongMapNative.songMapClear() }
        state.value = if (track == null) SongPlan.None else SongPlan.Analysing(0f)
        if (track == null) return
        job =
            scope.launch {
                analyse(track, durationMs, onProgress = { state.value = SongPlan.Analysing(it) }) { done ->
                    val sections = if (done == 0L) 0 else SongMapNative.songMapJobPlay(done)
                    state.value = if (sections > 0) SongPlan.Ready(sections) else SongPlan.Unavailable
                }
                if (next != null && next != track) analyse(next, 0L)
            }
    }

    /** The track playing, whether or not it is analysed: what a recording's take is made over. */
    fun track(uri: Uri?) = bestEffort(TAG, "tell the live track") { SongMapNative.songMapTrack(uri?.toString().orEmpty()) }

    /** Where the player is in the live song. */
    fun tell(
        positionMs: Long,
        playing: Boolean,
        speed: Float,
    ) = bestEffort(TAG, "tell the live song") { SongMapNative.songMapTell(positionMs, playing, speed) }

    /** The song playing as it is drawn, once [plan] is [SongPlan.Ready]; null before. */
    fun shape(): SongShape? = runCatching { SongShape.parse(SongMapNative.songMapShape()) }.getOrNull()

    /** [track] as it is drawn when it was analysed before; null, without analysing it, when not. */
    suspend fun keptShape(track: Uri): SongShape? =
        withContext(Dispatchers.IO) {
            runCatching {
                context.contentResolver.openAssetFileDescriptor(track, "r")?.use { afd ->
                    val (offset, length) = span(afd)
                    SongShape.parse(SongMapNative.songMapKeptShape(afd.parcelFileDescriptor.fd, offset, length))
                }
            }.getOrNull()
        }

    /** [finished] gets the job once it has run, 0 when the track could not be opened, and not at all when cancelled. */
    private suspend fun analyse(
        track: Uri,
        durationMs: Long,
        onProgress: (Float) -> Unit = {},
        finished: (Long) -> Unit = {},
    ) {
        var handle = 0L
        try {
            withContext(worker) {
                handle = open(track, durationMs)
                var shown = 0f
                while (isActive && handle != 0L && SongMapNative.songMapJobRun(handle, SLICE_MS)) {
                    val progress = SongMapNative.songMapJobProgress(handle)
                    if (progress - shown < PROGRESS_STEP || !isActive) continue
                    shown = progress
                    // Where play() cancels: a cancelled song's progress is never shown over the next one's.
                    withContext(Dispatchers.Main) { onProgress(progress) }
                }
                ensureActive()
            }
            finished(handle)
        } finally {
            // Off the main thread: it releases the decoder.
            if (handle != 0L) withContext(NonCancellable + worker) { SongMapNative.songMapJobDestroy(handle) }
        }
    }

    private fun open(
        track: Uri,
        durationMs: Long,
    ): Long =
        runCatching {
            val afd = context.contentResolver.openAssetFileDescriptor(track, "r") ?: return 0L
            val (offset, length) = span(afd)
            // Closed natively.
            SongMapNative.songMapJobCreate(afd.parcelFileDescriptor.detachFd(), offset, length, durationMs)
        }.getOrDefault(0L)

    private fun span(afd: AssetFileDescriptor): Pair<Long, Long> {
        val length = afd.declaredLength
        return (if (length == AssetFileDescriptor.UNKNOWN_LENGTH) 0L else afd.startOffset) to length
    }

    companion object {
        private const val TAG = "SongAnalyser"

        internal const val DIRECTORY = "song-maps"

        /** Older builds' cache, which `GeodeContainer` deletes at every start: nothing may be kept there again. */
        internal const val RETIRED_DIRECTORY = "analysis"

        /** Tells native where the song maps and the recordings' takes are kept, once at process start. */
        @WorkerThread
        fun keepIn(context: Context) = SongMapNative.songMapDirectory(File(context.filesDir, DIRECTORY).path)

        /** How long each native run lasts before a cancel and the progress are looked at. */
        private const val SLICE_MS = 50
        private const val PROGRESS_STEP = 0.01f
    }
}
