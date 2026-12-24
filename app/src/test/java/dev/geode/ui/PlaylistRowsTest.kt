package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/** The rows of an open playlist: a key each, and where a dragged one lands. */
class PlaylistRowsTest {
    @Test
    fun aTrackThatIsInThePlaylistTwiceHasTwoKeys() {
        val keys = playlistRowKeys("Mix", listOf("a", "b", "a", "a"))
        assertEquals(4, keys.toSet().size)
    }

    @Test
    fun aMovedTrackTakesItsKeyAlong() {
        val before = playlistRowKeys("Mix", listOf("a", "b", "c"))
        val after = playlistRowKeys("Mix", listOf("b", "c", "a"))
        assertEquals(listOf(before[1], before[2], before[0]), after)
    }

    @Test
    fun theSameTrackInAnotherPlaylistIsAnotherRow() {
        assertNotEquals(playlistRowKeys("Mix", listOf("a")), playlistRowKeys("Other", listOf("a")))
    }

    @Test
    fun aDraggedRowLandsInTheNearestSlotOfThePlaylist() {
        assertEquals(1, playlistDropIndex(from = 1, offsetPx = 40f, rowHeightPx = 100, count = 4))
        assertEquals(2, playlistDropIndex(from = 1, offsetPx = 60f, rowHeightPx = 100, count = 4))
        assertEquals(0, playlistDropIndex(from = 1, offsetPx = -900f, rowHeightPx = 100, count = 4))
        assertEquals(3, playlistDropIndex(from = 1, offsetPx = 900f, rowHeightPx = 100, count = 4))
    }

    @Test
    fun theRowsBetweenMakeRoomForTheDraggedOne() {
        assertEquals(listOf(0, 0, -1, -1, 0), (0..4).map { playlistRowShift(it, from = 1, to = 3) })
        assertEquals(listOf(0, 1, 1, 0, 0), (0..4).map { playlistRowShift(it, from = 3, to = 1) })
    }
}
