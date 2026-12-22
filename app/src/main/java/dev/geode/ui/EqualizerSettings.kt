package dev.geode.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.audio.AudioFxState

@Composable
fun EqualizerSettings(viewModel: SettingsViewModel) {
    val fx by viewModel.audioFx.collectAsStateWithLifecycle()
    EqualizerCard(
        fx = fx,
        onEnabled = viewModel::setAudioFxEnabled,
        onPreset = viewModel::useAudioFxPreset,
        onBand = viewModel::setAudioFxBand,
        onBassBoost = viewModel::setAudioFxBassBoost,
        onLoudness = viewModel::setAudioFxLoudness,
    )
}

@Composable
internal fun EqualizerCard(
    fx: AudioFxState,
    onEnabled: (Boolean) -> Unit,
    onPreset: (Int) -> Unit,
    onBand: (Int, Int) -> Unit,
    onBassBoost: (Int) -> Unit,
    onLoudness: (Int) -> Unit,
) {
    val anyEffect = fx.available || fx.bassAvailable || fx.loudnessAvailable
    val title = stringResource(R.string.eq_title)
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f).semantics { heading() }, style = MaterialTheme.typography.bodyLarge)
            Switch(
                checked = fx.enabled && anyEffect,
                onCheckedChange = onEnabled,
                // The group title is the switch's only label; it sits in a separate node.
                modifier = Modifier.semantics { contentDescription = title },
                enabled = anyEffect,
            )
        }
        if (!fx.attached) {
            Text(
                stringResource(R.string.eq_no_session),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            return@Column
        }
        if (!anyEffect) {
            Text(
                stringResource(R.string.eq_unsupported),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            return@Column
        }
        Text(
            stringResource(R.string.audio_dsp_visuals_notice),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        val controlsOn = fx.enabled
        if (!fx.available) {
            Text(
                stringResource(R.string.eq_partial),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        if (fx.presets.isNotEmpty()) {
            Text(stringResource(R.string.eq_preset), style = MaterialTheme.typography.labelMedium)
            LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                itemsIndexed(fx.presets) { i, name ->
                    FilterChip(
                        selected = fx.presetIndex == i,
                        onClick = { onPreset(i) },
                        label = { Text(name) },
                        enabled = controlsOn,
                    )
                }
            }
            if (fx.presetIndex < 0) {
                Text(
                    stringResource(R.string.eq_custom),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        fx.bands.forEachIndexed { i, band ->
            CrystalSlider(
                label = stringResource(R.string.eq_band, band.label, band.levelLabel),
                value = band.levelMb.toFloat(),
                onValueChange = { onBand(i, it.toInt()) },
                valueRange = band.minMb.toFloat()..band.maxMb.toFloat(),
                enabled = controlsOn,
            )
        }
        if (fx.bassAvailable) {
            CrystalSlider(
                label = stringResource(R.string.eq_bass_boost, fx.bassBoost / 10),
                value = fx.bassBoost.toFloat(),
                onValueChange = { onBassBoost(it.toInt()) },
                valueRange = 0f..fx.bassMax.toFloat(),
                enabled = controlsOn,
            )
        }
        if (fx.loudnessAvailable) {
            CrystalSlider(
                label = stringResource(R.string.eq_loudness, fx.loudnessLabel),
                value = fx.loudness.toFloat(),
                onValueChange = { onLoudness(it.toInt()) },
                valueRange = 0f..fx.loudnessMax.toFloat(),
                enabled = controlsOn,
            )
        }
    }
}
