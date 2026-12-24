package dev.geode.ui

import android.app.Application
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.core.net.toUri
import dev.geode.R
import dev.geode.editor.ProjectRender
import dev.geode.editor.TrackRef
import dev.geode.export.RenderEndNotice
import dev.geode.geodeContainer
import dev.geode.util.bestEffort
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** How a render ended, for the one line that says so ([RenderFollower]). */
internal sealed interface RenderEnd {
    /** [saved] of the [asked] videos are done, [last] the newest of them. */
    data class Ready(
        val saved: Int,
        val asked: Int,
        val last: Uri,
    ) : RenderEnd

    data class Failed(
        val reason: String,
    ) : RenderEnd

    companion object {
        /** Null for a render that ended with nothing to say: the user cancelled it before a video was saved. */
        fun of(
            phase: ExportPhase,
            batch: RenderBatch? = null,
        ): RenderEnd? =
            when (phase) {
                is ExportPhase.Done -> Ready(batch?.savedCount ?: 1, batch?.tracks?.size ?: 1, phase.resultUri)
                is ExportPhase.Failed -> Failed(phase.message)
                ExportPhase.Idle, ExportPhase.Loading, is ExportPhase.Running -> null
            }
    }
}

/** A video to list in My videos once it is done: the song and the look it was made of. */
internal class KeepWish(
    val track: TrackRef,
    val sceneId: String,
)

/**
 * Sees a render through to its end, on the app's scope, since a render outlives the Activity that started it: lists what
 * it saved in My videos, then says that the video is ready, or why there is none. With the app on screen that is a line
 * over whatever the user is doing ([AppNotes]); otherwise a notification, and where those are refused the line waits for
 * the user to come back.
 */
internal class RenderFollower(
    private val application: Application,
    /** Whichever editor lists the videos when a render ends; the session it started in may be gone by then. */
    private val editor: () -> EditorController,
) {
    private val container get() = application.geodeContainer

    /** Follows one video, a render or a loop, through its [phases] from the one it is in now; [keep] null lists nothing. */
    fun followVideo(
        phases: Flow<ExportPhase>,
        keep: KeepWish?,
    ) {
        container.appScope.launch {
            val end = RenderEnd.of(phases.first { !it.isBusy }) ?: return@launch
            if (keep != null && end is RenderEnd.Ready) list(keep, end.last)
            say(end, listed = keep != null)
        }
    }

    /** Follows the batch under way in [state], listing each video as it is saved, so a batch cut short keeps what it made. */
    fun followBatch(
        state: StateFlow<ExportUiState>,
        listed: Boolean,
        sceneId: String,
    ) {
        container.appScope.launch {
            var seen = 0
            val ended =
                state
                    .onEach { now ->
                        val batch = now.batch ?: return@onEach
                        if (listed) batch.savedAfter(seen).forEach { (track, uri) -> launch { list(KeepWish(track, sceneId), uri) } }
                        seen = batch.outcomes.size
                    }.first { !it.phase.isBusy }
            RenderEnd.of(ended.phase, ended.batch)?.let { say(it, listed) }
        }
    }

    /** The file says how long it is: part of a song, or a loop, is not as long as the song. */
    private suspend fun list(
        keep: KeepWish,
        video: Uri,
    ) {
        val track = keep.track
        val lengthMs = withContext(Dispatchers.IO) { lengthOf(video) } ?: track.durationMs
        editor().createWithLook(track, keep.sceneId, ProjectRender(video.toString(), track.title, System.currentTimeMillis(), lengthMs))
    }

    private fun lengthOf(video: Uri): Long? {
        var ms: Long? = null
        bestEffort(TAG, "read a finished video's length") {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(application, video)
                ms = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
            } finally {
                retriever.release()
            }
        }
        return ms
    }

    private fun say(
        end: RenderEnd,
        listed: Boolean,
    ) {
        val title: String
        val more: String
        val open: StudioRequest
        when (end) {
            is RenderEnd.Ready -> {
                title =
                    if (end.asked == 1) {
                        application.getString(R.string.render_ready)
                    } else {
                        application.getString(R.string.render_ready_batch, end.saved, end.asked)
                    }
                more = application.getString(if (listed) R.string.render_ready_in_videos else R.string.render_ready_in_folder)
                open = if (listed) StudioRequest.MyVideos else StudioRequest.Play(end.last)
            }
            is RenderEnd.Failed -> {
                title = application.getString(R.string.render_failed_title)
                more = end.reason
                open = StudioRequest.Render
            }
        }
        val action = if (open == StudioRequest.MyVideos) RenderEndNotice.ACTION_MY_VIDEOS else RenderEndNotice.ACTION_STUDIO_RENDER
        if (!container.notes.onScreen && RenderEndNotice.post(application, title, more, action)) return
        val line = if (end is RenderEnd.Failed) application.getString(R.string.export_failed, end.reason) else title
        container.notes.show(AppNote(line, application.getString(R.string.action_open)) { StudioInbox.request = open })
    }

    private companion object {
        const val TAG = "RenderFollower"
    }
}

/** What a batch saved after its first [seen] outcomes: each song and its video. */
internal fun RenderBatch.savedAfter(seen: Int): List<Pair<TrackRef, Uri>> =
    outcomes.zip(tracks).drop(seen).mapNotNull { (outcome, track) ->
        (outcome as? BatchOutcome.Saved)?.let { TrackRef(track.uri, track.title, 0L) to it.uri.toUri() }
    }
