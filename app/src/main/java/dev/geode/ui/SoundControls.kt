@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.nativeKeyEvent
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.TABULAR_FIGURES
import dev.geode.ui.theme.litBar
import dev.geode.ui.theme.palette
import kotlin.math.roundToInt

/** One slider of the equalizer: its [value] between [min] and [max], [valueText] over it, [shortName] under it; [name] and [spoken] are heard. */
internal data class Fader(
    val name: String,
    val shortName: String,
    val valueText: String,
    val value: Float,
    val min: Float,
    val max: Float,
    val spoken: String = valueText,
) {
    /** 0 at the bottom of the track, 1 at the top. */
    val fraction: Float get() = if (max > min) ((value - min) / (max - min)).coerceIn(0f, 1f) else 0f
}

/** The equalizer as a desk: a fader a band with its value over it and its frequency under it, one curve through them all. */
@Composable
internal fun FaderDesk(
    faders: List<Fader>,
    onChange: (index: Int, value: Float) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    height: Dp = DESK_HEIGHT,
) {
    val cs = MaterialTheme.colorScheme
    val finish = LocalSkin.current.finish
    val palette = palette()
    Column(modifier.fillMaxWidth().alpha(if (enabled) 1f else OFF_ALPHA)) {
        FaderLabels(faders.map { it.valueText }, WIDEST_VALUE, strong = true)
        Box(Modifier.fillMaxWidth().height(height)) {
            Canvas(Modifier.fillMaxSize()) {
                if (faders.isEmpty()) return@Canvas
                val column = size.width / faders.size
                val top = FADER_TOUCH.toPx() / 2f
                val travel = size.height - 2 * top
                val end = TRACK_END.toPx()
                val points = faders.mapIndexed { i, f -> Offset((i + 0.5f) * column, top + (1f - f.fraction) * travel) }
                drawLine(cs.outlineVariant, Offset(0f, size.height / 2f), Offset(size.width, size.height / 2f), 1.dp.toPx())
                points.forEach {
                    drawLine(cs.outlineVariant, Offset(it.x, end), Offset(it.x, size.height - end), FADER_TRACK.toPx(), StrokeCap.Round)
                }
                val curve = Path()
                curve.moveTo(0f, points.first().y)
                (points + Offset(size.width, points.last().y)).fold(Offset(0f, points.first().y)) { a, b ->
                    val middle = (a.x + b.x) / 2f
                    curve.cubicTo(middle, a.y, middle, b.y, b.x, b.y)
                    b
                }
                drawPath(curve, finish.played(palette), style = Stroke(CURVE.toPx()))
            }
            Row(Modifier.fillMaxSize()) {
                faders.forEachIndexed { i, fader ->
                    FaderThumb(fader, enabled, { onChange(i, it) }, Modifier.weight(1f).fillMaxHeight())
                }
            }
        }
        val names = faders.map { it.shortName }
        FaderLabels(names, names, strong = false)
    }
}

/** A word over or under each fader, in letters as small as the widest of [widths] needs to fit there: ten bands leave each 35 dp. */
@Composable
private fun FaderLabels(
    texts: List<String>,
    widths: List<String>,
    strong: Boolean,
) {
    val type = MaterialTheme.typography
    val full = if (strong) type.titleSmall.copy(fontFeatureSettings = TABULAR_FIGURES) else type.labelMedium
    val measurer = rememberTextMeasurer()
    // The faders say both, name and value.
    BoxWithConstraints(Modifier.fillMaxWidth().clearAndSetSemantics {}) {
        val room = (constraints.maxWidth / texts.size.coerceAtLeast(1)) * LABEL_SHARE
        val needed = remember(measurer, widths, full) { widths.maxOfOrNull { measurer.measure(it, full, maxLines = 1).size.width } ?: 0 }
        val style = if (needed > room) full.copy(fontSize = full.fontSize * (room / needed)) else full
        Row(Modifier.fillMaxWidth()) {
            texts.forEach { text ->
                Text(
                    text,
                    Modifier.weight(1f),
                    style = style,
                    color = if (strong) MaterialTheme.colorScheme.onBackground else MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                    softWrap = false,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun FaderThumb(
    fader: Fader,
    enabled: Boolean,
    onChange: (Float) -> Unit,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val latest by rememberUpdatedState(fader)
    val change by rememberUpdatedState(onChange)
    var focused by remember { mutableStateOf(false) }
    // OK on a remote takes hold of the thumb: up and down then move it, and until then the focus.
    var turning by remember { mutableStateOf(false) }
    BackHandler(enabled = turning) { turning = false }
    // The finger's own place while it drags: the value comes back snapped, and must not eat the travel.
    var held by remember { mutableFloatStateOf(-1f) }
    BoxWithConstraints(modifier, contentAlignment = Alignment.TopCenter) {
        val travel = with(LocalDensity.current) { (maxHeight - FADER_TOUCH).toPx() }.coerceAtLeast(1f)
        val thumb = (maxWidth - THUMB_GAP).coerceAtMost(THUMB_WIDTH)
        val move: (Float) -> Unit = { to -> change(latest.min + to.coerceIn(0f, 1f) * (latest.max - latest.min)) }
        val drag =
            rememberDraggableState { delta ->
                held = ((if (held < 0f) latest.fraction else held) - delta / travel).coerceIn(0f, 1f)
                move(held)
            }
        Box(
            Modifier
                .offset { IntOffset(0, ((1f - latest.fraction) * travel).roundToInt()) }
                .size(FADER_TOUCH)
                .draggable(drag, Orientation.Vertical, enabled = enabled, onDragStopped = { held = -1f })
                .faderKeys(enabled, turning, onTurning = { turning = it }) { step -> move(latest.fraction + step) }
                .onFocusChanged {
                    focused = it.isFocused
                    if (!it.isFocused) turning = false
                }
                .focusable(enabled)
                .sliderSemantics(fader.name, fader.spoken, fader.fraction, enabled, move),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                Modifier.size(thumb, THUMB_HEIGHT).litBar(RoundedCornerShape(5.dp)),
                contentAlignment = Alignment.Center,
            ) { Box(Modifier.size(thumb * if (turning) 1f else THUMB_LINE, if (focused) 4.dp else 2.dp).background(cs.background)) }
        }
    }
}

/**
 * A round knob: drag up or right to turn it up. [fraction] is where it stands of its 270 degrees, [valueText] what that
 * means, [name] what it turns. [dial] is its size on the screen.
 */
@Composable
internal fun RoundKnob(
    name: String,
    valueText: String,
    fraction: Float,
    onTurn: (Float) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    dial: Dp = KNOB_DIAL,
) {
    val cs = MaterialTheme.colorScheme
    val finish = LocalSkin.current.finish
    val palette = palette()
    val latest by rememberUpdatedState(fraction)
    val turn by rememberUpdatedState(onTurn)
    var focused by remember { mutableStateOf(false) }
    Column(
        modifier.alpha(if (enabled) 1f else OFF_ALPHA),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Canvas(
            Modifier
                .size(dial)
                .pointerInput(enabled) {
                    if (!enabled) return@pointerInput
                    var at = 0f
                    detectDragGestures(onDragStart = { at = latest }) { touch, by ->
                        touch.consume()
                        at = (at + (by.x - by.y) / KNOB_TRAVEL.toPx()).coerceIn(0f, 1f)
                        turn(at)
                    }
                }.knobKeys(enabled) { step -> turn((latest + step).coerceIn(0f, 1f)) }
                .onFocusChanged { focused = it.isFocused }
                .focusable(enabled)
                .sliderSemantics(name, valueText, fraction, enabled, onTurn),
        ) {
            val line = KNOB_ARC.toPx()
            val inset = line / 2f + KNOB_EDGE.toPx()
            val box = Size(size.width - 2 * inset, size.height - 2 * inset)
            val stroke = Stroke(line, cap = StrokeCap.Round)
            val at = fraction.coerceIn(0f, 1f)
            drawArc(cs.outlineVariant, KNOB_START, KNOB_SWEEP, false, Offset(inset, inset), box, style = stroke)
            if (at > 0f) drawArc(finish.played(palette), KNOB_START, KNOB_SWEEP * at, false, Offset(inset, inset), box, style = stroke)
            val face = box.width / 2f * KNOB_FACE
            with(finish) { knob(palette, face, KNOB_START + KNOB_SWEEP * at, focused) }
        }
        Text(
            valueText,
            Modifier.clearAndSetSemantics {},
            style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = TABULAR_FIGURES),
            fontWeight = FontWeight.SemiBold,
        )
        Text(
            name,
            Modifier.clearAndSetSemantics {}.padding(bottom = GeodeSpacing.XS),
            style = MaterialTheme.typography.bodySmall,
            color = cs.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

/** A remote's or a keyboard's arrows on a knob: right raises it a twentieth. Up and down go on to the next control. */
private fun Modifier.knobKeys(
    enabled: Boolean,
    onStep: (Float) -> Unit,
): Modifier =
    onKeyEvent { event ->
        val step =
            when (event.key) {
                Key.DirectionRight -> KEY_STEP
                Key.DirectionLeft -> -KEY_STEP
                else -> return@onKeyEvent false
            }
        if (enabled && event.type == KeyEventType.KeyDown) onStep(step)
        enabled
    }

/**
 * A remote's or a keyboard's keys on a fader. OK takes hold of it ([turning]): up and down then move it a twentieth,
 * and OK or Back lets go. Not held, every arrow moves the focus, so the faders can be left the way they were reached.
 */
private fun Modifier.faderKeys(
    enabled: Boolean,
    turning: Boolean,
    onTurning: (Boolean) -> Unit,
    onStep: (Float) -> Unit,
): Modifier =
    onKeyEvent { event ->
        val down = event.type == KeyEventType.KeyDown
        when (event.key) {
            Key.DirectionCenter, Key.Enter, Key.NumPadEnter, Key.Spacebar -> {
                if (enabled && down && event.nativeKeyEvent.repeatCount == 0) onTurning(!turning)
                enabled
            }
            Key.Escape -> {
                if (turning && !down) onTurning(false)
                turning
            }
            Key.DirectionUp, Key.DirectionDown -> {
                if (turning && down) onStep(if (event.key == Key.DirectionUp) KEY_STEP else -KEY_STEP)
                turning
            }
            else -> false
        }
    }

private fun Modifier.sliderSemantics(
    name: String,
    valueText: String,
    fraction: Float,
    enabled: Boolean,
    onSet: (Float) -> Unit,
): Modifier =
    semantics {
        contentDescription = name
        stateDescription = valueText
        progressBarRangeInfo = ProgressBarRangeInfo(fraction, 0f..1f)
        if (enabled) {
            setProgress { target ->
                onSet(target.coerceIn(0f, 1f))
                true
            }
        } else {
            disabled()
        }
    }

internal val DESK_HEIGHT = 264.dp

/** How the desk and the knobs look while the equalizer is off: it starts that way, so its names and values stay readable. */
private const val OFF_ALPHA = 0.62f

private val FADER_TOUCH = 48.dp

/** Where the track ends: under the edge of a thumb at its limit. */
private val TRACK_END = 14.dp
private val FADER_TRACK = 4.dp
private val CURVE = 2.5.dp
private val THUMB_WIDTH = 38.dp
private val THUMB_HEIGHT = 20.dp

/** Between two thumbs of neighbouring bands, however many there are. */
private val THUMB_GAP = 7.dp
private const val THUMB_LINE = 0.58f

/** The widest a band's level gets, so the row's letters keep one size while a fader moves. */
private val WIDEST_VALUE = listOf("+00.0")
private const val LABEL_SHARE = 0.92f
private const val KEY_STEP = 0.05f

private val KNOB_DIAL = 120.dp
private val KNOB_ARC = 6.dp
private val KNOB_EDGE = 6.dp
private val KNOB_TRAVEL = 220.dp
private const val KNOB_START = 135f
private const val KNOB_SWEEP = 270f
private const val KNOB_FACE = 0.76f
