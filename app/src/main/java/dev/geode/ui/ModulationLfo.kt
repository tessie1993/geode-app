package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.engine.bridge.ModulationNative
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalUiSounds
import dev.geode.ui.theme.UiSound
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt

private val CANVAS_HEIGHT = 180.dp
private val CANVAS_INSET = 14.dp
private val GRAB_RADIUS = 28.dp
private const val SEGMENT_STEPS = 24
private const val GRID = 4
private const val TRACE_LENGTH = 150

/** LFO [lfo]'s editor: its shape or live trace, then how it runs. [rolls] is the Randomize waves button. */
@Composable
internal fun LfoEditor(
    matrix: String,
    lfo: Int,
    live: State<FloatArray>,
    visuals: VisualsViewModel,
) {
    val values = remember(matrix, lfo) { ModulationNative.modMatrixLfoValues(matrix, lfo) }

    fun at(field: Int) = values.getOrElse(field) { 0f }
    val set = { field: Int, value: Float -> visuals.editMatrix(ModulationNative.MATRIX_EDIT_LFO_SET, lfo, field, value) }
    val kind = at(ModulationNative.MATRIX_LFO_KIND).roundToInt()
    val mode = at(ModulationNative.MATRIX_LFO_MODE).roundToInt()
    val sync = at(ModulationNative.MATRIX_LFO_SYNC) > 0.5f
    var picking by remember { mutableStateOf(false) }

    Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.XS)) {
        ModWordRow(stringResource(R.string.modulation_kind), "lfoKind", kind) {
            set(ModulationNative.MATRIX_LFO_KIND, it.toFloat())
        }
        if (kind == LFO_KIND_SHAPE) {
            ModWordRow(
                stringResource(R.string.modulation_shape),
                "lfoShape",
                at(ModulationNative.MATRIX_LFO_SHAPE).roundToInt(),
                placeholder = stringResource(R.string.modulation_shape_drawn),
            ) { set(ModulationNative.MATRIX_LFO_SHAPE, it.toFloat()) }
            val points = remember(matrix, lfo) { shapePoints(ModulationNative.modMatrixShape(matrix, lfo)) }
            ShapeEditor(lfo, points, live) { visuals.setLfoShape(lfo, packShape(it)) }
        } else {
            LfoTrace(lfo, live)
        }
        ModWordRow(stringResource(R.string.modulation_mode), "lfoMode", mode) {
            set(ModulationNative.MATRIX_LFO_MODE, it.toFloat())
        }
        val trigger = at(ModulationNative.MATRIX_LFO_TRIGGER).roundToInt()
        if (mode != LFO_MODE_FREE) {
            PickRow(stringResource(R.string.modulation_trigger), ModCatalog.label("react", trigger)) { picking = true }
        }
        ModSwitchRow(stringResource(R.string.modulation_sync), sync) { set(ModulationNative.MATRIX_LFO_SYNC, if (it) 1f else 0f) }
        if (sync) {
            DivisionRow(at(ModulationNative.MATRIX_LFO_BEATS)) { set(ModulationNative.MATRIX_LFO_BEATS, it) }
            ModWordRow(stringResource(R.string.modulation_feel), "lfoFeel", at(ModulationNative.MATRIX_LFO_FEEL).roundToInt()) {
                set(ModulationNative.MATRIX_LFO_FEEL, it.toFloat())
            }
        } else {
            val hz = at(ModulationNative.MATRIX_LFO_HZ)
            ModSlider(
                name = stringResource(R.string.modulation_rate),
                value = hz,
                range = ModCatalog.range("matrix.hz"),
                default = ModCatalog.default("matrix.hz"),
                text = stringResource(R.string.modulation_hertz, hz),
                log = true,
            ) { set(ModulationNative.MATRIX_LFO_HZ, it) }
        }
        LfoTiming(::at, set)
        if (lfo < WAVE_SLOTS) {
            val sounds = LocalUiSounds.current
            FilledTonalButton(onClick = {
                sounds.play(UiSound.TAP)
                visuals.randomizeWaves()
            }) { Text(stringResource(R.string.modulation_randomize_lfos)) }
        }
    }
    if (picking) {
        SourcePickerDialog(
            title = stringResource(R.string.modulation_trigger),
            choices = SourceChoices.TRIGGER,
            selected = at(ModulationNative.MATRIX_LFO_TRIGGER).roundToInt(),
            onPick = {
                set(ModulationNative.MATRIX_LFO_TRIGGER, it.toFloat())
                picking = false
            },
            onDismiss = { picking = false },
        )
    }
}

/** The LFOs Randomize waves rolls. */
private const val WAVE_SLOTS = 3

@Composable
private fun LfoTiming(
    at: (Int) -> Float,
    set: (Int, Float) -> Unit,
) {
    val phase = at(ModulationNative.MATRIX_LFO_PHASE)
    ModSlider(
        name = stringResource(R.string.modulation_phase),
        value = phase,
        range = ModCatalog.range("matrix.phase"),
        default = ModCatalog.default("matrix.phase"),
        text = percentText(phase),
    ) { set(ModulationNative.MATRIX_LFO_PHASE, it) }
    listOf(
        Triple(R.string.modulation_delay, ModulationNative.MATRIX_LFO_DELAY, "matrix.delay"),
        Triple(R.string.modulation_rise, ModulationNative.MATRIX_LFO_RISE, "matrix.rise"),
        Triple(R.string.modulation_smooth, ModulationNative.MATRIX_LFO_SMOOTH, "matrix.smooth"),
    ).forEach { (name, field, range) ->
        val value = at(field)
        ModSlider(
            name = stringResource(name),
            value = value,
            range = ModCatalog.range(range),
            default = ModCatalog.default(range),
            text = secondsText(value),
        ) { set(field, it) }
    }
}

@Composable
private fun DivisionRow(
    beats: Float,
    onPick: (Float) -> Unit,
) {
    val names =
        listOf(
            R.string.modulation_div_64th,
            R.string.modulation_div_32nd,
            R.string.modulation_div_16th,
            R.string.modulation_div_8th,
            R.string.modulation_div_quarter,
            R.string.modulation_div_half,
            R.string.modulation_div_bar,
            R.string.modulation_div_2_bars,
            R.string.modulation_div_4_bars,
            R.string.modulation_div_8_bars,
        ).map { stringResource(it) }
    DropdownRow(
        stringResource(R.string.modulation_division),
        names,
        LFO_DIVISIONS.indexOfFirst { abs(it - beats) < 0.001f },
        // A length saved from before the divisions (a three-beat wave).
        placeholder = stringResource(R.string.modulation_div_beats, beats),
    ) { onPick(LFO_DIVISIONS[it]) }
}

/** What a kind that draws no shape is doing: its recent values, scrolling. */
@Composable
private fun LfoTrace(
    lfo: Int,
    live: State<FloatArray>,
) {
    var trace by remember(lfo) { mutableStateOf(emptyList<Float>()) }
    LaunchedEffect(lfo, live) {
        snapshotFlow { live.value.lfoValue(lfo) }.collect { trace = (trace + it).takeLast(TRACE_LENGTH) }
    }
    val line = accentTextColor()
    val label = stringResource(R.string.modulation_a11y_trace, lfo + 1)
    Canvas(
        Modifier
            .fillMaxWidth()
            .height(CANVAS_HEIGHT)
            .clip(MaterialTheme.shapes.medium)
            .background(MaterialTheme.colorScheme.surfaceContainerHigh)
            .semantics { contentDescription = label },
    ) {
        val inset = CANVAS_INSET.toPx()
        val width = size.width - 2 * inset
        val height = size.height - 2 * inset
        val path = Path()
        trace.forEachIndexed { i, v ->
            val x = inset + width * i / (TRACE_LENGTH - 1)
            val y = inset + height * (1f - v)
            if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
        }
        drawPath(path, line, style = Stroke(2.dp.toPx()))
    }
}

/**
 * The drawn shape with its playhead. Drag a point to move it, drag between points to bend the segment, tap empty
 * space to add a point, long-press a point to delete it. The controls under it do the same without gestures.
 */
@Composable
private fun ShapeEditor(
    lfo: Int,
    points: List<ShapePoint>,
    live: State<FloatArray>,
    onShape: (List<ShapePoint>) -> Unit,
) {
    var selected by rememberSaveable(lfo) { mutableIntStateOf(0) }
    val index = selected.coerceIn(0, (points.size - 1).coerceAtLeast(0))
    val current by rememberUpdatedState(points)
    val change by rememberUpdatedState(onShape)
    val line = accentTextColor()
    val grid = MaterialTheme.colorScheme.outlineVariant
    val head = MaterialTheme.colorScheme.tertiary
    val label = stringResource(R.string.modulation_a11y_shape, lfo + 1, points.size)

    Canvas(
        Modifier
            .fillMaxWidth()
            .height(CANVAS_HEIGHT)
            .clip(MaterialTheme.shapes.medium)
            .background(MaterialTheme.colorScheme.surfaceContainerHigh)
            .systemGestureExclusion()
            .semantics { contentDescription = label }
            .pointerInput(lfo) {
                val inset = CANVAS_INSET.toPx()

                fun width() = size.width - 2 * inset

                fun height() = size.height - 2 * inset

                fun hit(at: Offset): Int? {
                    val near =
                        current.indices.minByOrNull {
                            val p = current[it]
                            hypot(inset + p.x * width() - at.x, inset + (1f - p.y) * height() - at.y)
                        } ?: return null
                    val p = current[near]
                    val far = hypot(inset + p.x * width() - at.x, inset + (1f - p.y) * height() - at.y)
                    return near.takeIf { far <= GRAB_RADIUS.toPx() }
                }
                detectTapGestures(
                    onTap = { at ->
                        val point = hit(at)
                        if (point != null) {
                            selected = point
                        } else if (current.size < ModulationNative.MATRIX_SHAPE_POINTS) {
                            val (next, added) = addPoint(current, (at.x - inset) / width(), 1f - (at.y - inset) / height())
                            selected = added
                            change(next)
                        }
                    },
                    onLongPress = { at ->
                        val point = hit(at)
                        if (point != null && point > 0 && point < current.lastIndex) {
                            selected = point - 1
                            change(current.filterIndexed { i, _ -> i != point })
                        }
                    },
                )
            }.pointerInput(lfo) {
                val inset = CANVAS_INSET.toPx()
                var point: Int? = null
                var segment = 0
                // The dragged points and bend as this gesture has them, which the next frame may not have read back yet.
                var working = emptyList<ShapePoint>()
                detectDragGestures(
                    onDragStart = { at ->
                        working = current
                        val width = size.width - 2 * inset
                        val height = size.height - 2 * inset

                        fun distance(p: ShapePoint) = hypot(inset + p.x * width - at.x, inset + (1f - p.y) * height - at.y)
                        val near = working.indices.minByOrNull { distance(working[it]) }
                        point = near?.takeIf { distance(working[it]) <= GRAB_RADIUS.toPx() }
                        point?.let { selected = it }
                        val phase = (at.x - inset) / width
                        segment = working.indexOfLast { it.x <= phase }.coerceIn(0, (working.size - 2).coerceAtLeast(0))
                    },
                ) { touch, drag ->
                    touch.consume()
                    val width = size.width - 2 * inset
                    val height = size.height - 2 * inset
                    val held = point
                    if (held != null) {
                        val x = (touch.position.x - inset) / width
                        val y = 1f - (touch.position.y - inset) / height
                        working = movePoint(working, held, x, y)
                        change(working)
                    } else if (working.size >= MIN_SHAPE_POINTS) {
                        val from = working[segment]
                        val rises = if (working[segment + 1].y >= from.y) 1f else -1f
                        // Dragging up bulges the line up, whichever way the segment runs.
                        val curve = (from.curve - rises * 2f * drag.y / height).coerceIn(-1f, 1f)
                        working = working.toMutableList().also { it[segment] = from.copy(curve = curve) }
                        change(working)
                    }
                }
            },
    ) {
        val inset = CANVAS_INSET.toPx()
        val width = size.width - 2 * inset
        val height = size.height - 2 * inset

        fun place(
            x: Float,
            y: Float,
        ) = Offset(inset + x * width, inset + (1f - y) * height)
        for (i in 0..GRID) {
            val at = i.toFloat() / GRID
            drawLine(grid, place(at, 0f), place(at, 1f), 1.dp.toPx())
            drawLine(grid, place(0f, at), place(1f, at), 1.dp.toPx())
        }
        val path = Path()
        points.firstOrNull()?.let { first -> place(first.x, first.y).let { path.moveTo(it.x, it.y) } }
        points.zipWithNext { a, b ->
            for (step in 0..SEGMENT_STEPS) {
                val t = step.toFloat() / SEGMENT_STEPS
                val at = place(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * bend(t, a.curve))
                path.lineTo(at.x, at.y)
            }
        }
        drawPath(path, line, style = Stroke(2.dp.toPx()))
        points.forEachIndexed { i, p ->
            val chosen = i == index
            drawCircle(line, (if (chosen) 7.dp else 4.dp).toPx(), place(p.x, p.y))
        }
        val phase = live.value.lfoPhase(lfo)
        drawLine(head, place(phase, 0f), place(phase, 1f), 2.dp.toPx())
        drawCircle(head, 5.dp.toPx(), place(phase, shapeAt(points, phase)))
    }
    PointControls(points, index, { selected = it }, onShape)
}

/** The selected point by name and number: step through, add, delete, and set it with sliders. */
@Composable
private fun PointControls(
    points: List<ShapePoint>,
    index: Int,
    onSelect: (Int) -> Unit,
    onShape: (List<ShapePoint>) -> Unit,
) {
    val point = points.getOrNull(index) ?: return
    val inner = index > 0 && index < points.lastIndex
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = { onSelect(index - 1) }, enabled = index > 0) {
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowLeft,
                contentDescription = stringResource(R.string.modulation_a11y_previous_point),
            )
        }
        Text(
            stringResource(R.string.modulation_point_of, index + 1, points.size),
            style = MaterialTheme.typography.bodyMedium,
        )
        IconButton(onClick = { onSelect(index + 1) }, enabled = index < points.lastIndex) {
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = stringResource(R.string.modulation_a11y_next_point),
            )
        }
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S)) {
        TextButton(
            enabled = points.size in MIN_SHAPE_POINTS until ModulationNative.MATRIX_SHAPE_POINTS,
            onClick = {
                val widest = (0 until points.lastIndex).maxBy { points[it + 1].x - points[it].x }
                val x = (points[widest].x + points[widest + 1].x) / 2f
                val (next, added) = addPoint(points, x, shapeAt(points, x))
                onSelect(added)
                onShape(next)
            },
        ) { Text(stringResource(R.string.modulation_add_point)) }
        TextButton(
            enabled = inner,
            onClick = {
                onSelect(index - 1)
                onShape(points.filterIndexed { i, _ -> i != index })
            },
        ) { Text(stringResource(R.string.modulation_delete_point)) }
    }
    // A point's slider resets to where the straight line between its neighbours would put it.
    val straight =
        if (inner) {
            (points[index - 1].y + points[index + 1].y) / 2f
        } else {
            point.y
        }
    if (inner) {
        ModSlider(
            name = stringResource(R.string.modulation_point_position),
            value = point.x,
            range = 0f..1f,
            default = (points[index - 1].x + points[index + 1].x) / 2f,
            text = percentText(point.x),
        ) { onShape(movePoint(points, index, it, point.y)) }
    }
    ModSlider(
        name = stringResource(R.string.modulation_point_height),
        value = point.y,
        range = 0f..1f,
        default = straight,
        text = percentText(point.y),
    ) { onShape(movePoint(points, index, point.x, it)) }
    if (index < points.lastIndex) {
        ModSlider(
            name = stringResource(R.string.modulation_point_curve),
            value = point.curve,
            range = -1f..1f,
            default = 0f,
            text = percentText(point.curve),
        ) { curve -> onShape(points.toMutableList().also { it[index] = point.copy(curve = curve) }) }
    }
}
