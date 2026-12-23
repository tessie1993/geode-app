package dev.geode.ui

import android.util.LruCache
import androidx.annotation.StringRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.C
import dev.geode.R
import dev.geode.data.SongPlan
import dev.geode.data.SongShape
import dev.geode.geodeContainer
import dev.geode.ui.theme.GroundTint
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlin.math.max

/** A song's loudness from start to end, 0..1 a bar: what its waveform draws. */
@Immutable
internal class SongLevels(
    val bars: FloatArray,
)

/** One part of a song (its intro, a drop) and where it starts. */
@Immutable
internal data class SongPart(
    val startMs: Long,
    @param:StringRes val name: Int,
)

/** What an analysed song looks like: its wave and its parts in order. Null wherever a song was never analysed. */
@Immutable
internal class SongOutline(
    val levels: SongLevels,
    val parts: List<SongPart>,
)

/**
 * What song [uri] looks like, or null while nothing has analysed it. An analysed song's map is read once and kept while
 * the app runs, so a list scrolls over it. A song without one is looked up again when an analysis finishes.
 */
@Composable
internal fun rememberSongOutline(uri: String?): SongOutline? {
    val context = LocalContext.current
    val analyser = remember(context) { context.geodeContainer.songAnalyser }
    val ready by remember(analyser) { analyser.plan.map { it is SongPlan.Ready }.distinctUntilChanged() }
        .collectAsStateWithLifecycle(false)
    var outline by remember(uri) { mutableStateOf(uri?.let(outlines::get)) }
    LaunchedEffect(uri, ready) {
        if (uri == null || outline != null) return@LaunchedEffect
        outline = analyser.keptShape(uri.toUri())?.let(::outlineOf)?.also { outlines.put(uri, it) }
    }
    return outline
}

private fun outlineOf(shape: SongShape) =
    SongOutline(
        SongLevels(shape.levels.toFloatArray()),
        shape.sections.map { SongPart(it.startMs, partName(it.kind)) },
    )

@StringRes
private fun partName(kind: SongShape.Kind): Int =
    when (kind) {
        SongShape.Kind.INTRO -> R.string.part_intro
        SongShape.Kind.VERSE -> R.string.part_verse
        SongShape.Kind.BUILD -> R.string.part_build
        SongShape.Kind.DROP -> R.string.part_drop
        SongShape.Kind.BREAKDOWN -> R.string.part_breakdown
        SongShape.Kind.OUTRO -> R.string.part_outro
    }

/** The outlines already read, by song. */
private val outlines = LruCache<String, SongOutline>(OUTLINES_KEPT)
private const val OUTLINES_KEPT = 200

/**
 * The song as its seek bar: tap or drag anywhere on it to seek. With [levels] it draws the song's own waveform, the
 * played part in the accent; without (not analysed yet, a stream, another app) a plain band in its place, so the
 * control never changes size. [barWidth] is one bar and its gap.
 */
@Composable
internal fun SongSeekBar(
    positionMs: () -> Long,
    durationMs: Long,
    levels: SongLevels?,
    onSeek: (Float) -> Unit,
    modifier: Modifier = Modifier,
    loopStartMs: Long? = null,
    loopEndMs: Long? = null,
    barWidth: Dp = 4.dp,
    waveHeight: Dp = 58.dp,
    unplayed: Color = GroundTint.from(MaterialTheme.colorScheme.primary).unplayed,
    playhead: Boolean = true,
) {
    var dragFraction by remember { mutableFloatStateOf(-1f) }
    var focused by remember { mutableStateOf(false) }
    // Read where it is drawn: a tick or a drag redraws the bar instead of recomposing it.
    val playedNow = {
        if (dragFraction >= 0f) {
            dragFraction
        } else if (durationMs > 0) {
            (positionMs() / durationMs.toFloat()).coerceIn(0f, 1f)
        } else {
            0f
        }
    }
    val accent = MaterialTheme.colorScheme.primary
    val head = MaterialTheme.colorScheme.onSurface
    // The spoken position changes once a second, so the bar recomposes then and not per tick or drag event.
    val positionLabel by remember(positionMs, durationMs) {
        derivedStateOf { formatClock(if (dragFraction >= 0f) (dragFraction * durationMs).toLong() else positionMs()) }
    }
    val seekDescription = stringResource(R.string.seek_description, positionLabel, formatClock(durationMs))
    Canvas(
        modifier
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
                if (event.type == KeyEventType.KeyDown) onSeek(((positionMs() + stepMs) / durationMs.toFloat()).coerceIn(0f, 1f))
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
        val wave = waveHeight.toPx().coerceAtMost(size.height)
        val mid = size.height / 2f
        if (loopStartMs != null && durationMs > 0) {
            val from = (loopStartMs / durationMs.toFloat()).coerceIn(0f, 1f) * size.width
            val to = ((loopEndMs ?: durationMs) / durationMs.toFloat()).coerceIn(0f, 1f) * size.width
            drawRect(accent.copy(alpha = LOOP_ALPHA), Offset(from, mid - wave / 2f), Size((to - from).coerceAtLeast(2f), wave))
        }
        drawWave(levels, played, accent, unplayed, wave, barWidth.toPx())
        val x = (size.width * played).coerceIn(1f, max(1f, size.width - 1f))
        if (playhead && durationMs > 0) {
            val tall = (wave + PLAYHEAD_OVER.toPx()).coerceAtMost(size.height)
            drawRect(head, Offset(x - PLAYHEAD.toPx() / 2f, mid - tall / 2f), Size(PLAYHEAD.toPx(), tall))
        }
        // The remote's place: a frame round the whole bar.
        if (focused) drawRect(accent, Offset(0f, mid - wave / 2f), Size(size.width, wave), style = Stroke(FOCUS.toPx()))
    }
}

/** [levels] as bars across the whole width around [middle], or a plain band when there are none. */
internal fun DrawScope.drawWave(
    levels: SongLevels?,
    played: Float,
    accent: Color,
    unplayed: Color,
    waveHeight: Float,
    step: Float,
    middle: Float = size.height / 2f,
) {
    val mid = middle
    if (levels == null || levels.bars.isEmpty()) {
        val band = (waveHeight * PLAIN_SHARE).coerceAtLeast(PLAIN_MIN.toPx())
        drawRect(unplayed, Offset(0f, mid - band / 2f), Size(size.width, band))
        drawRect(accent, Offset(0f, mid - band / 2f), Size(size.width * played, band))
        return
    }
    val count = (size.width / step).toInt().coerceAtLeast(1)
    val pitch = size.width / count
    val split = played * size.width
    for (i in 0 until count) {
        val h = (levels.peak(i, count) * waveHeight).coerceAtLeast(BAR_MIN.toPx())
        val x = i * pitch + pitch * BAR_GAP / 2f
        drawRect(if (x < split) accent else unplayed, Offset(x, mid - h / 2f), Size(pitch * (1f - BAR_GAP), h))
    }
}

/** The loudest level under bar [i] of [count], so a narrow wave keeps its peaks. */
internal fun SongLevels.peak(
    i: Int,
    count: Int,
): Float {
    val from = i * bars.size / count
    val to = ((i + 1) * bars.size / count).coerceIn(from + 1, max(from + 1, bars.size))
    var peak = 0f
    for (k in from until to) peak = max(peak, bars.getOrElse(k) { 0f })
    return peak.coerceIn(0f, 1f)
}

private const val LOOP_ALPHA = 0.22f
private val PLAYHEAD = 2.dp
private val PLAYHEAD_OVER = 8.dp
private val FOCUS = 2.dp

/** The plain band's share of the wave it stands in for. */
private const val PLAIN_SHARE = 0.16f
private val PLAIN_MIN = 3.dp
private val BAR_MIN = 2.dp
private const val BAR_GAP = 0.36f
