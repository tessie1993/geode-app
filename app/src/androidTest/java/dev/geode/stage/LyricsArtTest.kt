package dev.geode.stage

import android.graphics.Bitmap
import android.graphics.Color
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.geode.engine.bridge.TagsNative
import dev.geode.model.LyricLine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Lyric lines as Android draws them: every script, wrapped inside the frame's margins, white in a dark outline. */
@RunWith(AndroidJUnit4::class)
class LyricsArtTest {
    private val frames = listOf(1920 to 1080, 1080 to 1920, 1080 to 1080)
    private val lines =
        listOf(
            "Hey",
            "A much longer line that a singer takes a whole breath for and that no phone shows in one row",
            "أغنية طويلة تكتب من اليمين إلى اليسار",
            "שיר 2 with both ways",
            "Emoji 🎵👩‍👩‍👧 too",
            "word ".repeat(300),
        )

    @Test
    fun everyLineStaysInsideTheFrame() {
        for ((width, height) in frames) {
            val art = LyricsArt(width, height)
            for (line in lines) {
                val tile = checkNotNull(art.draw(line)) { line }
                val at = TagsNative.lyricsPlace(width, height, tile.width, tile.height, 0)
                val left = (at shr 32).toInt()
                val top = at.toInt()
                assertTrue("$width x $height across: $line", left >= 0 && left + tile.width <= width)
                assertTrue("$width x $height down: $line", top >= height / 3 && top + tile.height < height)
                assertTrue("white text: $line", tile.count { Color.red(it) > 250 && Color.green(it) > 250 && Color.alpha(it) == 255 } > 0)
                assertTrue("a dark outline: $line", tile.count { Color.red(it) < 40 && Color.alpha(it) > 180 } > 0)
                assertTrue("a clear edge: $line", (0 until tile.width).all { Color.alpha(tile.getPixel(it, 0)) < 40 })
            }
        }
    }

    @Test
    fun aBlankLineHasNoTile() {
        assertNull(LyricsArt(1080, 1920).draw("   "))
    }

    @Test
    fun aVideosLinesAreHandedOverAsAskedUntilThereAreNoMore() {
        val asked = ArrayDeque(listOf(1, 0, 2, -1))
        val got = mutableListOf<Int>()
        LyricsArt(1080, 1920).answer(
            listOf(LyricLine(0, "one"), LyricLine(1000, "a second, longer line"), LyricLine(2000, "")),
            next = { asked.removeFirst() },
            put = { line, rgba, width, height ->
                got += line
                if (line == 2) assertNull(rgba) else assertNotNull(rgba)
                assertTrue(rgba == null || (rgba.isDirect && rgba.capacity() >= width * height * 4))
                true
            },
        )
        assertEquals(listOf(1, 0, 2), got)
    }

    private fun Bitmap.count(matches: (Int) -> Boolean): Int {
        val pixels = IntArray(width * height)
        getPixels(pixels, 0, width, 0, 0, width, height)
        return pixels.count(matches)
    }
}
