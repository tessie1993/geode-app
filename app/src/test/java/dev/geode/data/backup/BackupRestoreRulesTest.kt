package dev.geode.data.backup

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File

/**
 * What a restore does with what the archive actually holds. The plans are native's (core/tests/backup_*); these pin
 * the shell's part: which staged files it swaps in and which restored preferences it stores.
 */
@RunWith(RobolectricTestRunner::class)
class BackupRestoreRulesTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val staged get() = File(context.noBackupFilesDir, "backup-restore/staged")
    private val repository = BackupRepository(context, Dispatchers.Unconfined)

    private fun write(
        file: File,
        text: String,
    ) = file.apply { parentFile?.mkdirs() }.writeText(text)

    private fun creative(targets: List<String>) = BackupRepository.SectionPlan("creative", targets, emptyList(), targets, emptyList())

    /** #1544: an archive that names a section and holds none of its files must not delete what the phone holds. */
    @Test
    fun `a section with nothing staged leaves the phone's files alone`() {
        write(File(context.filesDir, "presets/mine.json"), "mine")
        write(File(context.filesDir, "projects/p1/project.json"), "project")
        staged.mkdirs()

        repository.swapFiles(creative(listOf("presets", "projects")))

        assertEquals("mine", File(context.filesDir, "presets/mine.json").readText())
        assertEquals("project", File(context.filesDir, "projects/p1/project.json").readText())
    }

    @Test
    fun `only the targets the backup holds are replaced`() {
        write(File(context.filesDir, "presets/mine.json"), "mine")
        write(File(context.filesDir, "projects/p1/project.json"), "project")
        write(File(staged, "presets/theirs.json"), "theirs")

        repository.swapFiles(creative(listOf("presets", "projects")))

        assertFalse(File(context.filesDir, "presets/mine.json").exists())
        assertEquals("theirs", File(context.filesDir, "presets/theirs.json").readText())
        assertEquals("project", File(context.filesDir, "projects/p1/project.json").readText())
    }

    @Test
    fun `a section is offered only when the archive holds something of it`() {
        val sections =
            listOf(
                BackupLayout.Section("settings", listOf("geode-prefs" to "prefs/settings.json"), emptyList()),
                BackupLayout.Section("creative", listOf("geode-prefs" to "prefs/creative.json"), listOf("presets", "projects")),
                BackupLayout.Section("music", emptyList(), listOf("music-playlists", "library.json")),
            )
        File(staged, "presets/empty").mkdirs()
        assertEquals(emptySet<String>(), BackupRepository.stagedSections(staged, sections))

        write(File(staged, "prefs/settings.json"), "{}")
        write(File(staged, "library.json"), "{}")
        assertEquals(setOf("settings", "music"), BackupRepository.stagedSections(staged, sections))

        write(File(staged, "projects/p1/project.json"), "{}")
        assertTrue("creative" in BackupRepository.stagedSections(staged, sections))
    }

    /** An older backup may hold a folder no section has any more; it restores without it. */
    @Test
    fun `a folder of an old backup that no section names is left behind`() {
        write(File(staged, "presets/theirs.json"), "theirs")
        write(File(staged, "palettes/old.json"), "old")

        repository.swapFiles(creative(listOf("presets", "projects")))

        assertEquals("theirs", File(context.filesDir, "presets/theirs.json").readText())
        assertFalse(File(context.filesDir, "palettes").exists())
    }
}
