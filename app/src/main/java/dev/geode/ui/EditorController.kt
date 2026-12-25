package dev.geode.ui

import dev.geode.data.EditorProjectStore
import dev.geode.data.ExportDestination
import dev.geode.editor.ProjectId
import dev.geode.editor.ProjectRender
import dev.geode.editor.StudioProject
import dev.geode.editor.TrackRef
import dev.geode.engine.bridge.StudioNative
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * Studio's project folders as My videos sees them, newest first. [loaded] turns true once the
 * folders have been read the first time, so an empty list can mean "nothing yet" rather than "not
 * read yet".
 */
data class EditorUiState(
    val loaded: Boolean = false,
    val projects: List<StudioProject> = emptyList(),
)

/**
 * Keeps the list of Studio's project folders (`files/projects/<id>/`) and the renders each one
 * lists. Studio has no editor: the owner dropped video editing from the launch (#227), so nothing
 * here opens, edits or undoes a project. A project is only how a recording and a kept render are
 * stored: a saved recording becomes one in [keepRecording], and a finished render one in
 * [createWithLook].
 *
 * The store is touched only on [storeScope]'s one lane, one write at a time, so a list read always follows
 * the write before it.
 */
internal class EditorController(
    private val store: EditorProjectStore,
    private val storeScope: CoroutineScope,
    private val edits: Edits = NativeEdits,
    /** Told the URI of each render the app itself lists, on the store's lane: what My videos may later delete or share. */
    private val onRenderListed: (String) -> Unit = {},
) {
    /** What native makes for a new project; a seam so a JVM test needs no native library. */
    interface Edits {
        fun kind(): String?

        fun edit(
            track: TrackRef?,
            sceneId: String?,
            renderMs: Long,
        ): String?
    }

    // The store's lane without the session's life: a recording stopped by the session's end is finished
    // after [storeScope] is cancelled, and its video must still be listed.
    private val keepScope = CoroutineScope(storeScope.coroutineContext + SupervisorJob())

    private val _state = MutableStateFlow(EditorUiState())
    val state: StateFlow<EditorUiState> = _state

    /**
     * Deletes the projects that list no video at start: only the old replayed takes were saved without one,
     * and the owner chose to delete those. The rest of that one read is the list. It is read again after each
     * video kept, on [scope]: one the session before this started ends up in this one's My videos too.
     */
    fun start(scope: CoroutineScope) {
        // Taken before the read is queued: a video kept from here on is read again, one before it is in the read.
        val keptBefore = videosKept.value
        storeScope.launch {
            val (listed, empty) = store.list().partition { it.renders.isNotEmpty() }
            empty.forEach { store.delete(it.id) }
            _state.update { it.copy(loaded = true, projects = listed) }
        }
        scope.launch { videosKept.filter { it != keptBefore }.collect { storeScope.launch { refreshLists() } } }
    }

    /** A saved recording in My videos: a project over [track] (none for the mic or another app) listing [render]. */
    fun keepRecording(
        track: TrackRef?,
        render: ProjectRender,
    ) {
        keepScope.launch {
            newProject(render.label.ifBlank { nextName(store.list()) }, track, null, render)?.let(::saveNew)
            videosKept.update { it + 1 }
        }
    }

    /**
     * A finished render in My videos: [track] on an audio lane and the look on stage ([sceneId]) as one
     * visual clip over the whole song, listing [render]. Made after the file exists, so a failed render
     * leaves no folder.
     */
    fun createWithLook(
        track: TrackRef,
        sceneId: String,
        render: ProjectRender,
    ) {
        storeScope.launch {
            newProject(track.title.ifBlank { nextName(store.list()) }, track, sceneId, render)?.let(::saveNew)
            refreshLists()
            videosKept.update { it + 1 }
        }
    }

    /** A video rendered over an older one is listed once: the older project held the file that is gone. */
    private fun saveNew(project: StudioProject) {
        val uris = project.renders.mapTo(HashSet()) { it.uri }
        store.list().filter { old -> old.renders.any { it.uri in uris } }.forEach { old ->
            val left = uris.fold(old, StudioProject::withoutRender)
            if (left.renders.isEmpty()) store.delete(old.id) else store.save(left)
        }
        uris.forEach(onRenderListed)
        store.save(project)
    }

    /** A new project listing [render], its edit made by native; null only when native could not make one. */
    private fun newProject(
        name: String,
        track: TrackRef?,
        sceneId: String?,
        render: ProjectRender,
    ): StudioProject? {
        val kind = edits.kind() ?: return null
        val edit = edits.edit(track, sceneId, render.durationMs) ?: return null
        val now = store.clock()
        return StudioProject(
            id = store.newId(),
            name = name,
            kind = kind,
            edit = edit,
            destination = ExportDestination.CUSTOM,
            export = store.defaultsFor(ExportDestination.CUSTOM),
            createdAtMs = now,
            updatedAtMs = now,
        ).withRender(render)
    }

    /** Takes a video off project [id]'s list (My videos' delete); the file itself is the caller's. */
    fun removeRender(
        id: ProjectId,
        uri: String,
    ) = changeProject(id) { it.withoutRender(uri) }

    private fun changeProject(
        id: ProjectId,
        change: (StudioProject) -> StudioProject,
    ) {
        storeScope.launch {
            store.load(id)?.let { store.save(store.touch(change(it))) }
            refreshLists()
        }
    }

    private suspend fun refreshLists() {
        val listed = store.list()
        _state.update { it.copy(loaded = true, projects = listed) }
    }

    private fun nextName(existing: List<StudioProject>): String {
        val taken = existing.map { it.name }.toSet()
        var n = existing.size + 1
        while ("$DEFAULT_NAME $n" in taken) n++
        return "$DEFAULT_NAME $n"
    }

    private object NativeEdits : Edits {
        override fun kind() = StudioNative.studioKindRead(null)

        override fun edit(
            track: TrackRef?,
            sceneId: String?,
            renderMs: Long,
        ) = StudioNative.studioEditNew(track?.uri, track?.title.orEmpty(), track?.durationMs ?: 0L, sceneId, renderMs)
    }

    companion object {
        /** Bumps once a recording or a render is in the store. The process's, not a session's: see [start]. */
        private val videosKept = MutableStateFlow(0)

        /** Prefix of the names new projects get ("Project 3") when the song has no title. */
        const val DEFAULT_NAME = "Project"
    }
}
