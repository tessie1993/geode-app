package dev.geode.ui

import android.app.Application
import androidx.lifecycle.ViewModel
import dagger.hilt.android.lifecycle.HiltViewModel
import dev.geode.data.EditorProjectStore
import dev.geode.data.SaveTarget
import dev.geode.di.PlayerSessionProvider
import dev.geode.editor.ProjectId
import dev.geode.editor.TrackRef
import dev.geode.export.StudioClips
import dev.geode.geodeContainer
import dev.geode.stage.Stage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.plus
import javax.inject.Inject

/**
 * Studio's two tabs, Render and My videos, plus Record. Studio has no editor (the owner dropped
 * video editing from the launch, #227): a project here is only what a recording or a kept render
 * is stored as, so [editor] is read for its list of projects and their renders, never edited.
 */
@HiltViewModel
class StudioViewModel
    @Inject
    constructor(
        private val application: Application,
        private val sessions: PlayerSessionProvider,
    ) : ViewModel() {
        private val session: PlayerSession = sessions.get()

        /** The project folders (recordings and kept renders), for My videos and the Render bar. */
        val editor: StateFlow<EditorUiState> get() = session.editor.state

        val exportState: StateFlow<ExportUiState> get() = session.exportController.exportState

        val recordState: StateFlow<RecordUiState> get() = session.record.state

        fun startRecording() = session.record.start()

        fun stopRecording() = session.record.stop()

        /** The shell has said how the last recording ended ([RecordUiState.note]). */
        fun recordNoteSaid(note: RecordNote) = session.record.noteSaid(note)

        /** The stage Record copies from, while it is on screen; null when it goes. */
        fun attachRecordStage(stage: Stage?) = session.record.attach(stage)

        /** The ask-once save sheet's answer for the recording waiting in [RecordUiState.pendingSave]. */
        fun chooseRecordSaveTarget(
            target: SaveTarget,
            remember: Boolean,
        ) = session.record.chooseSaveTarget(target, remember)

        /** The save sheet was dismissed: the recording goes to the Videos library this once. */
        fun skipRecordSave() = session.record.skipPendingSave()

        fun cancelExport() = session.exportController.cancelExport()

        fun resetExportState() = session.exportController.resetExportState()

        val loopState: StateFlow<LoopUiState> get() = session.exportController.loopState

        fun cancelLoopRender() = session.exportController.cancelLoopRender()

        fun clearLoopResult() = session.exportController.clearLoopResult()

        // ---------------------------------------------------------------- Render

        /** The song playing now, or null when nothing is loaded; [title] is what the player shows. */
        fun currentTrack(title: String?): TrackRef? =
            session.currentTrackUri()?.let { TrackRef(it, title.orEmpty(), session.trackDurationMs()) }

        // ---------------------------------------------------------------- My videos

        /** A finished video starts to play in the app. */
        fun pauseMusic() = session.pausePlayback()

        /** My videos' deletes waiting out their Undo snackbar, in the session ([PlayerSession.videoDeletes]). */
        private val videoDeletes get() = session.videoDeletes

        /** Keys of My videos items hidden while their Undo is offered. */
        val pendingVideoDeletes: StateFlow<Set<String>> get() = videoDeletes.pending

        /** Hides the item now and deletes it once the Undo window passes, on screen or not. */
        fun deleteVideoLater(item: VideoDelete) = videoDeletes.delete(item)

        /** Undo on the snackbar: the item comes back and is never deleted. */
        fun undoVideoDelete(key: String) = videoDeletes.undo(key)

        // ---------------------------------------------------------------- A render's end

        private val renders = RenderFollower(application, ::keepingEditor)

        /** The wish to list the render about to start, until [renderStartTried] says whether it started. */
        private var keepWish: KeepWish? = null

        /**
         * The render about to start goes in My videos: once it finishes, the song and [sceneId]'s look
         * become a project listing the new file. A render that fails or is cancelled leaves nothing
         * behind; a second one replaces the wish.
         */
        fun keepNextRenderAsProject(
            track: TrackRef,
            sceneId: String,
        ) {
            keepWish = KeepWish(track, sceneId)
        }

        /**
         * The single render was asked to start, or its folder picker came back empty. Only a render that
         * is running now is followed to its end and takes the wish: one that never started (the paywall
         * opened, no folder was chosen) drops it, so it cannot land on a later render of another song.
         */
        fun renderStartTried() {
            val wish = keepWish
            keepWish = null
            val state = exportState
            if (state.value.phase.isBusy) renders.followVideo(state.map { it.phase }, wish)
        }

        /** A batch was asked to start in the look [sceneId]; each video it saves is [listed] in My videos or not. */
        fun batchStartTried(
            sceneId: String,
            listed: Boolean,
        ) {
            val state = exportState
            if (state.value.phase.isBusy) renders.followBatch(state, listed, sceneId)
        }

        /** A loop render of [track] in the look [sceneId] was asked to start; a null [track] is not listed. */
        fun loopStartTried(
            track: TrackRef?,
            sceneId: String,
        ) {
            val state = loopState
            if (state.value.phase.isBusy) renders.followVideo(state.map { it.phase }, track?.let { KeepWish(it, sceneId) })
        }

        /** True once the Activity is gone for good, and with it the session's scope that [editor] writes on. Main only. */
        private var cleared = false

        override fun onCleared() {
            cleared = true
        }

        /** The session's editor, which also refreshes My videos; once that went with the Activity, one on the app's scope. */
        private fun keepingEditor(): EditorController {
            if (!cleared) return session.editor
            val io = application.geodeContainer.appScope + Dispatchers.IO
            return EditorController(EditorProjectStore(application), io) { StudioClips.created(application, it) }
        }
    }

/** A My videos item to delete: a video's file and the project that lists it. [key] matches the grid's item key. */
data class VideoDelete(
    val projectId: ProjectId,
    val uri: String,
) {
    val key: String get() = keyOf(uri)

    companion object {
        fun keyOf(uri: String): String = "render:$uri"
    }
}
