package dev.geode.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class CacheSweeperTest {
    @get:Rule val tmp = TemporaryFolder()

    private fun file(
        path: String,
        modified: Long,
    ): File =
        File(tmp.root, path).apply {
            parentFile?.mkdirs()
            writeText("x")
            setLastModified(modified)
        }

    @Test
    fun prefixNamesOnlyTopLevelFilesWithAScratchName() {
        val aac = file("geode_aac_1.bin", 1_000)
        val backup = file("backup42.zip", 1_000)
        file("gl-program-binaries/studio-inside", 1_000)
        file("image.png", 1_000)

        val found = CacheSweeper.withPrefix(tmp.root, listOf("geode_aac_", "studio-", "backup"))

        assertEquals(setOf(aac, backup), found.toSet())
    }

    @Test
    fun olderThanReachesIntoFoldersAndSparesNewerFiles() {
        val old = file("share/templates/a.json", 1_000)
        val fresh = file("share/templates/b.json", 9_000)

        val found = CacheSweeper.olderThan(File(tmp.root, "share"), 5_000)

        assertEquals(listOf(old), found)
        assertTrue(fresh.exists())
    }

    @Test
    fun beyondNewestKeepsTheNewestCountAndNamesTheRest() {
        val files = (1..5).map { file("share/s$it.json", it * 1_000L) }

        val found = CacheSweeper.beyondNewest(File(tmp.root, "share"), 2)

        assertEquals(setOf(files[0], files[1], files[2]), found.toSet())
    }

    @Test
    fun songMapsPastTheLimitGoOldestFirstAndARecordingsTakeNever() {
        val take = file("song-maps/0a-take.bin", 500)
        val maps = (1..4).map { file("song-maps/$it.bin", it * 1_000L) }
        file("song-maps/5.bin.tmp", 100)
        val dir = File(tmp.root, "song-maps")

        assertEquals(setOf(maps[0], maps[1]), CacheSweeper.songMapsBeyondNewest(dir, 2).toSet())
        assertTrue(CacheSweeper.songMapsBeyondNewest(dir, 4).isEmpty())
        assertTrue(take !in CacheSweeper.songMapsBeyondNewest(dir, 0))
        assertTrue(CacheSweeper.songMapsBeyondNewest(File(tmp.root, "absent"), 0).isEmpty())
    }

    @Test
    fun aMissingFolderOrAZeroKeepIsHandled() {
        val none = File(tmp.root, "absent")
        assertTrue(CacheSweeper.olderThan(none, Long.MAX_VALUE).isEmpty())
        assertTrue(CacheSweeper.beyondNewest(none, 3).isEmpty())
        assertTrue(CacheSweeper.withPrefix(none, listOf("x")).isEmpty())
        file("share/a", 1_000)
        assertEquals(1, CacheSweeper.beyondNewest(File(tmp.root, "share"), -1).size)
    }
}
