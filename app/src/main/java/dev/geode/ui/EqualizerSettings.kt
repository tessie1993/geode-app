@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.audio.AudioFxState
import dev.geode.ui.theme.GeodeSpacing
import kotlin.math.roundToInt

/** What a turn of the equalizer's controls does, whichever screen draws them. */
internal class EqualizerActions(
    val onEnabled: (Boolean) -> Unit,
    val onPreset: (Int) -> Unit,
    val onBand: (Int, Int) -> Unit,
    val onBassBoost: (Int) -> Unit,
    val onLoudness: (Int) -> Unit,
) {
    constructor(viewModel: SettingsViewModel) : this(
        onEnabled = viewModel::setAudioFxEnabled,
        onPreset = viewModel::useAudioFxPreset,
        onBand = viewModel::setAudioFxBand,
        onBassBoost = viewModel::setAudioFxBassBoost,
        onLoudness = viewModel::setAudioFxLoudness,
    )
}

/** Whether the device granted anything to turn: without it there is nothing to switch on. */
internal val AudioFxState.anyEffect: Boolean get() = available || bassAvailable || loudnessAvailable

/** Settings › Sound & equalizer: the Sound screen's own controls under a titled switch. */
@Composable
fun EqualizerSettings(viewModel: SettingsViewModel) {
    val fx by viewModel.audioFx.collectAsStateWithLifecycle()
    EqualizerCard(fx, remember(viewModel) { EqualizerActions(viewModel) })
}

@Composable
internal fun EqualizerCard(
    fx: AudioFxState,
    actions: EqualizerActions,
) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                stringResource(R.string.eq_title),
                Modifier.weight(1f).semantics { heading() },
                style = MaterialTheme.typography.bodyLarge,
            )
            EqualizerSwitch(fx, actions.onEnabled)
        }
        EqualizerControls(fx, actions, margin = 0.dp)
    }
}

/** The whole effects chain, on or off. */
@Composable
internal fun EqualizerSwitch(
    fx: AudioFxState,
    onEnabled: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    // The title beside it is a separate node, so the switch carries its own name.
    val title = stringResource(R.string.eq_title)
    Switch(
        checked = fx.enabled && fx.anyEffect,
        onCheckedChange = onEnabled,
        modifier = modifier.semantics { contentDescription = title },
        enabled = fx.anyEffect,
    )
}

/**
 * The equalizer itself: its presets, the faders with their curve, and the two knobs. [margin] is the edge the screen
 * leaves; the presets scroll through it. [deskHeight] is the faders' own height. A device that grants nothing, or no sound yet, says so in their place.
 */
@Composable
internal fun EqualizerControls(
    fx: AudioFxState,
    actions: EqualizerActions,
    modifier: Modifier = Modifier,
    margin: Dp = ScreenMargin,
    deskHeight: Dp = DESK_HEIGHT,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(GeodeSpacing.L)) {
        if (!fx.attached || !fx.anyEffect) {
            EqualizerNote(if (fx.attached) R.string.eq_unsupported else R.string.eq_no_session, margin)
            return@Column
        }
        if (!fx.available) EqualizerNote(R.string.eq_partial, margin)
        if (fx.presets.isNotEmpty()) {
            ChoiceStrip(fx.presets, fx.presetIndex, actions.onPreset, enabled = fx.enabled, margin = margin)
        }
        if (fx.bands.isNotEmpty()) {
            FaderDesk(
                fx.bands.map {
                    Fader(
                        name = it.label,
                        shortName = it.label.removeSuffix(HERTZ).replace(KILOHERTZ, "k"),
                        valueText = it.levelLabel.removeSuffix(DB),
                        spoken = it.levelLabel,
                        value = it.levelMb.toFloat(),
                        min = it.minMb.toFloat(),
                        max = it.maxMb.toFloat(),
                    )
                },
                onChange = { i, mb -> actions.onBand(i, mb.roundToInt()) },
                Modifier.padding(horizontal = margin),
                enabled = fx.enabled,
                height = deskHeight,
            )
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = margin), horizontalArrangement = Arrangement.SpaceEvenly) {
            if (fx.bassAvailable) {
                RoundKnob(
                    name = stringResource(R.string.eq_bass_boost),
                    valueText = stringResource(R.string.eq_percent, percentOf(fx.bassBoost, fx.bassMax)),
                    fraction = fractionOf(fx.bassBoost, fx.bassMax),
                    onTurn = { actions.onBassBoost((it * fx.bassMax).roundToInt()) },
                    enabled = fx.enabled,
                )
            }
            if (fx.loudnessAvailable) {
                RoundKnob(
                    name = stringResource(R.string.eq_loudness),
                    valueText = fx.loudnessLabel,
                    fraction = fractionOf(fx.loudness, fx.loudnessMax),
                    onTurn = { actions.onLoudness((it * fx.loudnessMax).roundToInt()) },
                    enabled = fx.enabled,
                )
            }
        }
    }
}

@Composable
private fun EqualizerNote(
    text: Int,
    margin: Dp,
) {
    Text(
        stringResource(text),
        Modifier.padding(horizontal = margin),
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

private fun fractionOf(
    value: Int,
    max: Int,
): Float = if (max > 0) (value / max.toFloat()).coerceIn(0f, 1f) else 0f

private fun percentOf(
    value: Int,
    max: Int,
): Int = (fractionOf(value, max) * 100).roundToInt()

/** The unit a band's level ends in; over a fader the number alone fits, and is heard with its unit. */
private const val DB = " dB"

/** The units a band's name ends in: under a fader "250" and "4k" fit, as other equalizers write them. */
private const val HERTZ = " Hz"
private const val KILOHERTZ = " kHz"
