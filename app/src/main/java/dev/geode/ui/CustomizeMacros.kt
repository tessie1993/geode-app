package dev.geode.ui

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import dev.geode.R
import dev.geode.data.MacroBankState
import dev.geode.data.MacroEditorKnob
import dev.geode.data.MacroLiveMod
import dev.geode.data.MacroLiveTable
import dev.geode.data.MacroStore
import dev.geode.engine.bridge.MacroNative
import dev.geode.geodeContainer
import dev.geode.model.KnobSize
import dev.geode.ui.theme.GeodeColors
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalReducedMotion
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.palette
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Quick knobs: the macro bank's knobs (core/viz/MacroBank), global over every style. Each adds its
 * offsets to the params it links, on screen and in exports alike; the
 * names, hints and values come from the bank, and every turn is a native edit through [MacroStore].
 *
 * Drag a knob up or sideways, double-tap it back to centre, and its ⋮ (or a long press) has its editor
 * ([KnobEditorDialog]) and takes it off screen into the bank's library. One line under them says so, since a dial
 * does not say how it is held. The knobs on screen are native's (the editor text), drawn at Settings › Look's knob
 * size. Editing is the knob editor's, so [lock] gates it as it gates Make your own knobs. Add knob is the caller's to
 * place ([AddKnobRow]).
 */
@Composable
internal fun MacrosTab(
    state: MacroBankState,
    store: MacroStore,
    sceneId: String,
    lock: ProLock,
) {
    var editing by rememberSaveable { mutableIntStateOf(NO_KNOB) }
    val editAllowed = lock.allows(EDITOR_KEY)
    val settings: SettingsViewModel = geodeViewModel()
    val general by settings.general.collectAsStateWithLifecycle()
    val dial = remember(general.knobSize) { dialOf(general.knobSize) }
    val editor = rememberMacroEditor(state, store, sceneId)
    val draftId = state.draft?.id
    // The knobs' live modulation, polled while they are on screen and the screen is started; under reduced motion read
    // once, for the still range.
    val reduced = LocalReducedMotion.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // Keyed on the bank's state only while reduced (the one read is for the still range, which an edit moves); live, a
    // drag must not restart the poll. The dials read it in their draw, so a poll redraws them and recomposes nothing.
    val visible = LocalOptionsVisible.current
    val live =
        produceState(emptyMap<Int, MacroLiveMod>(), reduced, if (reduced) state else null, lifecycle, visible) {
            var packed = store.liveModsPacked()
            value = MacroLiveTable.read(packed)
            if (reduced || !visible) return@produceState
            lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
                while (true) {
                    // Nothing moved since the last read: no map, no redraw.
                    val next = store.liveModsPacked()
                    if (!next.contentEquals(packed)) {
                        packed = next
                        value = MacroLiveTable.read(next)
                    }
                    delay(LIVE_POLL_MS)
                }
            }
        }
    Column {
        // No caption on a knob (UI V2 rule 3): its ⋮ › What is this says what it does.
        editor.knobs.filter { it.id != draftId }.chunked(dial.perRow).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                row.forEach { knob ->
                    MacroKnobDial(
                        knob = knob,
                        live = { live.value[knob.id] },
                        reduced = reduced,
                        dial = dial,
                        onChange = { store.setValue(knob.id, it, persist = false) },
                        onCommit = store::commit,
                        onSet = { store.setValue(knob.id, it) },
                        onEdit = { if (editAllowed) editing = knob.id else lock.onLocked() },
                        onRemove = { store.hide(knob.id) },
                        modifier = Modifier.weight(1f),
                    )
                }
                repeat(dial.perRow - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
        Text(
            stringResource(R.string.macro_knobs_hint),
            modifier = Modifier.fillMaxWidth().padding(top = GeodeSpacing.XS),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    if (editing != NO_KNOB) KnobEditorDialog(editing, state, store, sceneId) { editing = NO_KNOB }
}

/** Add knob ([AddMacroButton]): a new one, or one back from the library. New ones are the knob editor's, so [lock] gates them. */
@Composable
internal fun AddKnobRow(
    sceneId: String,
    lock: ProLock,
) {
    val context = LocalContext.current
    val store = remember { context.geodeContainer.macros }
    val bank by store.state.collectAsStateWithLifecycle()
    val editor = rememberMacroEditor(bank, store, sceneId)
    AddMacroButton(bank, editor, store, sceneId, allowed = lock.allows(EDITOR_KEY), onLocked = lock.onLocked)
}

/** New turns for the knobs on screen, with the way back: the params' undo does not reach the knob bank. */
internal fun shuffleKnobs(
    context: Context,
    store: MacroStore,
    sceneId: String,
) {
    val before = store.turns()
    store.rollValues(sceneId)
    if (store.turns() == before) return
    val note = AppNote(context.getString(R.string.macro_shuffled), context.getString(R.string.action_undo)) { store.restoreTurns(before) }
    context.geodeContainer.notes.show(note)
}

/** How many knobs are off their centre, as the panel shows it: what counts as a change of the look beside the controls. */
internal fun turnedKnobs(bank: MacroBankState): Int = bank.knobs.count { abs(it.value) >= KNOB_EPSILON }

private const val NO_KNOB = -1
private const val LIVE_POLL_MS = 33L

/** How far off centre, for the label and TalkBack: 0% is as the style came. */
private fun knobText(v: Float): String = if (abs(v) < KNOB_EPSILON) "0%" else "%+d%%".format((v * PERCENT).roundToInt())

/** A dial's drawn size and stroke, and how many share a row. */
private class Dial(
    val size: Dp,
    val stroke: Dp,
    val perRow: Int,
)

private fun dialOf(size: KnobSize): Dial =
    when (size) {
        KnobSize.SMALL -> Dial(KNOB_SIZE_SMALL, KNOB_STROKE * SMALL_SCALE, KNOBS_PER_ROW_SMALL)
        KnobSize.MEDIUM -> Dial(KNOB_SIZE_MEDIUM, KNOB_STROKE * MEDIUM_SCALE, KNOBS_PER_ROW_MEDIUM)
        KnobSize.LARGE -> Dial(KNOB_SIZE, KNOB_STROKE, KNOBS_PER_ROW)
    }

/** The second arc's colour: who turns the knob besides the user's hand. */
private fun modColour(sources: Int): Color =
    when (sources) {
        MacroLiveMod.WAVE -> GeodeColors.ModWave
        MacroLiveMod.ENVELOPE -> GeodeColors.ModEnvelope
        else -> GeodeColors.ModBoth
    }

/**
 * Who turns the knob besides the user's hand, for TalkBack. Never the live value: it changes with every poll, and
 * a state description that changes many times a second is re-announced each time. The arc shows where it is now.
 */
@Composable
private fun liveText(sources: Int?): String? {
    sources ?: return null
    return when (sources) {
        MacroLiveMod.WAVE -> stringResource(R.string.macro_knob_moved_by_wave)
        MacroLiveMod.ENVELOPE -> stringResource(R.string.macro_knob_moved_by_envelope)
        else -> stringResource(R.string.macro_knob_moved_by_both)
    }
}

/**
 * A knob's modulation, Serum's way, inside the user's arc: the range the waves and envelopes can reach as a faint
 * ring, and (unless reduced motion stills it) where they have it now as a bright arc from the user's turn.
 */
private fun DrawScope.drawModulation(
    live: MacroLiveMod,
    turn: Float,
    reduced: Boolean,
    stroke: Float,
) {
    val colour = modColour(live.sources)
    val inset = stroke * MOD_INSET
    val arcSize = Size(size.width - 2f * inset, size.height - 2f * inset)
    val topLeft = Offset(inset, inset)
    val line = Stroke(stroke * MOD_STROKE, cap = StrokeCap.Round)
    val low = MacroNative.macroBankModulated(turn, live.low)
    val high = MacroNative.macroBankModulated(turn, live.high)
    val start = CENTRE_DEG + low * HALF_SWEEP_DEG
    drawArc(colour.copy(alpha = MOD_RANGE_ALPHA), start, (high - low) * HALF_SWEEP_DEG, false, topLeft, arcSize, style = line)
    if (reduced) return
    val now = MacroNative.macroBankModulated(turn, live.add)
    drawArc(colour, CENTRE_DEG + turn * HALF_SWEEP_DEG, (now - turn) * HALF_SWEEP_DEG, false, topLeft, arcSize, style = line)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun MacroKnobDial(
    knob: MacroEditorKnob,
    live: () -> MacroLiveMod?,
    reduced: Boolean,
    dial: Dial,
    onChange: (Float) -> Unit,
    onCommit: () -> Unit,
    onSet: (Float) -> Unit,
    onEdit: () -> Unit,
    onRemove: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val edit by rememberUpdatedState(onEdit)
    val editLabel = stringResource(R.string.macro_edit_knob)
    val current by rememberUpdatedState(knob.value)
    val change by rememberUpdatedState(onChange)
    val commit by rememberUpdatedState(onCommit)
    // A full sweep, -1 to 1, is two of these: a comfortable thumb travel.
    val unitPx = with(LocalDensity.current) { KNOB_DRAG_PER_UNIT.toPx() }
    val track = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.25f)
    val finish = LocalSkin.current.finish
    val palette = palette()
    val text = knobText(knob.value)
    // Only who moves the knob is read in composition (it changes rarely); the values are read in the draw below.
    val liveNow by rememberUpdatedState(live)
    val sources by remember { derivedStateOf { liveNow()?.sources } }
    val spoken = liveText(sources)?.let { "$text, $it" } ?: text
    Column(modifier.padding(vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            Modifier
                .size(dial.size)
                // A sideways turn from the edge would be the back gesture, as with a slider.
                .systemGestureExclusion()
                .pointerInput(Unit) {
                    // Up or to the right turns it up. The dial already took every up and down drag that starts on it, so
                    // taking the sideways ones too costs the list nothing.
                    // It counts from where the finger has it, not from what is drawn: a late frame must not lose a move.
                    var at = 0f
                    detectDragGestures(
                        onDragStart = { at = current },
                        onDragEnd = { commit() },
                        onDragCancel = { commit() },
                    ) { c, moved ->
                        c.consume()
                        at = (at + (moved.x - moved.y) / unitPx).coerceIn(-1f, 1f)
                        change(at)
                    }
                }.pointerInput(Unit) {
                    detectTapGestures(onDoubleTap = { onSet(0f) }, onLongPress = { edit() })
                }.semantics {
                    contentDescription = knob.name
                    customActions = listOf(CustomAccessibilityAction(editLabel) { true.also { edit() } })
                    stateDescription = spoken
                    progressBarRangeInfo = ProgressBarRangeInfo(knob.value, -1f..1f, steps = KNOB_STEPS)
                    setProgress { target ->
                        onSet(target.coerceIn(-1f, 1f))
                        true
                    }
                },
            contentAlignment = Alignment.Center,
        ) {
            // Its own layer: a poll redraws the dial, not the list it sits in.
            Canvas(Modifier.size(dial.size).graphicsLayer()) {
                val stroke = dial.stroke.toPx()
                val inset = stroke / 2f
                val arcSize = Size(size.width - stroke, size.height - stroke)
                val topLeft = Offset(inset, inset)
                val line = Stroke(stroke, cap = StrokeCap.Round)
                drawArc(track, START_DEG, SWEEP_DEG, false, topLeft, arcSize, style = line)
                // From the top (centre) toward the turn.
                drawArc(finish.played(palette), CENTRE_DEG, knob.value * HALF_SWEEP_DEG, false, topLeft, arcSize, style = line)
                live()?.let { drawModulation(it, knob.value, reduced, stroke) }
                val face = size.minDimension / 2f - stroke * KNOB_INSET
                with(finish) { knob(palette, face, CENTRE_DEG + knob.value * HALF_SWEEP_DEG, focused = false) }
            }
        }
        Text(knob.name, style = MaterialTheme.typography.labelLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
        // The ⋮ goes under the value where the two do not fit side by side, so a large font never squeezes it out.
        FlowRow(horizontalArrangement = Arrangement.Center) {
            Text(
                text,
                Modifier.align(Alignment.CenterVertically),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
            )
            KnobMenu(
                title = knob.name,
                about = knob.hint,
                centred = abs(knob.value) < KNOB_EPSILON,
                onEdit = onEdit,
                onReset = { onSet(0f) },
                onRemove = onRemove,
            )
        }
    }
}

/** A knob's ⋮: What is this (when the knob has a hint), Edit knob, Reset (while it is off centre) and Remove from screen. */
@Composable
private fun KnobMenu(
    title: String,
    about: String,
    centred: Boolean,
    onEdit: () -> Unit,
    onReset: () -> Unit,
    onRemove: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    var explaining by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { open = true }) {
            Icon(
                Icons.Filled.MoreVert,
                contentDescription = stringResource(R.string.customize_a11y_more_for, title),
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            if (about.isNotEmpty()) {
                DropdownMenuItem(text = { Text(stringResource(R.string.customize_what_is_this)) }, onClick = {
                    open = false
                    explaining = true
                })
            }
            DropdownMenuItem(text = { Text(stringResource(R.string.macro_edit_knob)) }, onClick = {
                open = false
                onEdit()
            })
            DropdownMenuItem(text = { Text(stringResource(R.string.action_reset)) }, enabled = !centred, onClick = {
                open = false
                onReset()
            })
            DropdownMenuItem(text = { Text(stringResource(R.string.macro_remove_from_screen)) }, onClick = {
                open = false
                onRemove()
            })
        }
    }
    if (explaining) AboutDialog(title, about) { explaining = false }
}

private const val KNOBS_PER_ROW = 2
private const val KNOBS_PER_ROW_MEDIUM = 3
private const val KNOBS_PER_ROW_SMALL = 4
private const val SMALL_SCALE = 0.7f
private const val MEDIUM_SCALE = 0.85f

// Never under a touch target: the dial is what the finger holds.
private val KNOB_SIZE_SMALL = 52.dp
private val KNOB_SIZE_MEDIUM = 62.dp
private val KNOB_SIZE = 72.dp
private val KNOB_STROKE = 6.dp
private val KNOB_DRAG_PER_UNIT = 110.dp
private const val KNOB_EPSILON = 0.005f
private const val KNOB_STEPS = 39
private const val PERCENT = 100f
private const val START_DEG = 135f
private const val SWEEP_DEG = 270f
private const val CENTRE_DEG = 270f
private const val HALF_SWEEP_DEG = 135f
private const val MOD_INSET = 1.9f
private const val MOD_STROKE = 0.6f

/** The knob's face, clear of the arc and of the modulation's ring in it. */
private const val KNOB_INSET = 2.7f
private const val MOD_RANGE_ALPHA = 0.35f
