package dev.geode.ui

import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.ExportDefaults
import dev.geode.data.StudioPrefsStore
import dev.geode.export.ExportAspect
import dev.geode.export.ExportRun
import dev.geode.export.LoopSpec
import dev.geode.export.TimeOfDayDrift
import dev.geode.geodeContainer
import dev.geode.ui.theme.GeodeSpacing
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/**
 * Picks the loop's length, seam and palette drift, then starts [ExportController.startLoopRender]
 * through the same destination flow (Videos library or a chosen folder) the other exports use.
 *
 * The visual source is always the currently loaded track — there is nothing else in this build
 * to loop. The soundtrack defaults to that same track; the clip picker lets it be
 * replaced with a longer mix so the finished file can run past the track's own length.
 */
@Composable
fun LoopRenderSheet(
    state: LoopUiState,
    options: ExportDefaults,
    /** There is a song to render over; without one neither button starts anything. */
    hasSong: Boolean,
    onStart: (LoopRenderRequest) -> Unit,
    onStartToDestination: (LoopRenderRequest) -> Unit,
    onCancel: () -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val run = ExportRun.state.collectAsStateWithLifecycle()
    val otherRunning by remember { derivedStateOf { run.value.running } }

    var loopSeconds by rememberSaveable { mutableFloatStateOf(LoopSpec.minLoopMs / 1000f) }
    var crossfadeSeconds by rememberSaveable { mutableFloatStateOf(LoopSpec.defaultCrossfadeMs / 1000f) }
    var driftEnabled by rememberSaveable { mutableStateOf(false) }
    var driftHueTurns by rememberSaveable { mutableFloatStateOf(0.15f) }
    var driftStops by rememberSaveable { mutableFloatStateOf(4f) }
    var audioClips by rememberSaveable { mutableStateOf<List<String>>(emptyList()) }

    val clipPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
            if (uris.isEmpty()) return@rememberLauncherForActivityResult
            // The grant is read-only and per-URI; it must be taken now, while the picker's own
            // grant is still active, so the clip is still readable after a process death and
            // restore — a long-form render is exactly the case meant to survive one.
            scope.launch {
                context.geodeContainer.mediaStore.keepReadAccess(uris)
                audioClips = audioClips + uris.map { it.toString() }
            }
        }

    fun buildRequest(): LoopRenderRequest =
        LoopRenderRequest(
            aspect = ExportAspect.of(options.quality, options.ratio),
            codec = options.codec,
            fps = options.fps,
            loopMs = (loopSeconds * 1000).toLong(),
            crossfadeMs = (crossfadeSeconds * 1000).toLong(),
            drift =
                if (driftEnabled) {
                    TimeOfDayDrift(hueTurns = driftHueTurns, warmth = 0f, stops = driftStops.roundToInt())
                } else {
                    TimeOfDayDrift.None
                },
            audioClips = audioClips.map { Uri.parse(it) },
        )

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.export_loop_title)) },
        text = {
            // Taller than a phone on its side: without the scroll, Render loop is out of reach there.
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                when (val phase = state.phase) {
                    is ExportPhase.Running -> LoopRenderRunning(phase.progress)
                    is ExportPhase.Done -> LoopRenderDone(phase.resultUri, state.customDestination)
                    is ExportPhase.Failed ->
                        Text(
                            stringResource(R.string.export_failed, phase.message),
                            color = MaterialTheme.colorScheme.error,
                        )
                    ExportPhase.Idle, ExportPhase.Loading ->
                        LoopRenderControls(
                            loopSeconds = loopSeconds,
                            onLoopSecondsChange = { loopSeconds = it },
                            crossfadeSeconds = crossfadeSeconds,
                            onCrossfadeSecondsChange = { crossfadeSeconds = it },
                            driftEnabled = driftEnabled,
                            onDriftEnabledChange = { driftEnabled = it },
                            driftHueTurns = driftHueTurns,
                            onDriftHueTurnsChange = { driftHueTurns = it },
                            driftStops = driftStops,
                            onDriftStopsChange = { driftStops = it },
                            audioClips = audioClips,
                            onAddClips = { clipPicker.launchPicker(context, arrayOf("audio/*")) },
                            onRemoveClip = { clip -> audioClips = audioClips - clip },
                            canStart = hasSong && !otherRunning,
                            otherRunning = otherRunning,
                            onStart = { onStart(buildRequest()) },
                            onStartToDestination = { onStartToDestination(buildRequest()) },
                        )
                }
            }
        },
        confirmButton = {
            if (state.phase.isRunning) {
                TextButton(onClick = onCancel) { Text(stringResource(R.string.export_cancel)) }
            } else {
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_close)) }
            }
        },
    )
}

@Composable
private fun LoopRenderRunning(progress: Float) {
    LinearProgressIndicator(
        progress = { progress },
        modifier = Modifier.fillMaxWidth(),
    )
    Text(
        stringResource(R.string.export_loop_rendering, (progress * 100).roundToInt()),
        style = MaterialTheme.typography.labelMedium,
    )
    Text(
        stringResource(R.string.export_leave_hint),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

@Composable
private fun LoopRenderDone(
    resultUri: Uri,
    customDestination: Boolean,
) {
    val context = LocalContext.current
    val chooserTitle = stringResource(R.string.export_upload_share_to)
    Text(
        stringResource(if (customDestination) R.string.export_saved_folder else R.string.export_saved_library),
        style = MaterialTheme.typography.bodyMedium,
    )
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = {
            val share =
                Intent(Intent.ACTION_SEND).apply {
                    type = "video/mp4"
                    putExtra(Intent.EXTRA_STREAM, resultUri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            context.startActivity(Intent.createChooser(share, chooserTitle))
        }) {
            Text(stringResource(R.string.export_upload_drive))
        }
    }
}

@Suppress("LongParameterList")
@Composable
private fun LoopRenderControls(
    loopSeconds: Float,
    onLoopSecondsChange: (Float) -> Unit,
    crossfadeSeconds: Float,
    onCrossfadeSecondsChange: (Float) -> Unit,
    driftEnabled: Boolean,
    onDriftEnabledChange: (Boolean) -> Unit,
    driftHueTurns: Float,
    onDriftHueTurnsChange: (Float) -> Unit,
    driftStops: Float,
    onDriftStopsChange: (Float) -> Unit,
    audioClips: List<String>,
    onAddClips: () -> Unit,
    onRemoveClip: (String) -> Unit,
    canStart: Boolean,
    otherRunning: Boolean,
    onStart: () -> Unit,
    onStartToDestination: () -> Unit,
) {
    Text(stringResource(R.string.export_loop_source_hint), style = MaterialTheme.typography.bodySmall)
    val context = LocalContext.current
    val lyricsWanted = remember { StudioPrefsStore(context.geodeContainer.prefsFiles.general).renderLyrics() }
    if (lyricsWanted) Text(stringResource(R.string.export_loop_no_lyrics), style = MaterialTheme.typography.bodySmall)
    CrystalSlider(
        label = stringResource(R.string.export_loop_length, loopSeconds.roundToInt()),
        value = loopSeconds,
        onValueChange = onLoopSecondsChange,
        valueRange = (LoopSpec.minLoopMs / 1000f)..(LoopSpec.maxLoopMs / 1000f),
    )
    CrystalSlider(
        label = stringResource(R.string.export_loop_crossfade, crossfadeSeconds),
        value = crossfadeSeconds,
        onValueChange = onCrossfadeSecondsChange,
        valueRange = (LoopSpec.minCrossfadeMs / 1000f)..(LoopSpec.maxCrossfadeMs / 1000f),
    )
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = GeodeSpacing.TouchTarget)
            .toggleable(value = driftEnabled, role = Role.Switch, onValueChange = onDriftEnabledChange),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(stringResource(R.string.export_loop_drift_toggle), Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
        Switch(checked = driftEnabled, onCheckedChange = null)
    }
    if (driftEnabled) {
        CrystalSlider(
            label = stringResource(R.string.export_loop_drift_hue, (driftHueTurns * 360).roundToInt()),
            value = driftHueTurns,
            onValueChange = onDriftHueTurnsChange,
            valueRange = -0.5f..0.5f,
        )
        CrystalSlider(
            label = stringResource(R.string.export_loop_drift_stops, driftStops.roundToInt()),
            value = driftStops,
            onValueChange = onDriftStopsChange,
            valueRange = 2f..LoopSpec.maxDriftStops.toFloat(),
            steps = LoopSpec.maxDriftStops - 3,
        )
    }
    Text(stringResource(R.string.export_loop_soundtrack_title), style = MaterialTheme.typography.labelMedium)
    Text(
        if (audioClips.isEmpty()) {
            stringResource(R.string.export_loop_soundtrack_empty)
        } else {
            stringResource(
                R.string.export_loop_soundtrack_count,
                pluralStringResource(R.plurals.clip_count, audioClips.size, audioClips.size),
            )
        },
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    audioClips.forEach { clip ->
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                clip.substringAfterLast('/').substringAfterLast(':'),
                Modifier.weight(1f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.bodySmall,
            )
            TextButton(onClick = { onRemoveClip(clip) }) { Text(stringResource(R.string.action_delete)) }
        }
    }
    PanelButton(stringResource(R.string.export_loop_soundtrack_add), onClick = onAddClips, modifier = Modifier.fillMaxWidth())
    if (otherRunning) {
        Text(
            stringResource(R.string.export_other_running),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    LitButton(stringResource(R.string.export_loop_start), onClick = onStart, modifier = Modifier.fillMaxWidth(), enabled = canStart)
    PanelButton(
        stringResource(R.string.export_render_to_folder),
        onClick = onStartToDestination,
        modifier = Modifier.fillMaxWidth(),
        enabled = canStart,
    )
}
