package dev.geode.ui

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.export.ExportRun
import dev.geode.model.TourSpot
import dev.geode.ui.tour.tourTarget

/**
 * The bottom of Studio › Render: the one Render button, then, once a
 * render is under way, its progress and Cancel, and once it is done, the file itself (Open, Share,
 * Show in folder). Before this the finished video was only named by a sentence in a dialog that
 * closed, so users never found what they had made.
 */
@Composable
internal fun RenderBar(
    exportState: State<ExportUiState>,
    renderLabel: String,
    canRender: Boolean,
    onRender: () -> Unit,
    onCancel: () -> Unit,
    onClearResult: () -> Unit,
    modifier: Modifier = Modifier,
) {
    // Read here, not by the caller: progress moves up to 20 times a second and only this bar needs it.
    val export = exportState.value
    // A loop render, or one an earlier window started: only one runs at a time, and this one's progress is not here.
    val run = ExportRun.state.collectAsStateWithLifecycle()
    val otherRunning by remember { derivedStateOf { run.value.running } }
    Column(
        modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(horizontal = ScreenMargin, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        when (val phase = export.phase) {
            is ExportPhase.Running, ExportPhase.Loading -> RenderProgress(export, onCancel)
            is ExportPhase.Done -> RenderResult(export, phase, onClearResult)
            is ExportPhase.Failed ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.export_failed, phase.message),
                        Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite },
                        color = MaterialTheme.colorScheme.error,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    TextButton(onClick = onClearResult) { Text(stringResource(R.string.action_close)) }
                }
            // A cancelled batch with nothing saved ends Idle but still owes the user its summary.
            ExportPhase.Idle -> export.batch?.let { BatchSummary(it, onClearResult) }
        }
        if (!export.phase.isBusy) {
            if (otherRunning) {
                Text(
                    stringResource(R.string.export_other_running),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            BigButton(renderLabel, onRender, Modifier.tourTarget(TourSpot.STUDIO_RENDER), enabled = canRender && !otherRunning)
        }
    }
}

@Composable
private fun RenderProgress(
    export: ExportUiState,
    onCancel: () -> Unit,
) {
    val phase = export.phase
    // Progress lands per frame; reading it only here keeps the options above from recomposing with it.
    val run by ExportRun.state.collectAsStateWithLifecycle()
    val batch = export.batch
    val current = batch?.current
    if (batch != null && current != null) {
        Text(
            stringResource(R.string.render_batch_progress, batch.outcomes.size + 1, batch.tracks.size, current.title),
            style = MaterialTheme.typography.labelMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
    Text(
        listOfNotNull(
            stringResource(R.string.export_rendering_offline),
            run.secondsRemaining?.let { ExportRun.describeEta(LocalResources.current, it) },
        ).joinToString(" · "),
        style = MaterialTheme.typography.bodyMedium,
    )
    LinearProgressIndicator(progress = { phase.progress }, modifier = Modifier.fillMaxWidth())
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            stringResource(R.string.export_leave_hint),
            Modifier.weight(1f),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        TextButton(onClick = onCancel) { Text(stringResource(R.string.export_cancel)) }
    }
}

@Composable
private fun RenderResult(
    export: ExportUiState,
    phase: ExportPhase.Done,
    onClearResult: () -> Unit,
) {
    val context = LocalContext.current
    val resources = LocalResources.current
    val chooserTitle = stringResource(R.string.export_upload_share_to)
    val batch = export.batch
    if (batch != null) {
        BatchSummary(batch, onClose = null)
    } else {
        Text(
            export.fileName?.let { stringResource(R.string.render_saved_named, it) }
                ?: stringResource(R.string.export_saved_folder),
            Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            style = MaterialTheme.typography.bodyMedium,
        )
    }
    export.loudnessAdvice?.let { advice ->
        Text(
            advice.text(resources),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        CrystalButton(compact = true, onClick = { StudioInbox.request = StudioRequest.Play(phase.resultUri, export.fileName) }) {
            Text(stringResource(R.string.render_open))
        }
        CrystalButton(compact = true, filled = false, onClick = {
            context.shareVideo(phase.resultUri, chooserTitle, title = export.fileName, subject = export.fileName)
        }) {
            Text(stringResource(R.string.render_share))
        }
        // A picked folder is the user's own and has no path we can open; the library folder does.
        if (!export.customDestination) {
            CrystalButton(compact = true, filled = false, onClick = { context.showRendersFolder() }) {
                Text(stringResource(R.string.render_show_in_folder))
            }
        }
        TextButton(onClick = onClearResult) { Text(stringResource(R.string.action_close)) }
    }
}

/**
 * "7 of 8 rendered" and, under it, each failed track with its reason. With [onClose] (a batch
 * that saved nothing) it also carries its own Close; otherwise the result's buttons follow it.
 */
@Composable
private fun BatchSummary(
    batch: RenderBatch,
    onClose: (() -> Unit)?,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f).semantics { liveRegion = LiveRegionMode.Polite }) {
            Text(
                stringResource(R.string.render_batch_summary, batch.savedCount, batch.tracks.size),
                style = MaterialTheme.typography.bodyMedium,
            )
            batch.failures.forEach { (track, reason) ->
                Text(
                    stringResource(R.string.render_batch_failed_track, track.title, reason),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.error,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (onClose != null) TextButton(onClick = onClose) { Text(stringResource(R.string.action_close)) }
    }
}

/**
 * Opens Movies/BeatRealms in a file manager. Android has no one intent for "show this folder", so this
 * tries the system Files app's own directory view first, then any app that views a folder, then
 * the Files app at its start screen. Returns false when nothing on the device took any of them.
 */
internal fun Context.showRendersFolder(): Boolean {
    val folder = DocumentsContract.buildDocumentUri(EXTERNAL_STORAGE_DOCUMENTS, "primary:$RENDERS_RELATIVE_PATH")
    val attempts =
        listOf(
            Intent(Intent.ACTION_VIEW).setDataAndType(folder, DocumentsContract.Document.MIME_TYPE_DIR),
            Intent(Intent.ACTION_VIEW).setDataAndType(folder, "resource/folder"),
            Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_FILES),
        )
    return attempts.any { intent ->
        runCatching { startActivity(intent) }.isSuccess
    }
}

private const val EXTERNAL_STORAGE_DOCUMENTS = "com.android.externalstorage.documents"

// Where VideoExporter puts a render it saves without a picked folder (its RELATIVE_PATH).
private const val RENDERS_RELATIVE_PATH = "Movies/BeatRealms"

// Shares a finished video: the Render bar's Share and My videos' Share build the one SEND intent here.
internal fun android.content.Context.shareVideo(
    uri: Uri,
    chooserTitle: String,
    title: String? = null,
    subject: String? = null,
) {
    val send =
        Intent(Intent.ACTION_SEND)
            .setType("video/mp4")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            .apply {
                // ClipData mirrors EXTRA_STREAM so share targets that read ClipData rather than
                // the intent extra (most do, for a preview/thumbnail) still see the video.
                clipData = ClipData.newUri(contentResolver, title ?: chooserTitle, uri)
                if (title != null) putExtra(Intent.EXTRA_TITLE, title)
                if (subject != null) putExtra(Intent.EXTRA_SUBJECT, subject)
            }
    runCatching { startActivity(Intent.createChooser(send, chooserTitle)) }
}

// Plays a finished video in another app: "Open in another app" in My videos and in the app's own player.
internal fun android.content.Context.viewVideo(uri: Uri) {
    val view =
        Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "video/mp4")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    runCatching { startActivity(view) }
}
