package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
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
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.roundToInt

private val GRAPH_HEIGHT = 160.dp
private val GRAPH_INSET = 14.dp
private val HANDLE_RADIUS = 28.dp
private const val CURVE_STEPS = 24

/** How much of the graph's width the held sustain takes; the timed stages share the rest. */
private const val SUSTAIN_SHARE = 0.2f
private const val SPAN_HEADROOM = 1.15f
private const val MIN_SPAN_SECONDS = 1f

private enum class Handle { ATTACK, HOLD, DECAY, RELEASE }

private enum class Bend { ATTACK, DECAY, RELEASE }

/** An envelope's stages as the graph draws them. */
private data class Stages(
    val attack: Float,
    val hold: Float,
    val decay: Float,
    val sustain: Float,
    val release: Float,
    val attackCurve: Float,
    val decayCurve: Float,
    val releaseCurve: Float,
) {
    val seconds: Float get() = attack + hold + decay + release
}

/** Envelope [env]'s editor: the graph, its stages, what fires it and its live level. */
@Composable
internal fun EnvelopeEditor(
    matrix: String,
    env: Int,
    live: State<FloatArray>,
    visuals: VisualsViewModel,
) {
    val values = remember(matrix, env) { ModulationNative.modMatrixEnvValues(matrix, env) }

    fun at(field: Int) = values.getOrElse(field) { 0f }
    val set = { field: Int, value: Float -> visuals.editMatrix(ModulationNative.MATRIX_EDIT_ENV_SET, env, field, value) }
    val stages =
        Stages(
            attack = at(ModulationNative.MATRIX_ENV_ATTACK),
            hold = at(ModulationNative.MATRIX_ENV_HOLD),
            decay = at(ModulationNative.MATRIX_ENV_DECAY),
            sustain = at(ModulationNative.MATRIX_ENV_SUSTAIN),
            release = at(ModulationNative.MATRIX_ENV_RELEASE),
            attackCurve = at(ModulationNative.MATRIX_ENV_ATTACK_CURVE),
            decayCurve = at(ModulationNative.MATRIX_ENV_DECAY_CURVE),
            releaseCurve = at(ModulationNative.MATRIX_ENV_RELEASE_CURVE),
        )
    Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.XS)) {
        EnvelopeGraph(env, stages, set)
        LiveLevel(env, live)
        StageSliders(::at, set)
        TriggerControls(::at, set)
    }
}

@Composable
private fun LiveLevel(
    env: Int,
    live: State<FloatArray>,
) {
    val label = stringResource(R.string.modulation_a11y_level, env + 1)
    Text(stringResource(R.string.modulation_level), style = MaterialTheme.typography.bodySmall)
    LinearProgressIndicator(
        progress = { live.value.envValue(env) },
        modifier = Modifier.fillMaxWidth().semantics { contentDescription = label },
    )
}

@Composable
private fun StageSliders(
    at: (Int) -> Float,
    set: (Int, Float) -> Unit,
) {
    @Composable
    fun seconds(
        name: Int,
        field: Int,
        range: String,
    ) {
        val value = at(field)
        ModSlider(
            name = stringResource(name),
            value = value,
            range = ModCatalog.range(range),
            default = ModCatalog.default(range),
            text = secondsText(value),
        ) { set(field, it) }
    }

    @Composable
    fun curve(
        name: Int,
        field: Int,
        default: Float,
    ) {
        val value = at(field)
        ModSlider(
            name = stringResource(name),
            value = value,
            range = ModCatalog.range("matrix.curve"),
            default = default,
            text = percentText(value),
        ) { set(field, it) }
    }
    seconds(R.string.modulation_attack, ModulationNative.MATRIX_ENV_ATTACK, "matrix.attack")
    curve(R.string.modulation_attack_curve, ModulationNative.MATRIX_ENV_ATTACK_CURVE, 0f)
    seconds(R.string.modulation_hold, ModulationNative.MATRIX_ENV_HOLD, "matrix.hold")
    seconds(R.string.modulation_decay, ModulationNative.MATRIX_ENV_DECAY, "matrix.decay")
    curve(R.string.modulation_decay_curve, ModulationNative.MATRIX_ENV_DECAY_CURVE, DEFAULT_FALL_CURVE)
    val sustain = at(ModulationNative.MATRIX_ENV_SUSTAIN)
    ModSlider(
        name = stringResource(R.string.modulation_sustain),
        value = sustain,
        range = ModCatalog.range("matrix.sustain"),
        default = ModCatalog.default("matrix.sustain"),
        text = percentText(sustain),
    ) { set(ModulationNative.MATRIX_ENV_SUSTAIN, it) }
    seconds(R.string.modulation_release, ModulationNative.MATRIX_ENV_RELEASE, "matrix.release")
    curve(R.string.modulation_release_curve, ModulationNative.MATRIX_ENV_RELEASE_CURVE, DEFAULT_FALL_CURVE)
}

/** Native's `EnvConfig` default for the two falling curves. */
private const val DEFAULT_FALL_CURVE = 0.5f

private enum class EnvPick { TRIGGER, GATE }

@Composable
private fun TriggerControls(
    at: (Int) -> Float,
    set: (Int, Float) -> Unit,
) {
    var picking by remember { mutableStateOf<EnvPick?>(null) }
    val trigger = at(ModulationNative.MATRIX_ENV_TRIGGER).roundToInt()
    val gate = at(ModulationNative.MATRIX_ENV_GATE).roundToInt()
    val none = stringResource(R.string.modulation_none)
    PickRow(stringResource(R.string.modulation_trigger), ModCatalog.label("react", trigger).ifEmpty { none }) {
        picking = EnvPick.TRIGGER
    }
    val threshold = at(ModulationNative.MATRIX_ENV_THRESHOLD)
    ModSlider(
        name = stringResource(R.string.modulation_threshold),
        value = threshold,
        range = ModCatalog.range("matrix.threshold"),
        default = ModCatalog.default("matrix.threshold"),
        text = percentText(threshold),
    ) { set(ModulationNative.MATRIX_ENV_THRESHOLD, it) }
    PickRow(stringResource(R.string.modulation_gate), ModCatalog.label("react", gate).ifEmpty { none }) {
        picking = EnvPick.GATE
    }
    ModSwitchRow(stringResource(R.string.modulation_retrigger), at(ModulationNative.MATRIX_ENV_RETRIGGER) > 0.5f) {
        set(ModulationNative.MATRIX_ENV_RETRIGGER, if (it) 1f else 0f)
    }
    ModSwitchRow(stringResource(R.string.modulation_track), at(ModulationNative.MATRIX_ENV_TRACK) > 0.5f) {
        set(ModulationNative.MATRIX_ENV_TRACK, if (it) 1f else 0f)
    }
    picking?.let { which ->
        val isTrigger = which == EnvPick.TRIGGER
        SourcePickerDialog(
            title = stringResource(if (isTrigger) R.string.modulation_trigger else R.string.modulation_gate),
            choices = if (isTrigger) SourceChoices.OPTIONAL_TRIGGER else SourceChoices.LEVEL,
            selected = if (isTrigger) trigger else gate,
            onPick = {
                set(if (isTrigger) ModulationNative.MATRIX_ENV_TRIGGER else ModulationNative.MATRIX_ENV_GATE, it.toFloat())
                picking = null
            },
            onDismiss = { picking = null },
        )
    }
}

/** Where the graph's corners sit, in pixels. */
private class GraphShape(
    stages: Stages,
    span: Float,
    private val inset: Float,
    width: Float,
    private val height: Float,
) {
    private val plotWidth = width - 2 * inset
    val perSecond = plotWidth * (1f - SUSTAIN_SHARE) / span
    val start = point(inset, 0f)
    val attack = point(inset + stages.attack * perSecond, 1f)
    val hold = point(attack.x + stages.hold * perSecond, 1f)
    val decay = point(hold.x + stages.decay * perSecond, stages.sustain)
    val sustain = point(decay.x + plotWidth * SUSTAIN_SHARE, stages.sustain)
    val release = point(sustain.x + stages.release * perSecond, 0f)

    fun point(
        x: Float,
        level: Float,
    ) = Offset(x, inset + (1f - level) * (height - 2 * inset))

    fun handle(which: Handle) =
        when (which) {
            Handle.ATTACK -> attack
            Handle.HOLD -> hold
            Handle.DECAY -> decay
            Handle.RELEASE -> release
        }
}

private fun span(stages: Stages): Float = max(MIN_SPAN_SECONDS, stages.seconds * SPAN_HEADROOM)

/**
 * The envelope drawn. Drag a corner to set its time (the decay's corner also sets the sustain), or drag a slope up
 * and down to bend it; the sliders under the graph do the same without gestures.
 */
@Composable
private fun EnvelopeGraph(
    env: Int,
    stages: Stages,
    set: (Int, Float) -> Unit,
) {
    // Held while a finger is down, so the time scale does not move under it.
    var frozen by remember(env) { mutableFloatStateOf(0f) }
    val current by rememberUpdatedState(stages)
    val change by rememberUpdatedState(set)
    val line = accentTextColor()
    val grid = MaterialTheme.colorScheme.outlineVariant
    val label = stringResource(R.string.modulation_a11y_envelope, env + 1)
    Canvas(
        Modifier
            .fillMaxWidth()
            .height(GRAPH_HEIGHT)
            .clip(MaterialTheme.shapes.medium)
            .background(MaterialTheme.colorScheme.surfaceContainerHigh)
            .systemGestureExclusion()
            .semantics { contentDescription = label }
            .pointerInput(env) {
                val inset = GRAPH_INSET.toPx()
                var handle: Handle? = null
                var slope: Bend? = null
                // The stages as this gesture has them, which the next frame may not have read back yet.
                var working = current
                var shape: GraphShape? = null
                detectDragGestures(
                    onDragStart = { at ->
                        working = current
                        frozen = span(working)
                        val graph = GraphShape(working, frozen, inset, size.width.toFloat(), size.height.toFloat())
                        shape = graph

                        fun distance(which: Handle) = graph.handle(which).let { hypot(it.x - at.x, it.y - at.y) }
                        handle = Handle.entries.minBy(::distance).takeIf { distance(it) <= HANDLE_RADIUS.toPx() }
                        slope =
                            when {
                                at.x <= graph.attack.x -> Bend.ATTACK
                                at.x <= graph.decay.x -> Bend.DECAY
                                else -> Bend.RELEASE
                            }
                    },
                    onDragEnd = { frozen = 0f },
                    onDragCancel = { frozen = 0f },
                ) { touch, drag ->
                    touch.consume()
                    val graph = shape ?: return@detectDragGestures
                    val seconds = { from: Float -> ((touch.position.x - from) / graph.perSecond).coerceAtLeast(0f) }
                    val rise = 2f * drag.y / (size.height - 2 * inset)

                    fun send(
                        field: Int,
                        value: Float,
                        range: String,
                    ) = ModCatalog.range(range).let { value.coerceIn(it.start, it.endInclusive) }.also { change(field, it) }
                    val grabbed = handle
                    if (grabbed != null) {
                        val before = GraphShape(working, frozen, inset, size.width.toFloat(), size.height.toFloat())
                        working =
                            when (grabbed) {
                                Handle.ATTACK ->
                                    working.copy(
                                        attack = send(ModulationNative.MATRIX_ENV_ATTACK, seconds(inset), "matrix.attack"),
                                    )
                                Handle.HOLD ->
                                    working.copy(
                                        hold = send(ModulationNative.MATRIX_ENV_HOLD, seconds(before.attack.x), "matrix.hold"),
                                    )
                                Handle.DECAY -> {
                                    val level = 1f - (touch.position.y - inset) / (size.height - 2 * inset)
                                    working.copy(
                                        decay = send(ModulationNative.MATRIX_ENV_DECAY, seconds(before.hold.x), "matrix.decay"),
                                        sustain = send(ModulationNative.MATRIX_ENV_SUSTAIN, level, "matrix.sustain"),
                                    )
                                }
                                Handle.RELEASE ->
                                    working.copy(
                                        release =
                                            send(ModulationNative.MATRIX_ENV_RELEASE, seconds(before.sustain.x), "matrix.release"),
                                    )
                            }
                    } else {
                        // Dragging up bulges the line up: a faster rise, or a slower fall.
                        working =
                            when (slope) {
                                Bend.ATTACK ->
                                    working.copy(
                                        attackCurve =
                                            send(
                                                ModulationNative.MATRIX_ENV_ATTACK_CURVE,
                                                working.attackCurve - rise,
                                                "matrix.curve",
                                            ),
                                    )
                                Bend.DECAY ->
                                    working.copy(
                                        decayCurve =
                                            send(ModulationNative.MATRIX_ENV_DECAY_CURVE, working.decayCurve + rise, "matrix.curve"),
                                    )
                                Bend.RELEASE ->
                                    working.copy(
                                        releaseCurve =
                                            send(
                                                ModulationNative.MATRIX_ENV_RELEASE_CURVE,
                                                working.releaseCurve + rise,
                                                "matrix.curve",
                                            ),
                                    )
                                null -> working
                            }
                    }
                }
            },
    ) {
        val inset = GRAPH_INSET.toPx()
        val graph = GraphShape(stages, if (frozen > 0f) frozen else span(stages), inset, size.width, size.height)
        drawLine(grid, graph.point(inset, 0f), graph.point(size.width - inset, 0f), 1.dp.toPx())
        drawLine(grid, graph.point(inset, 1f), graph.point(size.width - inset, 1f), 1.dp.toPx())
        val path = Path()
        path.moveTo(graph.start.x, graph.start.y)

        fun slope(
            from: Offset,
            to: Offset,
            curve: Float,
        ) {
            for (step in 1..CURVE_STEPS) {
                val t = step.toFloat() / CURVE_STEPS
                path.lineTo(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * bend(t, curve))
            }
        }
        slope(graph.start, graph.attack, stages.attackCurve)
        path.lineTo(graph.hold.x, graph.hold.y)
        slope(graph.hold, graph.decay, stages.decayCurve)
        path.lineTo(graph.sustain.x, graph.sustain.y)
        slope(graph.sustain, graph.release, stages.releaseCurve)
        drawPath(path, line, style = Stroke(2.dp.toPx()))
        Handle.entries.forEach { drawCircle(line, 5.dp.toPx(), graph.handle(it)) }
    }
}
