package dev.geode.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon

/** The Player's Sound page, everything that changes what is heard: the equalizer, bass, loudness and ReplayGain. */
@Composable
internal fun SoundPage() {
    val viewModel: SettingsViewModel = geodeViewModel()
    val fx by viewModel.audioFx.collectAsStateWithLifecycle()
    val prefs by viewModel.playerPrefs.collectAsStateWithLifecycle()
    val actions = remember(viewModel) { EqualizerActions(viewModel) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val desk = deskHeight(maxHeight)
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .wrapContentSize(Alignment.TopCenter)
                .widthIn(max = DESK_MAX)
                .padding(bottom = GeodeSpacing.L),
            verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
        ) {
            Row(Modifier.padding(horizontal = ScreenMargin), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.eq_title), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
                EqualizerSwitch(fx, actions.onEnabled)
            }
            EqualizerControls(fx, actions, deskHeight = desk)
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

/**
 * The faders' height on a page [page] tall: with the title, the presets and the names under the faders in view, and the
 * top of the knobs showing there is more below. A page too short for that scrolls.
 */
@Composable
private fun deskHeight(page: Dp): Dp {
    val words = with(LocalDensity.current) { FADER_WORDS.toDp() }
    return (page - OVER_DESK - words - UNDER_DESK).coerceIn(DESK_LEAST, DESK_HEIGHT)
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

/** The title's row, the presets and the gaps between them. */
private val OVER_DESK = 120.dp

/** The value over a fader and its name under it, a line each. */
private val FADER_WORDS = 40.sp

/** What of the knobs shows under the desk. */
private val UNDER_DESK = 40.dp
private val DESK_LEAST = 168.dp
