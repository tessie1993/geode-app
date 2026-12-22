package dev.geode.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon

/** Everything that changes what is heard: the equalizer, bass, loudness and ReplayGain. */
@Composable
fun SoundScreen(onOpenSettings: () -> Unit) {
    val viewModel: SettingsViewModel = geodeViewModel()
    val fx by viewModel.audioFx.collectAsStateWithLifecycle()
    val prefs by viewModel.playerPrefs.collectAsStateWithLifecycle()
    val actions = remember(viewModel) { EqualizerActions(viewModel) }
    Column(Modifier.fillMaxSize()) {
        ScreenHeading(stringResource(R.string.nav_sound)) {
            EqualizerSwitch(fx, actions.onEnabled, Modifier.padding(end = GeodeSpacing.S))
            ScreenMenu { pick ->
                MenuLine(Icons.Filled.Settings, stringResource(R.string.nav_settings)) { pick(onOpenSettings) }
            }
        }
        Column(
            Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .wrapContentSize(Alignment.TopCenter)
                .widthIn(max = DESK_MAX)
                .padding(top = GeodeSpacing.S, bottom = GeodeSpacing.L),
            verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
        ) {
            EqualizerControls(fx, actions)
            ReplayGainRow(prefs.replayGainMode) { viewModel.setPlayerPrefs(prefs.copy(replayGainMode = it)) }
            Text(
                stringResource(R.string.audio_dsp_visuals_notice),
                Modifier.padding(horizontal = ScreenMargin),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** ReplayGain's mode as a row; its choices open where its value stands. The preamp stays in Settings. */
@Composable
private fun ReplayGainRow(
    mode: Int,
    onMode: (Int) -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val names = REPLAYGAIN_MODES.associate { (id, label) -> id to stringResource(label) }
    Box {
        OpenRow(stringResource(R.string.playback_replaygain), names[mode].orEmpty(), { open = true })
        Box(Modifier.align(Alignment.BottomEnd).padding(end = ScreenMargin)) {
            DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                REPLAYGAIN_MODES.forEach { (id, _) ->
                    MenuLine(LineIcon.CHECK.vector.takeIf { id == mode }, names.getValue(id), on = id == mode) {
                        open = false
                        onMode(id)
                    }
                }
            }
        }
    }
}

/** The desk never stretches past this on a tablet, so a fader stays a finger's reach from the next. */
private val DESK_MAX = 600.dp
