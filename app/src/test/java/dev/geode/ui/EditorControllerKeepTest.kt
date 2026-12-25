package dev.geode.ui

import dev.geode.data.EditorProjectJson
import dev.geode.data.EditorProjectStore
import dev.geode.data.ExportDefaults
import dev.geode.data.PresetStore
import dev.geode.editor.ProjectRender
import dev.geode.editor.TrackRef
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestCoroutineScheduler
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** A recording stopped by the session's end is finished after its store scope is cancelled; it is still listed. */
@OptIn(ExperimentalCoroutinesApi::class)
class EditorControllerKeepTest {
    init {
        PresetStore.fileStem = { it }
    }

    @get:Rule
    val tmp = TemporaryFolder()

    private val edits =
        object : EditorController.Edits {
            override fun kind() = "{}"

            override fun edit(
                track: TrackRef?,
                sceneId: String?,
                renderMs: Long,
            ) = "{}"
        }

    @Test
    fun `a recording finished after the session was torn down is saved as a project`() =
        runTest {
            val projects = File(tmp.root, EditorProjectStore.PROJECTS_DIR)
            val store = EditorProjectStore(projects, File(tmp.root, EditorProjectStore.TEMPLATES_DIR), { ExportDefaults() })
            val storeScope = CoroutineScope(SupervisorJob() + StandardTestDispatcher(testScheduler))
            val editor = EditorController(store, storeScope, edits)

            storeScope.cancel()
            editor.keepRecording(null, ProjectRender(URI, "Take", 1L, 5_000L))
            testScheduler.advanceUntilIdle()

            val saved = projects.listFiles().orEmpty().map { File(it, EditorProjectStore.PROJECT_FILE) }
            assertEquals(listOf(listOf(URI)), saved.map(EditorProjectJson::renderUris))
        }

    @Test
    fun `the project folders are read once when a session starts`() =
        runTest {
            val projects = File(tmp.root, EditorProjectStore.PROJECTS_DIR)
            val store = EditorProjectStore(projects, File(tmp.root, EditorProjectStore.TEMPLATES_DIR), { ExportDefaults() })
            // Not the session's own scheduler, so what the first read published is seen before any collector runs.
            val session = TestCoroutineScheduler()
            val sessionScope = CoroutineScope(SupervisorJob() + StandardTestDispatcher(session))
            val storeScope = CoroutineScope(SupervisorJob() + StandardTestDispatcher(testScheduler))
            val editor = EditorController(store, storeScope, edits)

            editor.start(sessionScope)
            testScheduler.advanceUntilIdle()
            assertTrue(editor.state.value.loaded)

            // A read sets an unreadable project aside, so one still in place was not read.
            val unread = File(projects, "p1/${EditorProjectStore.PROJECT_FILE}").apply { parentFile?.mkdirs() }
            unread.writeText("not json")
            session.advanceUntilIdle()
            testScheduler.advanceUntilIdle()
            assertTrue(unread.exists())

            sessionScope.cancel()
            storeScope.cancel()
        }

    @Test
    fun `a video rendered over an older one is listed once`() =
        runTest {
            val projects = File(tmp.root, EditorProjectStore.PROJECTS_DIR)
            val store = EditorProjectStore(projects, File(tmp.root, EditorProjectStore.TEMPLATES_DIR), { ExportDefaults() })
            val storeScope = CoroutineScope(SupervisorJob() + StandardTestDispatcher(testScheduler))
            val editor = EditorController(store, storeScope, edits)
            val track = TrackRef("content://song/1", "Song", 60_000L)

            editor.createWithLook(track, "scene", ProjectRender(URI, "First", 1L, 5_000L))
            testScheduler.advanceUntilIdle()
            editor.createWithLook(track, "scene", ProjectRender(URI, "Second", 2L, 5_000L))
            editor.createWithLook(track, "scene", ProjectRender("$URI-other", "Other", 3L, 5_000L))
            testScheduler.advanceUntilIdle()

            val listed = store.list().flatMap { it.renders }
            assertEquals(setOf("Second", "Other"), listed.map { it.label }.toSet())
            assertEquals(2, listed.size)

            storeScope.cancel()
        }

    private companion object {
        const val URI = "content://media/video/1"
    }
}
