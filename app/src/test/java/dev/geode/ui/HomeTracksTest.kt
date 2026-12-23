package dev.geode.ui

import dev.geode.data.HistoryStore
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryStartTab
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What Library's first page lists: the songs played last, or the newest ones until any was. */
class HomeTracksTest {
    private fun track(
        id: Int,
        added: Long = 0,
    ) = DeviceTrack("content://$id", "Song $id", "Artist", "Album", "Music", 1_000L, added)

    private fun played(id: Int) = HistoryStore.Entry("content://$id", lastPlayedMs = 1L, playCount = 1, title = "Song $id")

    @Test
    fun theLastPlayedComeFirst() {
        val home = HomeTracks.of(listOf(played(3), played(1)), listOf(track(1), track(2), track(3)))
        assertTrue(home.played)
        assertEquals(listOf("content://3", "content://1"), home.tracks.map { it.uri })
    }

    @Test
    fun aSongTheDeviceNoLongerListsIsLeftOut() {
        val home = HomeTracks.of(listOf(played(9), played(1)), listOf(track(1)))
        assertEquals(listOf("content://1"), home.tracks.map { it.uri })
    }

    @Test
    fun beforeAnythingWasPlayedTheNewestAreListed() {
        val home = HomeTracks.of(emptyList(), (1..30).map { track(it, added = it.toLong()) })
        assertFalse(home.played)
        assertEquals(HOME_TRACKS, home.tracks.size)
        assertEquals("content://30", home.tracks.first().uri)
    }

    @Test
    fun everyChoiceOfWhereLibraryOpensIsAPage() {
        LibraryStartTab.entries.forEach { assertEquals(it.name, LibraryPage.of(it).name) }
    }
}
