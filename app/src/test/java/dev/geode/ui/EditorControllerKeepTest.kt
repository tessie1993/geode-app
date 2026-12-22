package dev.geode.ui

import dev.geode.data.EditorProjectJson
import dev.geode.data.EditorProjectStore
import dev.geode.data.ExportDefaults
import dev.geode.data.PresetStore
import dev.geode.editor.ProjectRender
import dev.geode.editor.TrackRef
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** A recording stopped by the session's end is finished after its store scope is cancelled; it is still listed. */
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

    private companion object {
        const val URI = "content://media/video/1"
    }
}
