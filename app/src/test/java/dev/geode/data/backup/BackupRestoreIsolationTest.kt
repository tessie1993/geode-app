package dev.geode.data.backup

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import dev.geode.data.AtomicWrite
import dev.geode.data.FavouritesStore
import dev.geode.data.GeodePrefsFiles
import dev.geode.data.RestoreGate
import dev.geode.model.TestCatalogue
import dev.geode.model.TestTourRules
import kotlinx.coroutines.Dispatchers
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import kotlin.concurrent.thread

/**
 * Between a restore and the end of the process the stores still hold the old copy, and any of them may save it: a
 * track change writes the whole play history. None of that may land on the restored data, a restore that changed
 * nothing must leave every store writing as before, and the restart needs no screen.
 */
@RunWith(RobolectricTestRunner::class)
class BackupRestoreIsolationTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val staged get() = File(context.noBackupFilesDir, "backup-restore/staged")
    private val history get() = File(context.filesDir, "history.json")

    private var restarts = 0
    private val repository = BackupRepository(context, Dispatchers.Unconfined).apply { restart = { restarts++ } }

    init {
        TestCatalogue.install()
        TestTourRules.install()
    }

    @After
    fun openTheGate() = RestoreGate.reopen()

    private fun write(
        file: File,
        text: String,
    ) = file.apply { parentFile?.mkdirs() }.writeText(text)

    private fun section(
        targets: List<String>,
        favourites: String? = null,
    ): BackupRepository.SectionPlan {
        val put = listOfNotNull(favourites).map { FavouritesStore.KEY to it }
        val prefs = put.map { BackupRepository.PrefsPlan(GeodePrefsFiles.FAVOURITES, emptyList(), listOf(it)) }
        return BackupRepository.SectionPlan("music", targets, emptyList(), emptyList(), prefs)
    }

    @Test
    fun `a store that saves its old copy after a restore changes nothing`() {
        val favourites = GeodePrefsFiles(context).favourites
        favourites.edit().putString(FavouritesStore.KEY, "old").apply()
        write(history, "old")
        write(File(staged, "history.json"), "restored")

        repository.replaceWith(listOf(section(listOf("history.json"), favourites = "restored")))

        assertEquals(1, restarts)
        assertFalse(AtomicWrite.text(history, "old and one more play"))
        favourites.edit().putString(FavouritesStore.KEY, "old").apply()
        assertFalse(favourites.edit().remove(FavouritesStore.KEY).commit())
        assertEquals("restored", history.readText())
        assertEquals("restored", favourites.getString(FavouritesStore.KEY, null))
    }

    @Test
    fun `a restore that replaced nothing leaves the stores writing`() {
        // A plain file where the target's folder should go: the first swap fails.
        write(File(context.filesDir, "blocked"), "a file")
        write(File(staged, "blocked/theirs.json"), "theirs")

        assertThrows(BackupException::class.java) { repository.replaceWith(listOf(section(listOf("blocked/theirs.json")))) }

        assertEquals(0, restarts)
        assertTrue(AtomicWrite.text(history, "next play"))
        assertEquals("next play", history.readText())
        val favourites = GeodePrefsFiles(context).favourites
        assertTrue(favourites.edit().putString(FavouritesStore.KEY, "new").commit())
        assertEquals("new", favourites.getString(FavouritesStore.KEY, null))
    }

    @Test
    fun `a restore that stopped after its first section still restarts`() {
        write(history, "old")
        write(File(staged, "history.json"), "restored")
        write(File(context.filesDir, "blocked"), "a file")
        write(File(staged, "blocked/theirs.json"), "theirs")

        assertThrows(BackupException::class.java) {
            repository.replaceWith(listOf(section(listOf("history.json")), section(listOf("blocked/theirs.json"))))
        }

        assertEquals(1, restarts)
        assertFalse(AtomicWrite.text(history, "old"))
        assertEquals("restored", history.readText())
    }

    @Test
    fun `a write that meets a restore waits for its outcome`() {
        lateinit var writer: Thread
        RestoreGate.restoring {
            writer = thread { AtomicWrite.text(history, "kept") }
            writer.join(100)
            assertFalse(history.exists())
        }
        writer.join()
        assertEquals("kept", history.readText())
    }

    @Test
    fun `a setting changed while a restore swaps does not wait, and lands if nothing was replaced`() {
        val favourites = GeodePrefsFiles(context).favourites
        RestoreGate.restoring {
            // Joined inside the swap: a setting that waited for it would never let this end in time.
            val tap = thread { favourites.edit().putString(FavouritesStore.KEY, "tapped").apply() }
            tap.join(5_000)
            assertFalse(tap.isAlive)
            assertEquals(null, favourites.getString(FavouritesStore.KEY, null))
        }
        assertEquals("tapped", favourites.getString(FavouritesStore.KEY, null))
    }

    @Test
    fun `a setting changed while a restore swaps is dropped once data was replaced`() {
        val favourites = GeodePrefsFiles(context).favourites
        RestoreGate.restoring { restored ->
            restored()
            thread { favourites.edit().putString(FavouritesStore.KEY, "tapped").apply() }.join()
        }
        assertEquals(null, favourites.getString(FavouritesStore.KEY, null))
    }
}
