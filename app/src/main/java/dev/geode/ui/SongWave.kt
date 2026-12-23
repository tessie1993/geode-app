package dev.geode.ui

import android.util.LruCache
import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.SongPlan
import dev.geode.data.SongShape
import dev.geode.geodeContainer
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlin.math.max

/** A song's loudness from start to end, 0..1 a bar: the small wave in a song's row. */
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

/** What an analysed song looks like: its loudness and its parts in order. Null wherever a song was never analysed. */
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

/** [levels] as bars across the whole width, or a plain band when there are none. */
internal fun DrawScope.drawWave(
    levels: SongLevels?,
    played: Float,
    accent: Color,
    unplayed: Color,
    waveHeight: Float,
    step: Float,
) {
    val mid = size.height / 2f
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

/** The plain band's share of the wave it stands in for. */
private const val PLAIN_SHARE = 0.16f
private val PLAIN_MIN = 3.dp
private val BAR_MIN = 2.dp
private const val BAR_GAP = 0.36f
