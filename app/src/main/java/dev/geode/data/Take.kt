package dev.geode.data

import android.content.Context
import android.content.res.AssetFileDescriptor
import androidx.annotation.WorkerThread
import androidx.core.net.toUri
import dev.geode.engine.bridge.SongMapNative

/**
 * Which play of a song a render draws. By default the one on screen now, so the video is the film the user just saw.
 * [newSeed]: one nobody has seen, another each time. [takePath]: a recording made again, over [song].
 */
data class RenderPlay(
    val takePath: String = "",
    val newSeed: Boolean = false,
    val song: String? = null,
)

/**
 * How a live recording was played: the song, where in it the video starts, its size, and the native file with the seed
 * and every change of the look ([path]; core/output/Take). A recording has one when the song ran on beside it from
 * start to end, so it can be rendered again in any size.
 */
data class Take(
    val song: String,
    val startMs: Long,
    val durationMs: Long,
    val width: Int,
    val height: Int,
    val fps: Int,
    val sceneId: String,
    val path: String,
) {
    companion object {
        private const val LINES = 8

        /** The take of the video at [uri], found by the video's own bytes; null for one that has none. */
        @WorkerThread
        fun of(
            context: Context,
            uri: String,
        ): Take? =
            runCatching {
                context.contentResolver.openAssetFileDescriptor(uri.toUri(), "r")?.use { afd ->
                    val length = afd.declaredLength
                    val offset = if (length == AssetFileDescriptor.UNKNOWN_LENGTH) 0L else afd.startOffset
                    parse(SongMapNative.takeFind(afd.parcelFileDescriptor.fd, offset, length).orEmpty())
                }
            }.getOrNull()

        /** Native's lines, in [Take]'s order. */
        internal fun parse(text: String): Take? {
            val l = text.split('\n')
            if (l.size < LINES) return null
            return Take(l[0], l[1].toLong(), l[2].toLong(), l[3].toInt(), l[4].toInt(), l[5].toInt(), l[6], l[7])
        }
    }
}
