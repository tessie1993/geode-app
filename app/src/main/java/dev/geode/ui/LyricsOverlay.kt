package dev.geode.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntRect
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import dev.geode.data.Lyrics
import dev.geode.engine.bridge.TagsNative
import dev.geode.stage.LyricsArt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.withContext

/**
 * The line of the playing song's timed lyrics sung now, over the visual (Settings › Lyrics): drawn right after the
 * stage and so under every control. The line, its fade, its look and its place are native (`core/library/LyricsShow`),
 * the ones a video is given, so one place in the song looks alike in both.
 *
 * Nothing without timed lyrics, and nothing while the sound is not this song's: another app's, or the microphone's
 * over a paused song. Not read out: TalkBack has the lines in Settings › Lyrics.
 */
@Composable
internal fun LyricsOverlay(
    viewModel: PlayerViewModel,
    stage: State<IntRect>,
    fades: Boolean,
) {
    val feet = LocalStageFeet.current
    val lyrics by viewModel.lyrics.collectAsStateWithLifecycle()
    val player by viewModel.uiState.collectAsStateWithLifecycle()
    val external by viewModel.externalAudio.collectAsStateWithLifecycle()
    val mic by viewModel.micState.collectAsStateWithLifecycle()
    val sung = lyrics?.takeIf { it.synced && !external.active && (player.isPlaying || !mic.active) } ?: return
    val size by remember(stage) { derivedStateOf { stage.value.size } }
    if (size.width <= 0 || size.height <= 0) return
    val cue = remember(sung) { ShownCue(sung) }
    val tiles = remember(sung, size) { LineTiles<ImageBitmap>() }
    LaunchedEffect(cue, tiles) {
        val art = withContext(Dispatchers.Default) { LyricsArt(size.width, size.height) }
        snapshotFlow { cue.line }.collectLatest { line ->
            for (missing in tiles.keep(line, cue.next(), cue.previous)) {
                val tile =
                    withContext(Dispatchers.Default) {
                        art.draw(sung.lines[missing].text)?.also(Bitmap::prepareToDraw)?.asImageBitmap()
                    }
                tiles.put(missing, tile)
            }
        }
    }
    val settings: SettingsViewModel = geodeViewModel()
    val prefs by settings.playerPrefs.collectAsStateWithLifecycle()
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(cue, lifecycle, player.isPlaying, prefs.speed, prefs.pictureDelayMs, fades) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            // Each tick of the position, and each seek, looks afresh; between them this wakes for the next line alone,
            // and on every frame only while one fades.
            viewModel.positionMs.collectLatest {
                do {
                    // The delay is time on the clock (sound/interp/PlayoutClock), the place is the song's.
                    val songMs = viewModel.songPositionMs() - (prefs.pictureDelayMs * prefs.speed).toLong()
                    cue.moveTo(songMs, fades)
                    if (cue.fading) withFrameNanos { } else delay(cue.untilNext(songMs, prefs.speed))
                } while (player.isPlaying)
            }
        }
    }
    Canvas(Modifier.fillMaxSize()) {
        val area = stage.value
        drawLine(tiles[cue.previous], cue.previousAlpha, area, feet.px)
        drawLine(tiles[cue.line], cue.alpha, area, feet.px)
    }
}

private fun DrawScope.drawLine(
    tile: ImageBitmap?,
    alpha: Float,
    area: IntRect,
    foot: Int,
) {
    if (tile == null || alpha <= 0f) return
    val at = TagsNative.lyricsPlace(area.width, area.height, tile.width, tile.height, foot)
    drawImage(tile, Offset((area.left + (at shr Int.SIZE_BITS).toInt()).toFloat(), (area.top + at.toInt()).toFloat()), alpha)
}

/** What [lyrics] show at the place in the song it was last moved to. Drawing reads it; nothing recomposes for it. */
@Stable
private class ShownCue(
    private val lyrics: Lyrics,
) {
    var line by mutableIntStateOf(-1)
        private set
    var alpha by mutableFloatStateOf(0f)
        private set
    var previous by mutableIntStateOf(-1)
        private set
    var previousAlpha by mutableFloatStateOf(0f)
        private set
    private val out = FloatArray(CUE_FLOATS)

    val fading: Boolean get() = line >= 0 && alpha < 1f

    fun moveTo(
        songMs: Long,
        fades: Boolean,
    ) {
        line = TagsNative.lyricsCueAt(lyrics.timesMs, songMs, fades, out)
        alpha = out[0]
        previous = out[1].toInt()
        previousAlpha = out[2]
    }

    /** The line shown after this one, the last of those with its stamp; -1 after the last. */
    fun next(): Int = lyrics.timesMs.getOrNull(line + 1)?.let(lyrics::indexAt) ?: -1

    /** How long to wait at [speed] from [songMs] to the next line; a tick of the position comes first when it is far. */
    fun untilNext(
        songMs: Long,
        speed: Float,
    ): Long {
        val next = lyrics.timesMs.getOrNull(line + 1) ?: return IDLE_MS
        return ((next - songMs) / speed.coerceAtLeast(MIN_SPEED)).toLong().coerceIn(1L, IDLE_MS)
    }

    private companion object {
        const val CUE_FLOATS = 3
        const val IDLE_MS = 1000L
        const val MIN_SPEED = 0.1f
    }
}

/** The tiles of the line shown, of the one after it and of the one it fades over: never more, however long the song. */
@Stable
internal class LineTiles<T : Any> {
    private val lines = IntArray(KEPT) { NONE }
    private val tiles = arrayOfNulls<Any>(KEPT)

    // What a draw that read a tile watches; the arrays keep a frame's lookups free of boxed numbers.
    private var version by mutableIntStateOf(0)

    /** [line]'s tile; null when it is not here, or has nothing to see. */
    @Suppress("UNCHECKED_CAST")
    operator fun get(line: Int): T? {
        val at = if (version < 0 || line < 0) -1 else lines.indexOf(line)
        return if (at < 0) null else tiles[at] as T?
    }

    /** Lets every other line go; those still to draw, in the order they are needed. A line below 0 is none. */
    fun keep(
        line: Int,
        next: Int,
        previous: Int,
    ): List<Int> {
        val wanted = listOf(line, next, previous).filter { it >= 0 }.distinct()
        for (i in lines.indices) {
            if (lines[i] !in wanted) {
                lines[i] = NONE
                tiles[i] = null
            }
        }
        return wanted.filter { it !in lines }
    }

    /** Takes a line [keep] asked for; [tile] null when it has nothing to see. */
    fun put(
        line: Int,
        tile: T?,
    ) {
        val at = lines.indexOf(NONE)
        if (at < 0) return
        lines[at] = line
        tiles[at] = tile
        version++
    }

    /** How many lines are held. */
    val held: Int get() = lines.count { it != NONE }

    internal companion object {
        const val KEPT = 3
        private const val NONE = -1
    }
}

/** How high the controls at the visual's foot reach, in px: the lyrics stand above them ([marksStageFoot]). */
@Stable
internal class StageFeet {
    // By control, so a screen on its way out never clears what the next one said.
    private val heights = mutableStateMapOf<Any, Int>()

    val px: Int get() = heights.values.maxOrNull() ?: 0

    fun mark(
        control: Any,
        height: Int,
    ) {
        heights[control] = height
    }

    fun marked(control: Any): Boolean = control in heights

    fun clear(control: Any) {
        heights.remove(control)
    }
}

internal val LocalStageFeet = staticCompositionLocalOf { StageFeet() }

/**
 * Says how high these controls at the visual's foot reach. While they are not [awake] the height they had stands, so
 * the lyrics do not move up and down as controls come and go; [layout] is the arrangement a height holds for.
 */
@Composable
internal fun Modifier.marksStageFoot(
    awake: Boolean = true,
    layout: Any? = null,
): Modifier {
    val feet = LocalStageFeet.current
    val control = remember(feet, layout) { Any() }
    DisposableEffect(control) { onDispose { feet.clear(control) } }
    return onSizeChanged { if (awake || !feet.marked(control)) feet.mark(control, it.height) }
}
