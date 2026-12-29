package dev.geode.ui

import android.content.Context
import android.content.Intent
import android.content.res.Resources
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import dev.geode.R
import dev.geode.data.TemplateImport
import dev.geode.data.TemplateWrite
import dev.geode.data.VideoTemplate
import dev.geode.stage.StageView
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import kotlinx.coroutines.launch

/**
 * Save-load-share for video templates, opened next to the preset library it mirrors
 * (see [PresetsTab]'s More menu). Reuses [PresetLink]'s wire format through the native
 * template codec, so nothing here re-implements parsing or the bounded-inflate guard.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TemplatesSheet(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    onDismiss: () -> Unit,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val viz by viewModel.vizState.collectAsStateWithLifecycle()
    val library by visualsViewModel.templates.collectAsStateWithLifecycle()
    val context = LocalContext.current
    // Resolved here rather than inside the click lambda: lint (LocalContextGetResourceValueCall)
    // rejects Context.getString through LocalContext because it is not configuration-aware.
    val clipboardEmptyNote = stringResource(R.string.template_clipboard_empty)
    val resources = LocalResources.current
    var note by remember { mutableStateOf<String?>(null) }
    var saveName by remember { mutableStateOf("") }
    var deleting by remember { mutableStateOf<VideoTemplate?>(null) }

    val filePicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) {
                visualsViewModel.importTemplateFile(uri) { outcome -> note = messageFor(outcome, resources) }
            }
        }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        LazyColumn(
            Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item {
                Text(
                    stringResource(R.string.template_sheet_title),
                    Modifier.semantics { heading() },
                    style = MaterialTheme.typography.titleMedium,
                )
            }
            item {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CrystalButton(compact = true, filled = false, onClick = {
                        val pasted = clipboardText(context)
                        if (pasted.isNullOrBlank()) {
                            note = clipboardEmptyNote
                        } else {
                            visualsViewModel.importTemplateText(pasted) { outcome -> note = messageFor(outcome, resources) }
                        }
                    }) { Text(stringResource(R.string.template_paste_link)) }
                    CrystalButton(compact = true, filled = false, onClick = {
                        filePicker.launchPicker(context, arrayOf("*/*"))
                    }) { Text(stringResource(R.string.template_open_file)) }
                }
            }
            note?.let { n ->
                item {
                    Text(
                        n,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            item {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    OutlinedTextField(
                        value = saveName,
                        onValueChange = { saveName = it },
                        modifier = Modifier.weight(1f),
                        placeholder = { Text(stringResource(R.string.template_save_placeholder)) },
                        singleLine = true,
                    )
                    CrystalButton(onClick = {
                        val trimmed = saveName.trim()
                        if (trimmed.isNotEmpty()) {
                            val shader = visualizerView.stage.customShaderFor(viz.sceneId)
                            visualsViewModel.saveCurrentAsTemplate(trimmed, shader) { result ->
                                note =
                                    when (result) {
                                        TemplateWrite.Written -> resources.getString(R.string.template_saved, trimmed)
                                        is TemplateWrite.Failed -> result.why
                                    }
                            }
                            saveName = ""
                        }
                    }) { Text(stringResource(R.string.action_save)) }
                }
            }
            if (library.isNotEmpty()) {
                item {
                    Text(
                        stringResource(R.string.template_library_heading),
                        style = MaterialTheme.typography.titleSmall,
                        color = accentTextColor(),
                    )
                }
            }
            items(library, key = { "t_${it.id.value}" }) { t ->
                TemplateRow(
                    template = t,
                    applyLabel = stringResource(R.string.template_apply),
                    shareLabel = stringResource(R.string.template_share),
                    trailingLabel = stringResource(R.string.template_delete),
                    onApply = { visualsViewModel.applyTemplate(t) },
                    onShare = { shareTemplate(context, visualsViewModel, t) },
                    onTrailing = { deleting = t },
                    trailingIsDestructive = true,
                )
            }
            item {
                Text(
                    stringResource(R.string.template_starters_heading),
                    style = MaterialTheme.typography.titleSmall,
                    color = accentTextColor(),
                )
            }
            items(visualsViewModel.templateStarters, key = { "s_${it.id.value}" }) { t ->
                TemplateRow(
                    template = t,
                    applyLabel = stringResource(R.string.template_apply),
                    shareLabel = null,
                    trailingLabel = stringResource(R.string.template_adopt),
                    onApply = { visualsViewModel.applyTemplate(t) },
                    onShare = null,
                    onTrailing = {
                        visualsViewModel.adoptTemplate(t) { outcome -> note = messageFor(outcome, resources) }
                    },
                    trailingIsDestructive = false,
                )
            }
        }
    }
    deleting?.let { t ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text(stringResource(R.string.template_delete_title, t.name)) },
            text = { Text(stringResource(R.string.template_delete_body)) },
            confirmButton = {
                CrystalButton(onClick = {
                    visualsViewModel.deleteTemplate(t.id)
                    deleting = null
                }) { Text(stringResource(R.string.template_delete)) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.action_cancel)) } },
        )
    }
}

@Composable
private fun TemplateRow(
    template: VideoTemplate,
    applyLabel: String,
    shareLabel: String?,
    trailingLabel: String,
    onApply: () -> Unit,
    onShare: (() -> Unit)?,
    onTrailing: () -> Unit,
    trailingIsDestructive: Boolean,
) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(template.name, Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        IconButton(onClick = onApply) {
            StoneIconArt(StoneIcon.PLAY, applyLabel, tint = MaterialTheme.colorScheme.primary)
        }
        if (shareLabel != null && onShare != null) {
            IconButton(onClick = onShare) {
                StoneIconArt(StoneIcon.SHARE, shareLabel)
            }
        }
        if (trailingIsDestructive) {
            IconButton(onClick = onTrailing) {
                StoneIconArt(StoneIcon.DELETE, trailingLabel, tint = MaterialTheme.colorScheme.error)
            }
        } else {
            TextButton(onClick = onTrailing) { Text(trailingLabel) }
        }
    }
}

private fun messageFor(
    outcome: TemplateImport,
    res: Resources,
): String =
    when (outcome) {
        is TemplateImport.Added -> res.getString(R.string.template_imported, outcome.template.name)
        is TemplateImport.Replaced -> res.getString(R.string.template_updated, outcome.template.name)
        is TemplateImport.Unreadable -> outcome.why
        is TemplateImport.WriteFailed -> outcome.why
    }

private fun shareTemplate(
    context: Context,
    viewModel: VisualsViewModel,
    template: VideoTemplate,
) {
    val subject = context.getString(R.string.template_share_subject, template.name)
    val title = context.getString(R.string.template_share)
    val link = viewModel.templateShareLink(template)
    if (link != null) {
        val send =
            Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_TEXT, link)
            }
        runCatching { context.startActivity(Intent.createChooser(send, title)) }
        return
    }
    // Too long for a link: the template goes as a file instead.
    viewModel.viewModelScope.launch {
        val file = viewModel.templateShareFile(template) ?: return@launch
        val uri = FileProvider.getUriForFile(context, context.packageName + ".presets", file)
        val send =
            Intent(Intent.ACTION_SEND).apply {
                type = "application/json"
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        runCatching { context.startActivity(Intent.createChooser(send, title)) }
    }
}
