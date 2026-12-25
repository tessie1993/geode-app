package dev.geode.data.backup

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import dev.geode.data.GeodePrefsFiles
import dev.geode.data.SavedCustomization
import dev.geode.model.ImportLimits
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

    private fun restorable(vararg put: Pair<String, Any?>) = BackupRepository.restorablePrefs(GeodePrefsFiles.GENERAL, put.toList())

    /** #1539, #1572: routes past the caps are never stored. */
    @Test
    fun `reaction routes past the caps are not restored`() {
        val huge = "reactions/2\n" + "x".repeat(ImportLimits.MAX_REACTION_TEXT_BYTES)
        val kept = restorable("lfos" to "waves", SavedCustomization.KEY_REACTIONS to huge)
        assertEquals(listOf<Pair<String, Any?>>("lfos" to "waves"), kept)

        val manyLines = "reactions/2" + "\n".repeat(ImportLimits.MAX_REACTION_LINES + 1)
        assertEquals(emptyList<Pair<String, Any?>>(), restorable(SavedCustomization.KEY_REACTIONS to manyLines))
        assertEquals(emptyList<Pair<String, Any?>>(), restorable(SavedCustomization.KEY_REACTIONS_UNREAD to huge))
    }

    @Test
    fun `saved routes and other files' values pass as they are`() {
        val put = listOf<Pair<String, Any?>>(SavedCustomization.KEY_REACTIONS to "reactions/2\nbass|glow", "reactions_hand" to 3)
        assertEquals(put, BackupRepository.restorablePrefs(GeodePrefsFiles.GENERAL, put))
        val other = listOf<Pair<String, Any?>>(SavedCustomization.KEY_REACTIONS to "x".repeat(ImportLimits.MAX_REACTION_TEXT_BYTES + 1))
        assertEquals(other, BackupRepository.restorablePrefs("geode-player", other))
    }
}
