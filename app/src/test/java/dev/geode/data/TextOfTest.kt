package dev.geode.data

import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.nio.charset.Charset

/** Lyrics and playlists written on a PC in its own code page read as they were typed. */
@RunWith(RobolectricTestRunner::class)
class TextOfTest {
    private fun assertReads(
        text: String,
        charset: String,
    ) = assertEquals(charset, text, textOf(text.toByteArray(Charset.forName(charset))))

    @Test
    fun lyricsInAnotherCodePage() {
        assertReads("[00:01.00]夜空に星が光る\n[00:05.00]君の声が聞こえる\n[00:09.50]どこまでも歩いていく", "Shift_JIS")
        assertReads("[00:01.00]我在这里等你\n[00:05.00]夜空中最亮的星\n[00:09.50]今天的风很大", "GBK")
        assertReads("[00:01.00]사랑해 그대만을\n[00:05.00]밤하늘의 별", "EUC-KR")
        assertReads("[00:01.00]Я помню чудное мгновенье\n[00:05.00]Передо мной явилась ты", "windows-1251")
    }

    @Test
    fun aFewAccentsInAPlaylist() {
        assertReads("#EXTM3U\n#EXTINF:200,Beyoncé - Déjà Vu\nMusic\\Beyoncé\\Déjà Vu.mp3\n", "windows-1252")
    }

    @Test
    fun aByteOrderMarkIsReadAndDropped() {
        for (charset in listOf("UTF-8", "UTF-16LE", "UTF-16BE")) {
            assertEquals(charset, "[00:01.00]Là-bas", textOf("\uFEFF[00:01.00]Là-bas".toByteArray(Charset.forName(charset))))
        }
    }
}
