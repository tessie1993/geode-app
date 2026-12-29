package dev.geode.stage

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.text.LineBreaker
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import dev.geode.engine.bridge.TagsNative
import dev.geode.model.LyricLine
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.ceil
import kotlin.math.floor

/**
 * Lyric lines as pictures over a [frameWidth] by [frameHeight] frame, for the live view and for a video alike: white
 * text with a dark outline and a soft shadow, wrapped and centred, one tile a line. How large, how wide and how many
 * lines are native (`core/library/LyricsShow`); laying the text out is Android's, right-to-left lines and emoji with
 * it. One thread at a time, never the one that draws the frames.
 */
internal class LyricsArt(
    frameWidth: Int,
    frameHeight: Int,
) {
    private val look = FloatArray(PAINT_FLOATS).also { TagsNative.lyricsPaint(frameWidth, frameHeight, it) }
    private val maxWidth = look[0].toInt()
    private val maxHeight = look[1].toInt()
    private val maxLines = look[2].toInt()
    private val paint =
        TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            strokeJoin = Paint.Join.ROUND
        }

    /** [text]'s tile, or null when there is nothing in it to see. */
    fun draw(text: String): Bitmap? {
        val line = shortened(text)
        if (line.isEmpty()) return null
        val layout = fitted(line)
        var left = maxWidth.toFloat()
        var right = 0f
        for (i in 0 until layout.lineCount) {
            left = minOf(left, layout.getLineLeft(i))
            right = maxOf(right, layout.getLineRight(i))
        }
        if (right <= left || layout.height <= 0) return null
        left = floor(left)
        val em = paint.textSize
        val pad = ceil(look[PAD_EM] * em)
        val width = (ceil(right - left) + 2 * pad).toInt()
        val height = (layout.height + 2 * pad).toInt()
        val tile = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(tile)
        canvas.translate(pad - left, pad)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = look[OUTLINE_EM] * em
        paint.color = Color.argb(OUTLINE_ALPHA, 0, 0, 0)
        paint.setShadowLayer(look[SHADOW_EM] * em, 0f, 0f, Color.BLACK)
        layout.draw(canvas)
        paint.clearShadowLayer()
        paint.style = Paint.Style.FILL
        paint.color = Color.WHITE
        layout.draw(canvas)
        return tile
    }

    /**
     * Draws the lines [next] names, one after the other, and hands each to [put], until [next] names none (-1). [put]
     * copies the pixels: one buffer serves the whole song. A line with nothing to see goes over as null.
     */
    fun answer(
        lines: List<LyricLine>,
        next: () -> Int,
        put: (line: Int, rgba: ByteBuffer?, width: Int, height: Int) -> Boolean,
    ) {
        var buffer: ByteBuffer? = null
        while (true) {
            val line = next()
            if (line < 0) return
            val tile = draw(lines[line].text)
            val rgba =
                tile?.let {
                    val roomy = buffer?.takeIf { b -> b.capacity() >= it.byteCount } ?: ByteBuffer.allocateDirect(it.byteCount)
                    roomy.clear()
                    it.copyPixelsToBuffer(roomy.order(ByteOrder.nativeOrder()))
                    roomy.also { b -> buffer = b }
                }
            check(put(line, rgba, tile?.width ?: 0, tile?.height ?: 0)) { "a lyric line did not reach the render" }
            tile?.recycle()
        }
    }

    /** The largest size at which all of [line] fits, else the smallest, cut with an ellipsis. */
    private fun fitted(line: String): StaticLayout {
        lateinit var layout: StaticLayout
        for (i in FIRST_SIZE until PAINT_FLOATS) {
            paint.textSize = look[i]
            layout =
                StaticLayout.Builder
                    .obtain(line, 0, line.length, paint, maxWidth)
                    .setAlignment(Layout.Alignment.ALIGN_CENTER)
                    .setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR)
                    .setBreakStrategy(LineBreaker.BREAK_STRATEGY_BALANCED)
                    .setUseLineSpacingFromFallbacks(true)
                    .setMaxLines(maxLines)
                    .setEllipsize(TextUtils.TruncateAt.END)
                    .build()
            if (layout.height <= maxHeight && layout.getEllipsisCount(layout.lineCount - 1) == 0) break
        }
        return layout
    }

    internal companion object {
        private const val PAINT_FLOATS = 9
        private const val OUTLINE_EM = 3
        private const val SHADOW_EM = 4
        private const val PAD_EM = 5
        private const val FIRST_SIZE = 6
        private const val OUTLINE_ALPHA = 215

        // Far more than ever fits: a whole song on one line of a broken .lrc is not laid out only to be cut off.
        internal const val MAX_CHARS = 400

        /** [text] without the space around it, at most [MAX_CHARS] long and never cut inside a character. */
        internal fun shortened(text: String): String {
            val line = text.trim()
            if (line.length <= MAX_CHARS) return line
            return line.substring(0, if (line[MAX_CHARS - 1].isHighSurrogate()) MAX_CHARS - 1 else MAX_CHARS)
        }
    }
}
