package dev.geode.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** An .lrc next to a song in an added folder is picked by the song's own name. */
class LyricsSiblingTest {
    private val folder = mapOf("m/a.song.mp3" to "A.Song.mp3", "m/b.lrc" to "B.lrc", "m/a.lrc" to "a.song.LRC")

    @Test
    fun theLrcNamedLikeTheSongIsItsSidecar() {
        assertEquals("m/a.lrc", LyricsLoader.lrcSibling(folder, "m/a.song.mp3"))
    }

    @Test
    fun aSongTheFolderDoesNotListHasNone() {
        assertNull(LyricsLoader.lrcSibling(folder, "m/gone.mp3"))
    }
}
