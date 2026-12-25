package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.media3.common.C
import dev.geode.R
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.palette

/**
 * The song as one slim line: what has played lit, and the theme's handle where it is. Tap or drag anywhere on it to
 * seek; it takes a full touch target around the line. Where the song was analysed the line is parted at the borders of
 * its [parts], so a drop can be aimed at; without parts it is whole, and nothing moves when they come in. The A-B loop
 * is a lit band with a mark at each end. Without a length ([durationMs] 0) it has no handle: there is nowhere to go.
 */
@Composable
internal fun SongSeekLine(
    positionMs: () -> Long,
    durationMs: Long,
    parts: List<SongPart>,
    onSeek: (Float) -> Unit,
    modifier: Modifier = Modifier,
    loopStartMs: Long? = null,
    loopEndMs: Long? = null,
    unplayed: Color = LocalSkin.current.grounds(MaterialTheme.colorScheme.primary).unplayed,
) {
    val finish = LocalSkin.current.finish
    val palette = palette()
    // Keyed as the gesture is: a song that ends under the finger restarts it without onDragEnd or onDragCancel.
    var dragFraction by remember(durationMs) { mutableFloatStateOf(-1f) }
    var focused by remember { mutableStateOf(false) }
    val stretches = remember(parts, durationMs) { songStretches(parts, durationMs) }
    // Read where it is drawn: a tick or a drag redraws the line instead of recomposing it.
    val playedNow = { if (dragFraction >= 0f) dragFraction else playedShare(positionMs(), durationMs) }
    val accent = MaterialTheme.colorScheme.primary
    // The spoken position changes once a second, so the line recomposes then and not per tick or drag event.
    val positionLabel by remember(positionMs, durationMs) {
        derivedStateOf { formatClock(if (dragFraction >= 0f) (dragFraction * durationMs).toLong() else positionMs()) }
    }
    val seekDescription = stringResource(R.string.seek_description, positionLabel, formatClock(durationMs))
    Canvas(
        modifier
            .height(GeodeSpacing.TouchTarget)
            // A layer of its own: a tick redraws this line, not the page it is on.
            .graphicsLayer()
            .semantics {
                contentDescription = seekDescription
                progressBarRangeInfo = ProgressBarRangeInfo(playedNow(), 0f..1f)
                setProgress { target ->
                    onSeek(target.coerceIn(0f, 1f))
                    true
                }
            }.onKeyEvent { event ->
                // D-pad and arrow keys step as the remote's rewind and fast-forward do (TV-PC):
                // Media3's default seek-back and seek-forward increments.
                val stepMs =
                    when (event.key) {
                        Key.DirectionLeft -> -C.DEFAULT_SEEK_BACK_INCREMENT_MS
                        Key.DirectionRight -> C.DEFAULT_SEEK_FORWARD_INCREMENT_MS
                        else -> return@onKeyEvent false
                    }
                if (durationMs <= 0) return@onKeyEvent false
                if (event.type == KeyEventType.KeyDown) onSeek(playedShare(positionMs() + stepMs, durationMs))
                true
            }.onFocusChanged { focused = it.isFocused }
            .focusable()
            .pointerInput(durationMs) {
                detectTapGestures { offset -> onSeek((offset.x / size.width.toFloat()).coerceIn(0f, 1f)) }
            }.pointerInput(durationMs) {
                detectHorizontalDragGestures(
                    onDragStart = { offset -> dragFraction = (offset.x / size.width.toFloat()).coerceIn(0f, 1f) },
                    onDragEnd = {
                        if (dragFraction >= 0f) onSeek(dragFraction)
                        dragFraction = -1f
                    },
                    onDragCancel = { dragFraction = -1f },
                ) { change, dragAmount ->
                    change.consume()
                    dragFraction = (dragFraction + dragAmount / size.width.toFloat()).coerceIn(0f, 1f)
                }
            },
    ) {
        val played = playedNow()
        if (loopStartMs != null && durationMs > 0) {
            drawLoop(playedShare(loopStartMs, durationMs), loopEndMs?.let { playedShare(it, durationMs) }, accent)
        }
        drawStretches(stretches, played, finish.played(palette), unplayed)
        if (durationMs <= 0) return@Canvas
        val at = Offset(size.width * played, lineY)
        with(finish) { handle(palette, at, (if (dragFraction >= 0f) HANDLE_HELD else HANDLE).toPx()) }
        // The remote's place: a ring round the handle.
        if (focused) drawCircle(accent, FOCUS_RING.toPx(), at, style = Stroke(FOCUS.toPx()))
    }
}

/** How far into the song [positionMs] is, 0..1; 0 while its length is not known. */
internal fun playedShare(
    positionMs: Long,
    durationMs: Long,
): Float = if (durationMs > 0) (positionMs / durationMs.toFloat()).coerceIn(0f, 1f) else 0f

/** One unbroken piece of the seek line, as shares of the song. */
internal data class Stretch(
    val from: Float,
    val to: Float,
)

/** The line's pieces: one for each of the [parts], together the whole song; one alone without parts or a length. */
internal fun songStretches(
    parts: List<SongPart>,
    durationMs: Long,
): List<Stretch> {
    if (durationMs <= 0) return listOf(Stretch(0f, 1f))
    val borders =
        parts
            .map { playedShare(it.startMs, durationMs) }
            .filter { it > 0f && it < 1f }
            .distinct()
            .sorted()
    return (listOf(0f) + borders + 1f).zipWithNext(::Stretch)
}

/** Where the line runs: low in the touch target, so the part's name fits over it and the clocks come close under it. */
private val DrawScope.lineY: Float get() = size.height - LINE_FOOT.toPx()

private fun DrawScope.drawStretches(
    stretches: List<Stretch>,
    played: Float,
    lit: Brush,
    unplayed: Color,
) {
    val thick = TRACK.toPx()
    val top = lineY - thick / 2f
    val round = CornerRadius(thick / 2f)
    val gap = GAP.toPx() / 2f
    val head = played * size.width
    stretches.forEach { stretch ->
        val from = stretch.from * size.width + if (stretch.from > 0f) gap else 0f
        // A part shorter than the gaps keeps a dot of line, so it is never lost.
        val to = (stretch.to * size.width - if (stretch.to < 1f) gap else 0f).coerceAtLeast(from + thick)
        drawRoundRect(unplayed, Offset(from, top), Size(to - from, thick), round)
        val done = to.coerceAtMost(head) - from
        if (done > 0f) drawRoundRect(lit, Offset(from, top), Size(done, thick), round)
    }
}

/** The loop from A to B, or from A to the song's end while [to] is not set yet. */
private fun DrawScope.drawLoop(
    from: Float,
    to: Float?,
    accent: Color,
) {
    val tall = LOOP.toPx()
    val top = lineY - tall / 2f
    val start = from * size.width
    val end = (to ?: 1f) * size.width
    val mark = Size(LOOP_MARK.toPx(), tall)
    drawRect(accent.copy(alpha = LOOP_ALPHA), Offset(start, top), Size((end - start).coerceAtLeast(0f), tall))
    drawRect(accent, Offset(start - mark.width / 2f, top), mark)
    if (to != null) drawRect(accent, Offset(end - mark.width / 2f, top), mark)
}

/**
 * The name of the part of the song playing now, over the place in the line where that part starts. Empty, at the same
 * height, for a song never analysed, so the line under it does not move when the parts come in.
 */
@Composable
internal fun SongPartName(
    parts: List<SongPart>,
    positionMs: () -> Long,
    durationMs: Long,
    modifier: Modifier = Modifier,
) {
    // Derived: only the song entering another part recomposes, not every tick.
    val now by remember(parts, positionMs) { derivedStateOf { parts.indexOfLast { it.startMs <= positionMs() } } }
    val part = parts.getOrNull(now)?.takeIf { durationMs > 0 }
    val start = playedShare(part?.startMs ?: 0L, durationMs)
    Text(
        part?.let { stringResource(it.name) }.orEmpty(),
        modifier.fillMaxWidth().layout { measurable, constraints ->
            val name = measurable.measure(constraints.copy(minWidth = 0))
            val room = (constraints.maxWidth - name.width).coerceAtLeast(0)
            layout(constraints.maxWidth, name.height) {
                name.place((start * constraints.maxWidth).toInt().coerceAtMost(room), 0)
            }
        },
        style = MaterialTheme.typography.labelMedium,
        fontWeight = FontWeight.SemiBold,
        color = accentTextColor(),
        maxLines = 1,
    )
}

private val LINE_FOOT = 15.dp
private val TRACK = 4.dp
private val GAP = 4.dp
private val HANDLE = 8.dp
private val HANDLE_HELD = 11.dp

/** From the foot of the line's target to over its held handle: what stands over the line stays above this. */
internal val HANDLE_ROOM = LINE_FOOT + HANDLE_HELD
private val FOCUS_RING = 14.dp
private val FOCUS = 2.dp
private val LOOP = 18.dp
private val LOOP_MARK = 2.dp
private const val LOOP_ALPHA = 0.22f
