package dev.geode.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.model.StyleKnob
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.TABULAR_FIGURES
import dev.geode.ui.theme.palette
import dev.geode.ui.theme.performStoneHaptic
import kotlin.math.cos
import kotlin.math.sin

/** Looks › Knobs: the eight knobs of the style on screen, turned while it plays above them. */
@Composable
internal fun KnobsTab() {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val dials by visualsViewModel.styleDials.collectAsStateWithLifecycle()
    // Empty until the first read is done, a moment at most: a spinner would only flash.
    dials?.let { KnobsPage(it, visualsViewModel::turnKnob, visualsViewModel::resetKnobs) }
}

/**
 * [style]'s dials, those about the sound first, under one line that says what the dial in hand does ([KnobNote]). That line
 * has its room from the start and stays put while the dials scroll, so nothing moves under a finger. [onTurn] hears the
 * style, the knob and its new value.
 */
@Composable
internal fun KnobsPage(
    style: StyleDials,
    onTurn: (styleId: String, knobId: String, value: Float) -> Unit,
    onReset: () -> Unit,
) {
    if (style.dials.isEmpty()) {
        Text(
            stringResource(R.string.knobs_none),
            Modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.M),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        return
    }
    // The dial touched last. A style's own: the next style starts with the hint again.
    var inHand by rememberSaveable(style.styleId) { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize()) {
        KnobNote(style, style.dials.firstOrNull { it.knob.id == inHand }, onReset)
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val room = maxWidth - ScreenMargin * 2
            val columns = dialColumns(room, style.dials.map { it.knob.name })
            Column(
                Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = ScreenMargin)
                    .padding(top = GeodeSpacing.S, bottom = GeodeSpacing.L),
                verticalArrangement = Arrangement.spacedBy(GeodeSpacing.M),
            ) {
                style.dials.indices.chunked(columns).forEach { row ->
                    DialRow(style, row, columns, onHold = { inHand = it }, onTurn = onTurn)
                }
            }
        }
    }
}

/** What the dial [inHand] is called, where it stands and what it does, or how to turn one; and the way back for all eight. */
@Composable
private fun KnobNote(
    style: StyleDials,
    inHand: StyleDial?,
    onReset: () -> Unit,
) {
    val type = MaterialTheme.typography
    val resetAll = stringResource(R.string.knobs_reset_all)
    val hint = stringResource(R.string.knobs_hint)
    Row(
        Modifier.fillMaxWidth().padding(start = ScreenMargin, end = ScreenMargin),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.M),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // The dials say all of this themselves.
        Box(Modifier.weight(1f).clearAndSetSemantics {}) {
            // As tall as the longest of the eight, whichever is in hand.
            style.dials.forEach { NoteText(it.knob.name, it.knob.caption, Modifier.alpha(0f)) }
            if (inHand == null) {
                Text(hint, style = type.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else {
                NoteText("${inHand.knob.name}  ${stringResource(R.string.eq_percent, inHand.percent)}", inHand.knob.caption)
            }
        }
        PanelButton(
            stringResource(R.string.knobs_reset),
            onReset,
            Modifier.semantics { contentDescription = resetAll },
            enabled = style.anyTurned,
        )
    }
}

@Composable
private fun NoteText(
    title: String,
    caption: String,
    modifier: Modifier = Modifier,
) {
    val type = MaterialTheme.typography
    Column(modifier) {
        Text(
            title,
            style = type.titleSmall.copy(fontFeatureSettings = TABULAR_FIGURES),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(caption, style = type.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** The dials [row] holds, by place. "Sound" and "Look" stand over the first dial of each. */
@Composable
private fun DialRow(
    style: StyleDials,
    row: List<Int>,
    columns: Int,
    onHold: (String) -> Unit,
    onTurn: (String, String, Float) -> Unit,
) {
    val dials = style.dials
    val headings = row.map { at -> dials[at].knob.about.takeIf { at == 0 || dials[at - 1].knob.about != it } }
    Row(Modifier.fillMaxWidth()) {
        row.forEachIndexed { place, at ->
            val dial = dials[at]
            // The heading, then the dials under it, whatever stands beside it.
            Column(
                Modifier.weight(1f).semantics { isTraversalGroup = true },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                if (headings.any { it != null }) DialHeading(headings[place])
                // Another style's dial of the same place is another dial: a turn under way ends with its style.
                key(style.styleId, dial.knob.id) {
                    KnobDial(dial, { onHold(dial.knob.id) }) { onTurn(style.styleId, dial.knob.id, it) }
                }
            }
        }
        repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
    }
}

@Composable
private fun DialHeading(about: StyleKnob.About?) {
    val text =
        when (about) {
            StyleKnob.About.SOUND -> stringResource(R.string.knobs_sound)
            StyleKnob.About.LOOK, null -> stringResource(R.string.knobs_look)
        }
    Text(
        text,
        // Over the others the same line unseen, so every dial of the row stands as high.
        (if (about == null) Modifier.alpha(0f).clearAndSetSemantics {} else Modifier.semantics { heading() })
            .fillMaxWidth()
            .padding(bottom = GeodeSpacing.XS),
        style = MaterialTheme.typography.titleSmall,
        textAlign = TextAlign.Center,
        maxLines = 1,
    )
}

/**
 * One dial: drag up or right to turn it up, down or left to turn it down. Two taps put it back where the style has it, as
 * two taps put back the dials the app had before; a long press opens a menu elsewhere in the app, so it does nothing here.
 * The arc runs from the rest to where the dial stands, so one at rest has none, and the name of a turned one is lit.
 */
@Composable
private fun KnobDial(
    dial: StyleDial,
    onHold: () -> Unit,
    onValue: (Float) -> Unit,
) {
    val view = LocalView.current
    val now by rememberUpdatedState(dial)
    val hold by rememberUpdatedState(onHold)
    val send by rememberUpdatedState(onValue)
    var focused by remember { mutableStateOf(false) }
    // OK on a remote or a keyboard takes hold of the dial: the arrows then turn it, and until then move the focus.
    var turning by remember { mutableStateOf(false) }
    BackHandler(enabled = turning) { turning = false }
    val turnTo: (Float) -> Unit = { fraction ->
        val value = now.valueAt(fraction)
        if (value != now.value) {
            // Felt where it matters: at the rest and at either end.
            if (value == now.knob.rest || value == now.knob.min || value == now.knob.max) {
                view.performStoneHaptic(StoneHapticCue.SLIDER_TICK)
            }
            send(value)
        }
    }
    val putBack = {
        if (now.turned) {
            view.performStoneHaptic(StoneHapticCue.CONFIRM)
            send(now.knob.rest)
        }
    }
    val spoken = stringResource(R.string.knobs_dial_spoken, dial.knob.name, dial.knob.caption)
    val percent = stringResource(R.string.eq_percent, dial.percent)
    val putBackLabel = stringResource(R.string.knobs_put_back)
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        DialFace(
            dial,
            focused,
            turning,
            Modifier
                .size(DIAL)
                .systemGestureExclusion()
                .pointerInput(Unit) { detectTapGestures(onPress = { hold() }, onDoubleTap = { putBack() }) }
                .pointerInput(Unit) {
                    // The finger's own place, not the dial's: the dial stops at its rest and must not eat the travel.
                    var at = 0f
                    detectDragGestures(onDragStart = { at = now.fraction }) { touch, by ->
                        touch.consume()
                        at = (at + (by.x - by.y) / KNOB_TRAVEL.toPx()).coerceIn(0f, 1f)
                        turnTo(at)
                    }
                }.dialKeys(turning, { turning = it }) { step -> turnTo(now.fraction + step) }
                .onFocusChanged {
                    focused = it.isFocused
                    if (it.isFocused) hold() else turning = false
                }.focusable()
                .semantics {
                    if (dial.turned) customActions = listOf(CustomAccessibilityAction(putBackLabel) { true.also { putBack() } })
                }.sliderSemantics(spoken, percent, dial.fraction, enabled = true) { turnTo(it) },
        )
        Text(
            dial.knob.name,
            Modifier.clearAndSetSemantics {}.padding(top = GeodeSpacing.XS),
            style = nameStyle(),
            color = if (dial.turned) accentTextColor() else MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            minLines = NAME_LINES,
        )
    }
}

@Composable
private fun DialFace(
    dial: StyleDial,
    focused: Boolean,
    turning: Boolean,
    modifier: Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val finish = LocalSkin.current.finish
    val palette = palette()
    Canvas(modifier) {
        val line = DIAL_ARC.toPx()
        val inset = line / 2f + DIAL_EDGE.toPx()
        val box = Size(size.width - 2 * inset, size.height - 2 * inset)
        val stroke = Stroke(line, cap = StrokeCap.Round)
        val corner = Offset(inset, inset)
        val rest = KNOB_START + KNOB_SWEEP * dial.restFraction
        val at = KNOB_START + KNOB_SWEEP * dial.fraction
        drawArc(if (focused) cs.onSurfaceVariant else cs.outlineVariant, KNOB_START, KNOB_SWEEP, false, corner, box, style = stroke)
        if (dial.turned) drawArc(finish.played(palette), rest, at - rest, false, corner, box, style = stroke)
        restMark(rest, cs.onSurface, box.width / 2f)
        with(finish) { knob(palette, box.width / 2f * DIAL_FACE, at, focused) }
        if (turning) drawCircle(cs.primary, size.width / 2f - DIAL_EDGE.toPx() / 2f, style = Stroke(DIAL_EDGE.toPx()))
    }
}

/** A dot on the arc where the style rests, [degrees] round it. */
private fun DrawScope.restMark(
    degrees: Float,
    color: Color,
    radius: Float,
) {
    val angle = Math.toRadians(degrees.toDouble())
    drawCircle(color, REST_DOT.toPx(), center + Offset(cos(angle).toFloat(), sin(angle).toFloat()) * radius)
}

/** OK takes hold of the dial and lets it go ([turning]); held, right and up raise it a twentieth, left and down lower it. */
private fun Modifier.dialKeys(
    turning: Boolean,
    onTurning: (Boolean) -> Unit,
    onStep: (Float) -> Unit,
): Modifier =
    onKeyEvent { event ->
        val down = event.type == KeyEventType.KeyDown
        when (event.key) {
            Key.DirectionCenter, Key.Enter, Key.NumPadEnter, Key.Spacebar -> {
                if (down && event.nativeKeyEvent.repeatCount == 0) onTurning(!turning)
                true
            }
            Key.DirectionUp, Key.DirectionRight -> turning.also { if (it && down) onStep(KEY_STEP) }
            Key.DirectionDown, Key.DirectionLeft -> turning.also { if (it && down) onStep(-KEY_STEP) }
            Key.Escape -> turning.also { if (it && !down) onTurning(false) }
            else -> false
        }
    }

/** How many dials stand side by side in [room]: all eight, four or two, as many as leave each word of [names] whole. */
@Composable
private fun dialColumns(
    room: Dp,
    names: List<String>,
): Int {
    val measurer = rememberTextMeasurer()
    val style = nameStyle()
    val density = LocalDensity.current
    val widest =
        remember(measurer, names, style, density) {
            val words = names.flatMap { it.split(' ') }
            with(density) { words.maxOf { measurer.measure(it, style, maxLines = 1).size.width }.toDp() }
        }
    val each = maxOf(widest + GeodeSpacing.XS, DIAL + GeodeSpacing.S)
    return listOf(8, 4).firstOrNull { room / it >= each } ?: 2
}

@Composable
private fun nameStyle(): TextStyle = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Medium)

private val DIAL = 54.dp
private val DIAL_ARC = 4.dp
private val DIAL_EDGE = 2.dp
private const val DIAL_FACE = 0.74f
private val REST_DOT = 1.5.dp
private const val NAME_LINES = 2
