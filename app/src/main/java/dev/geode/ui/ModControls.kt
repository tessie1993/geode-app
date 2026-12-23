package dev.geode.ui

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import dev.geode.R
import dev.geode.engine.bridge.ModulationNative
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalReducedMotion
import kotlinx.coroutines.delay
import kotlin.math.abs
import kotlin.math.roundToInt

private const val LIVE_POLL_MS = 33L
private const val SAME_VALUE = 0.0005f

/**
 * The modulators as the on-screen visual's last frame left them (`modMatrixLive`), polled while the screen is
 * started; read once under reduced motion. Read it in a draw phase where possible.
 */
@Composable
internal fun rememberModLive(): State<FloatArray> {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val visible = LocalOptionsVisible.current
    val reduced = LocalReducedMotion.current
    return produceState(ModulationNative.modMatrixLive(), lifecycle, visible, reduced) {
        if (reduced || !visible) return@produceState
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                val next = ModulationNative.modMatrixLive()
                if (!next.contentEquals(value)) value = next
                delay(LIVE_POLL_MS)
            }
        }
    }
}

/** Where `modMatrixLive` holds LFO [lfo]'s phase and value and envelope [env]'s value. */
internal fun FloatArray.lfoPhase(lfo: Int): Float = getOrElse(lfo) { 0f }

internal fun FloatArray.lfoValue(lfo: Int): Float = getOrElse(ModulationNative.MATRIX_LFOS + lfo) { 0f }

internal fun FloatArray.envValue(env: Int): Float = getOrElse(2 * ModulationNative.MATRIX_LFOS + env) { 0f }

/**
 * A modulation slider: name, value and a reset button over the track; a double tap on the name resets too. [log]
 * spreads a range that spans decades (a rate) evenly along the track.
 */
@Composable
internal fun ModSlider(
    name: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    default: Float,
    text: String,
    enabled: Boolean = true,
    log: Boolean = false,
    onChange: (Float) -> Unit,
) {
    val off = enabled && abs(value - default) > SAME_VALUE
    val latestDefault by rememberUpdatedState(default)
    val change by rememberUpdatedState(onChange)
    val canReset by rememberUpdatedState(off)
    Column(Modifier.fillMaxWidth()) {
        Row(
            Modifier
                .fillMaxWidth()
                .pointerInput(Unit) { detectTapGestures(onDoubleTap = { if (canReset) change(latestDefault) }) }
                .semantics(mergeDescendants = true) {},
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(name, style = MaterialTheme.typography.bodyMedium)
            Text(
                text,
                modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.End,
            )
            IconButton(onClick = { onChange(default) }, enabled = off) {
                Icon(
                    Icons.Filled.RestartAlt,
                    contentDescription = stringResource(R.string.modulation_a11y_reset, name),
                    modifier = Modifier.size(20.dp),
                )
            }
        }
        Slider(
            value = if (log) logPosition(value, range) else value.coerceIn(range.start, range.endInclusive),
            onValueChange = { onChange(if (log) logValue(it, range) else it) },
            valueRange = if (log) 0f..1f else range,
            enabled = enabled,
            // The thumb at an end sits in the back-gesture strip.
            modifier =
                Modifier.fillMaxWidth().heightIn(min = GeodeSpacing.TouchTarget).systemGestureExclusion().semantics {
                    contentDescription = name
                    stateDescription = text
                },
        )
    }
}

/** A name and a switch, the whole row toggling. */
@Composable
internal fun ModSwitchRow(
    name: String,
    checked: Boolean,
    onChange: (Boolean) -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = GeodeSpacing.TouchTarget)
            .toggleable(value = checked, role = Role.Switch, onValueChange = onChange),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = null)
    }
}

/** A dropdown over one [kind] of native's words, sending the picked ordinal. */
@Composable
internal fun ModWordRow(
    name: String,
    kind: String,
    ordinal: Int,
    placeholder: String = "",
    onPick: (Int) -> Unit,
) {
    val words = ModCatalog.words(kind)
    DropdownRow(name, words.map { it.label }, words.indexOfFirst { it.ordinal == ordinal }, placeholder = placeholder) {
        onPick(words[it].ordinal)
    }
}

@Composable
internal fun percentText(value: Float): String = stringResource(R.string.modulation_percent, (value * PERCENT).roundToInt())

@Composable
internal fun secondsText(seconds: Float): String =
    if (seconds < 1f) {
        stringResource(R.string.modulation_milliseconds, (seconds * MILLIS).roundToInt())
    } else {
        stringResource(R.string.modulation_seconds, seconds)
    }

private const val PERCENT = 100f
private const val MILLIS = 1000f
