package dev.geode.data

import android.icu.text.CharsetDetector
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.charset.Charset

/**
 * How much of a picked document is read, by what it claims to be. Its size is whatever the user (or the
 * provider) hands over, so a read stops at the cap and fails instead of filling the heap or the disk.
 */
enum class ReadCap(
    val bytes: Long,
) {
    PRESET(4L * MIB),

    // core/library/Lyrics.hpp sizes kMaxLyricsTextBytes to this.
    LYRICS(1L * MIB),
    PLAYLIST(8L * MIB),
    CUBE(32L * MIB),
    ;

    /** Copies [input] into [out]; throws [IOException] once it runs past the cap. */
    fun copy(
        input: InputStream,
        out: OutputStream,
    ): Long {
        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
        var total = 0L
        while (true) {
            val n = input.read(buffer)
            if (n < 0) return total
            total += n
            if (total > bytes) throw IOException("larger than a ${name.lowercase()} file")
            out.write(buffer, 0, n)
        }
    }

    fun read(input: InputStream): ByteArray = ByteArrayOutputStream().also { copy(input, it) }.toByteArray()

    fun text(input: InputStream): String = textOf(read(input))
}

/**
 * [bytes] as text: UTF-8 when they are, else the charset the platform finds in them (a byte order mark, or how the
 * letters fall), since many .lrc and .m3u files were written on a PC in its own code page. A file too short to tell is
 * read as Western European. No byte order mark stays.
 */
internal fun textOf(bytes: ByteArray): String {
    val utf8 =
        runCatching {
            Charsets.UTF_8
                .newDecoder()
                .decode(ByteBuffer.wrap(bytes))
                .toString()
        }.getOrNull()
    val text =
        utf8 ?: runCatching {
            CharsetDetector()
                .setText(bytes)
                .detect()
                ?.takeIf { it.confidence >= SURE_ENOUGH }
                ?.string
        }.getOrNull()
    return (text ?: bytes.toString(Charset.forName("windows-1252"))).removePrefix("\uFEFF")
}

/** Of 100. A few accents in a playlist of names give about 10 and the wrong charset, a line of lyrics over 20. */
private const val SURE_ENOUGH = 20

private const val MIB = 1024L * 1024L
