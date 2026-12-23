package dev.geode.ui

import dev.geode.R
import org.junit.Assert.assertEquals
import org.junit.Test

/** Where the seek line parts at a song's borders, and how far along it a position is. */
class SeekLineTest {
    private fun parts(vararg startsMs: Long) = startsMs.map { SongPart(it, R.string.part_drop) }

    @Test
    fun `the line is one piece without parts or a length`() {
        val whole = listOf(Stretch(0f, 1f))
        assertEquals(whole, songStretches(emptyList(), 100_000))
        assertEquals(whole, songStretches(parts(0, 25_000), 0))
    }

    @Test
    fun `the line parts where a part starts and still covers the whole song`() {
        val stretches = songStretches(parts(0, 25_000, 50_000), 100_000)
        assertEquals(listOf(Stretch(0f, 0.25f), Stretch(0.25f, 0.5f), Stretch(0.5f, 1f)), stretches)
    }

    @Test
    fun `a border at the end, past it or twice makes no empty piece`() {
        val stretches = songStretches(parts(0, 50_000, 50_000, 100_000, 120_000), 100_000)
        assertEquals(listOf(Stretch(0f, 0.5f), Stretch(0.5f, 1f)), stretches)
    }

    @Test
    fun `a position is a share of the song, 0 while its length is unknown`() {
        assertEquals(0.5f, playedShare(50_000, 100_000), 0f)
        assertEquals(1f, playedShare(120_000, 100_000), 0f)
        assertEquals(0f, playedShare(-10_000, 100_000), 0f)
        assertEquals(0f, playedShare(50_000, 0), 0f)
    }
}
