package dev.geode.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CreateNewFolder
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.BuiltInPresets
import dev.geode.engine.bridge.LooksNative
import dev.geode.model.PresetEntry
import dev.geode.model.PresetFilter
import dev.geode.model.PresetFiltering
import dev.geode.model.VizPlaylistEntry
import dev.geode.stage.StageView
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt

/**
 * Looks › Presets: the built-ins and the user's own presets.
 *
 * It opens on what can be used now ([PresetSectionsGrid]): the presets of the style on screen by name, then the user's
 * own as pictures, then every other style as one picture with its count, the ones this user may keep first. It was a
 * text list of 775 rows with no pictures (owner), because no style had one and a generated gradient said nothing about
 * the look; every style has its own frame now ([StylePicture]), so a picture says which look a preset starts from, and
 * nobody scrolls past seven hundred locked rows to reach their own.
 *
 * A tap applies a preset; its button or a long press (or the TalkBack action "Preset actions") opens one sheet with
 * everything else. The filters are one strip: the four fixed shelves (All, For this style, Mine, Built-in), then
 * "Folders", whose menu lists every folder and "New folder", so the strip stays one row however many there are.
 *
 * One way to save, at the top: "Save as preset" opens one dialog with the name and the
 * folder, and calls the same [VisualsViewModel.savePreset] as Customize's "Save as preset", with
 * the stage's own shader text so a custom GLSL look is kept too.
 *
 * A preset of a Pro style shows the ♛; tapping it opens the paywall through the session's gate
 * rather than hiding it: seeing what Pro holds is the case for it.
 */
@Composable
internal fun PresetsTab(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    val presets by remember { derivedStateOf { vizState.value.presets } }
    val sceneId by remember { derivedStateOf { vizState.value.sceneId } }
    val vizPlaylist by remember { derivedStateOf { vizState.value.vizPlaylist } }
    val gate by viewModel.gate.collectAsStateWithLifecycle()
    val presetFolders by visualsViewModel.presetFolders.collectAsStateWithLifecycle()
    val folders = presetFolders.folders
    val context = LocalContext.current
    val resources = LocalResources.current
    var filterKey by rememberSaveable { mutableStateOf(FILTER_ALL) }
    // The other style whose presets are open in the page.
    var openStyle by rememberSaveable { mutableStateOf<String?>(null) }
    // The preset the user tapped last, so it stays lit over another with the same look.
    var lastTapped by rememberSaveable { mutableStateOf<String?>(null) }
    var dialog by remember { mutableStateOf<PresetDialog?>(null) }
    var menuFor by remember { mutableStateOf<String?>(null) }
    var importNote by remember { mutableStateOf<String?>(null) }
    var showTemplates by remember { mutableStateOf(false) }
    var showBackground by remember { mutableStateOf(false) }
    val presetFilePicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) {
                visualsViewModel.importPresetFile(uri) { name ->
                    importNote =
                        name?.let { resources.getString(R.string.presets_added, it) }
                            ?: resources.getString(R.string.presets_file_not_preset)
                }
            }
        }
    val byName = remember(presets) { presets.associateBy { it.name } }
    // Two native calls per preset: once per list or style.
    val builtIn = remember(presets) { presets.map { BuiltInPresets.isBuiltIn(it.name) } }
    val forStyle = remember(presets, sceneId) { presets.map { LooksNative.presetMatchesScene(it.sceneId, sceneId) } }
    // Derived: a pinch or a macro moves the params many times a second, and the page follows only when
    // that changes which presets match the stage.
    val onStage by remember(presets) {
        derivedStateOf {
            val stage = vizState.value
            presets.filter { it.sceneId == stage.sceneId && it.params == stage.params }.mapTo(HashSet()) { it.name }
        }
    }
    val entries =
        remember(presets, builtIn, forStyle, onStage, presetFolders, gate) {
            presets.mapIndexed { i, p ->
                PresetEntry(
                    name = p.name,
                    sceneId = p.sceneId,
                    builtIn = builtIn[i],
                    folder = presetFolders.folderOf(p.name),
                    forThisStyle = forStyle[i],
                    onStage = p.name in onStage,
                    locked = !gate.allowsStyle(p.sceneId),
                )
            }
        }
    val filters = remember(folders) { PresetFiltering.filters(folders) }
    val filter = filters.firstOrNull { filterKeyOf(it) == filterKey } ?: PresetFilter.All
    val sections = remember(entries, filter, openStyle) { PresetFiltering.sections(entries, filter, openStyle) }
    val applied = remember(entries, lastTapped) { PresetFiltering.applied(entries, lastTapped) }
    val queued = remember(vizPlaylist) { vizPlaylist.mapNotNullTo(HashSet()) { it.presetName } }
    val openFolder = (filter as? PresetFilter.Folder)?.name

    Column(Modifier.fillMaxSize()) {
        PresetsToolbar(
            openFolder = openFolder,
            onSave = { dialog = PresetDialog.Save(openFolder.orEmpty()) },
            onPaste = {
                val pasted = clipboardText(context)
                if (pasted.isNullOrBlank()) {
                    importNote = resources.getString(R.string.presets_clipboard_empty)
                } else {
                    visualsViewModel.importPresetLink(pasted) { name ->
                        importNote =
                            name?.let { resources.getString(R.string.presets_added, it) }
                                ?: resources.getString(R.string.presets_clipboard_not_link)
                    }
                }
            },
            onOpenFile = { presetFilePicker.launch(arrayOf("*/*")) },
            onRenameFolder = { openFolder?.let { dialog = PresetDialog.RenameFolder(it) } },
            onTemplates = { showTemplates = true },
            onBackground = { showBackground = true },
        )
        importNote?.let { note ->
            Text(
                note,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier =
                    Modifier
                        .padding(horizontal = GeodeSpacing.L, vertical = GeodeSpacing.XS)
                        .semantics { liveRegion = LiveRegionMode.Polite },
            )
        }
        PresetFilterRow(
            filters = filters,
            selected = filter,
            onSelect = {
                filterKey = filterKeyOf(it)
                openStyle = null
            },
            onRenameFolder = { dialog = PresetDialog.RenameFolder(it) },
            onNewFolder = { dialog = PresetDialog.NewFolder() },
        )
        if (sections.isEmpty) {
            EmptyPresets(filter)
        } else {
            // Its own place per filter: another shelf starts at its top.
            key(filterKeyOf(filter)) {
                PresetSectionsGrid(
                    sections = sections,
                    texts = sectionTexts(filter, sceneId),
                    openStyle = openStyle,
                    onOpenStyle = { openStyle = it },
                    picks =
                        PresetPicks(
                            applied = applied,
                            queued = queued,
                            onTap = { name ->
                                byName[name]?.let { p ->
                                    lastTapped = p.name
                                    viewModel.applyPreset(p)
                                }
                            },
                            onMenu = { menuFor = it },
                        ),
                )
            }
        }
    }

    // A preset deleted or renamed from elsewhere while its sheet was open just closes the sheet.
    menuFor?.let(byName::get)?.let { preset ->
        val name = preset.name
        val playlistIndex = vizPlaylistIndexOf(vizPlaylist, name)
        PresetActionsSheet(
            preset = preset,
            builtIn = BuiltInPresets.isBuiltIn(name),
            inPlaylist = playlistIndex >= 0,
            onDismiss = { menuFor = null },
            onAction = { action ->
                menuFor = null
                when (action) {
                    PresetAction.PLAYLIST ->
                        if (playlistIndex >= 0) {
                            viewModel.removeVizPlaylistAt(playlistIndex)
                        } else {
                            viewModel.addToVizPlaylist(
                                VizPlaylistEntry(sceneId = preset.sceneId, presetName = name, label = name),
                            )
                        }
                    PresetAction.SHARE -> sharePreset(context, visualsViewModel, name, presetLineLabel(name, preset.sceneId))
                    PresetAction.DUPLICATE ->
                        visualsViewModel.duplicatePreset(name)?.let { importNote = resources.getString(R.string.presets_copy_made, it) }
                    PresetAction.RENAME -> dialog = PresetDialog.Rename(name)
                    PresetAction.MOVE -> dialog = PresetDialog.Move(name)
                    PresetAction.REPLACE -> dialog = PresetDialog.Replace(name)
                    PresetAction.DELETE -> dialog = PresetDialog.Delete(name)
                }
            },
        )
    }

    val saveCurrent: (String, String) -> Unit = { name, folder ->
        visualsViewModel.savePreset(
            name,
            visualizerView.stage.customShaderFor(viewModel.vizState.value.sceneId),
            folder,
        )
        // What was just saved is what the stage shows, so it is the one lit.
        lastTapped = LooksNative.presetCleanName(name, "")
    }
    val close = { dialog = null }
    when (val d = dialog) {
        null -> Unit
        is PresetDialog.Save ->
            SavePresetDialog(
                initialFolder = d.folder,
                folders = folders,
                presets = presets,
                onDismiss = close,
                onSave = { name, folder ->
                    saveCurrent(name, folder)
                    close()
                },
            )
        is PresetDialog.Rename ->
            NameDialog(
                title = stringResource(R.string.presets_rename_title),
                initial = d.name,
                confirmLabel = stringResource(R.string.action_rename),
                error = { presetRenameError(resources, it, d.name, presets.map { p -> p.name }) },
                onDismiss = close,
                onConfirm = { to ->
                    visualsViewModel.renamePreset(d.name, to)?.let { if (lastTapped == d.name) lastTapped = it }
                    close()
                },
            )
        is PresetDialog.Move ->
            MovePresetDialog(
                name = d.name,
                current = presetFolders.folderOf(d.name),
                folders = folders,
                onDismiss = close,
                onMove = { folder ->
                    visualsViewModel.movePresetToFolder(d.name, folder)
                    close()
                },
                onNewFolder = { dialog = PresetDialog.NewFolder(thenMove = d.name) },
            )
        is PresetDialog.Replace ->
            ConfirmDialog(
                title = stringResource(R.string.presets_replace_title, d.name),
                text = stringResource(R.string.presets_replace_text),
                confirmLabel = stringResource(R.string.presets_replace),
                onDismiss = close,
                onConfirm = {
                    saveCurrent(d.name, presetFolders.folderOf(d.name))
                    close()
                },
            )
        is PresetDialog.Delete ->
            ConfirmDialog(
                title = stringResource(R.string.presets_delete_title, d.name),
                text = stringResource(R.string.presets_delete_text),
                confirmLabel = stringResource(R.string.action_delete),
                onDismiss = close,
                onConfirm = {
                    visualsViewModel.deletePreset(d.name)
                    close()
                },
            )
        is PresetDialog.NewFolder ->
            NameDialog(
                title = stringResource(R.string.presets_new_folder),
                initial = "",
                confirmLabel = stringResource(R.string.presets_make_folder),
                error = { folderNameError(resources, it, null, folders) },
                onDismiss = close,
                onConfirm = { raw ->
                    val name = LooksNative.presetFolderName(raw)
                    visualsViewModel.addPresetFolder(name)
                    if (d.thenMove != null) {
                        visualsViewModel.movePresetToFolder(d.thenMove, name)
                    } else {
                        filterKey = filterKeyOf(PresetFilter.Folder(name))
                    }
                    close()
                },
            )
        is PresetDialog.RenameFolder ->
            NameDialog(
                title = stringResource(R.string.presets_rename_folder),
                initial = d.name,
                confirmLabel = stringResource(R.string.action_rename),
                error = { folderNameError(resources, it, d.name, folders) },
                onDismiss = close,
                onConfirm = { raw ->
                    val to = LooksNative.presetFolderName(raw)
                    visualsViewModel.renamePresetFolder(d.name, to)
                    if (openFolder == d.name) filterKey = filterKeyOf(PresetFilter.Folder(to))
                    close()
                },
            )
    }
    if (showTemplates) {
        TemplatesSheet(viewModel, visualizerView, onDismiss = { showTemplates = false })
    }
    if (showBackground) {
        BackgroundSheet(onDismiss = { showBackground = false })
    }
}

/** What the preset sheet offers; [PresetsTab] decides what each one does. */
internal enum class PresetAction { PLAYLIST, SHARE, DUPLICATE, RENAME, MOVE, REPLACE, DELETE }

/** What the page asks the user about, one at a time. */
private sealed interface PresetDialog {
    data class Save(
        val folder: String,
    ) : PresetDialog

    data class Rename(
        val name: String,
    ) : PresetDialog

    data class Move(
        val name: String,
    ) : PresetDialog

    data class Replace(
        val name: String,
    ) : PresetDialog

    data class Delete(
        val name: String,
    ) : PresetDialog

    /** [thenMove] is the preset that asked for the folder from Move, which goes into it at once. */
    data class NewFolder(
        val thenMove: String? = null,
    ) : PresetDialog

    data class RenameFolder(
        val name: String,
    ) : PresetDialog
}

/**
 * Save first and full size: it is the page's main action. Import and the page's less used
 * doors (renaming the open folder, video templates, the background image) sit in menus so the
 * row never wraps to a second line on a phone.
 */
@Composable
internal fun PresetsToolbar(
    openFolder: String?,
    onSave: () -> Unit,
    onPaste: () -> Unit,
    onOpenFile: () -> Unit,
    onRenameFolder: () -> Unit,
    onTemplates: () -> Unit,
    onBackground: () -> Unit,
) {
    var importOpen by remember { mutableStateOf(false) }
    var moreOpen by remember { mutableStateOf(false) }
    Row(
        // The ⋮ is a 48 dp target whose glyph sits 12 dp in, so the row ends nearer the edge than it starts.
        Modifier.fillMaxWidth().padding(start = ScreenMargin, end = 6.dp, top = GeodeSpacing.S),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
    ) {
        Button(
            onClick = onSave,
            modifier = Modifier.weight(1f).heightIn(min = GeodeSpacing.TouchTarget),
            shape = RectangleShape,
            // The ground's own ink: the accent is already kept readable on it.
            colors = ButtonDefaults.buttonColors(contentColor = MaterialTheme.colorScheme.background),
            contentPadding = PaddingValues(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.S),
        ) {
            LineIconArt(LineIcon.BOOKMARK, null, Modifier.size(18.dp))
            Spacer(Modifier.size(GeodeSpacing.S))
            // One line on a 360 dp phone; at a large font it wraps rather than cut (#866).
            Text(stringResource(R.string.presets_save_as))
        }
        Box {
            FilledTonalButton(
                onClick = { importOpen = true },
                modifier = Modifier.heightIn(min = GeodeSpacing.TouchTarget),
                shape = RectangleShape,
                colors =
                    ButtonDefaults.filledTonalButtonColors(
                        containerColor = MaterialTheme.colorScheme.surfaceContainer,
                        contentColor = MaterialTheme.colorScheme.onBackground,
                    ),
                contentPadding = PaddingValues(horizontal = GeodeSpacing.L),
            ) { Text(stringResource(R.string.presets_import), maxLines = 1) }
            DropdownMenu(expanded = importOpen, onDismissRequest = { importOpen = false }) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.presets_import_paste)) },
                    onClick = {
                        importOpen = false
                        onPaste()
                    },
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.presets_import_file)) },
                    onClick = {
                        importOpen = false
                        onOpenFile()
                    },
                )
            }
        }
        Box {
            LineIconButton(LineIcon.MORE, stringResource(R.string.presets_more_options), { moreOpen = true })
            DropdownMenu(expanded = moreOpen, onDismissRequest = { moreOpen = false }) {
                if (openFolder != null) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.presets_rename_this_folder)) },
                        onClick = {
                            moreOpen = false
                            onRenameFolder()
                        },
                    )
                }
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.template_entry_point)) },
                    onClick = {
                        moreOpen = false
                        onTemplates()
                    },
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.background_entry_point)) },
                    onClick = {
                        moreOpen = false
                        onBackground()
                    },
                )
            }
        }
    }
}

/**
 * The shelves as one strip, then "Folders": folders are the user's and unbounded, so they live in its menu (a check on
 * the open one, "New folder" last) instead of widening the strip. The last cell names the open folder while one shows.
 */
@Composable
private fun PresetFilterRow(
    filters: List<PresetFilter>,
    selected: PresetFilter,
    onSelect: (PresetFilter) -> Unit,
    onRenameFolder: (String) -> Unit,
    onNewFolder: () -> Unit,
) {
    val shelves = filters.filterNot { it is PresetFilter.Folder }
    val open = (selected as? PresetFilter.Folder)?.name
    var foldersOpen by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth().padding(top = GeodeSpacing.S)) {
        ChoiceStrip(
            labels = shelves.map { filterLabel(it) } + (open ?: stringResource(R.string.presets_folders)),
            selected = if (open != null) shelves.size else shelves.indexOf(selected),
            onSelect = { i -> if (i < shelves.size) onSelect(shelves[i]) else foldersOpen = true },
        )
        Box(Modifier.align(Alignment.BottomEnd).padding(end = ScreenMargin)) {
            FolderMenu(
                expanded = foldersOpen,
                folders = filters.filterIsInstance<PresetFilter.Folder>(),
                open = open,
                onDismiss = { foldersOpen = false },
                onSelect = onSelect,
                onRenameFolder = onRenameFolder,
                onNewFolder = onNewFolder,
            )
        }
    }
}

@Composable
private fun FolderMenu(
    expanded: Boolean,
    folders: List<PresetFilter.Folder>,
    open: String?,
    onDismiss: () -> Unit,
    onSelect: (PresetFilter) -> Unit,
    onRenameFolder: (String) -> Unit,
    onNewFolder: () -> Unit,
) {
    val renameFolder = stringResource(R.string.presets_rename_folder)
    DropdownMenu(expanded = expanded, onDismissRequest = onDismiss) {
        folders.forEach { f ->
            DropdownMenuItem(
                text = { Text(f.name, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                leadingIcon = {
                    Icon(if (f.name == open) Icons.Filled.Check else Icons.Filled.Folder, contentDescription = null)
                },
                onClick = {
                    onDismiss()
                    onSelect(f)
                },
                modifier =
                    Modifier.semantics {
                        selected = f.name == open
                        customActions =
                            listOf(
                                CustomAccessibilityAction(renameFolder) {
                                    onDismiss()
                                    onRenameFolder(f.name)
                                    true
                                },
                            )
                    },
            )
        }
        DropdownMenuItem(
            text = { Text(stringResource(R.string.presets_new_folder)) },
            leadingIcon = { Icon(Icons.Filled.CreateNewFolder, contentDescription = null) },
            onClick = {
                onDismiss()
                onNewFolder()
            },
        )
    }
}

/** What [filter]'s page says round its presets. "Mine" and a folder are not about the style on screen, so say nothing of it. */
@Composable
private fun sectionTexts(
    filter: PresetFilter,
    sceneId: String,
): PresetSectionTexts {
    val style = remember(sceneId) { sceneDisplayLabel(sceneId) }
    val aboutStyle = filter == PresetFilter.All || filter == PresetFilter.ThisStyle || filter == PresetFilter.BuiltIn
    return PresetSectionTexts(
        forStyle = stringResource(R.string.presets_for_style, style),
        noneForStyle = if (aboutStyle) stringResource(R.string.presets_none_for_style, style) else null,
        mineHeading = aboutStyle,
    )
}

@Composable
private fun EmptyPresets(filter: PresetFilter) {
    val text =
        when (filter) {
            PresetFilter.All, PresetFilter.Mine ->
                stringResource(R.string.presets_empty_mine)
            PresetFilter.ThisStyle -> stringResource(R.string.presets_empty_style)
            PresetFilter.BuiltIn -> stringResource(R.string.presets_empty_built_in)
            is PresetFilter.Folder -> stringResource(R.string.presets_empty_folder)
        }
    Box(Modifier.fillMaxSize().padding(GeodeSpacing.XL), contentAlignment = Alignment.Center) {
        Text(text, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

private fun filterKeyOf(filter: PresetFilter): String =
    when (filter) {
        PresetFilter.All -> FILTER_ALL
        PresetFilter.ThisStyle -> "style"
        PresetFilter.Mine -> "mine"
        PresetFilter.BuiltIn -> "builtin"
        is PresetFilter.Folder -> "folder:${filter.name}"
    }

@Composable
private fun filterLabel(filter: PresetFilter): String =
    when (filter) {
        PresetFilter.All -> stringResource(R.string.presets_filter_all)
        PresetFilter.ThisStyle -> stringResource(R.string.presets_filter_style)
        PresetFilter.Mine -> stringResource(R.string.presets_filter_mine)
        PresetFilter.BuiltIn -> stringResource(R.string.presets_filter_built_in)
        is PresetFilter.Folder -> filter.name
    }

private const val FILTER_ALL = "all"
