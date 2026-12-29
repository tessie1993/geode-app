package dev.geode.ui

import dev.geode.stage.LyricsArt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the lyrics over the live picture keep between frames; the line and its fade are native (`lyrics_show_test.cpp`). */
class LyricsOverlayTest {
    @Test
    fun aWholeSongNeverHoldsMoreThanThreeTiles() {
        val tiles = LineTiles<String>()
        for (line in 0 until 500) {
            tiles.keep(line, line + 1, line - 1).forEach { tiles.put(it, "line $it") }
            assertTrue(tiles.held <= LineTiles.KEPT)
            assertEquals("line $line", tiles[line])
            assertEquals("the next line waits, drawn", "line ${line + 1}", tiles[line + 1])
        }
    }

    @Test
    fun onlyMissingLinesAreDrawnTheOneShownFirst() {
        val tiles = LineTiles<String>()
        assertEquals(listOf(4, 5, 3), tiles.keep(4, 5, 3))
        listOf(4, 5, 3).forEach { tiles.put(it, "$it") }
        assertEquals("playing on needs one more", listOf(6), tiles.keep(5, 6, 4))
        tiles.put(6, "6")
        assertNull("the line before the last is let go", tiles[3])
        assertEquals("a seek needs them all", listOf(90, 91, 89), tiles.keep(90, 91, 89))
        assertNull(tiles[5])
    }

    @Test
    fun beforeTheFirstLineOnlyTheFirstIsDrawn() {
        val tiles = LineTiles<String>()
        assertEquals(listOf(0), tiles.keep(-1, 0, -1))
        tiles.put(0, null)
        assertNull("a line with nothing to see", tiles[0])
        assertEquals("is not drawn again", emptyList<Int>(), tiles.keep(0, -1, -1))
        assertNull(tiles[-1])
    }

    @Test
    fun theHighestControlOnShowSetsTheFoot() {
        val feet = StageFeet()
        assertEquals(0, feet.px)
        feet.mark("player", 120)
        feet.mark("full screen", 300)
        assertEquals(300, feet.px)
        feet.clear("full screen")
        assertEquals(120, feet.px)
        assertFalse(feet.marked("full screen"))
    }

    @Test
    fun aLineIsTrimmedAndCutBetweenCharacters() {
        assertEquals("la la", LyricsArt.shortened("  la la \t"))
        assertEquals("", LyricsArt.shortened("   "))
        val emoji = "a" + "\uD83C\uDFB5".repeat(LyricsArt.MAX_CHARS)
        val cut = LyricsArt.shortened(emoji)
        assertEquals(LyricsArt.MAX_CHARS - 1, cut.length)
        assertTrue(cut.last().isLowSurrogate())
    }
}
