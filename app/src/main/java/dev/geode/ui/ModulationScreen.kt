package dev.geode.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.Undo
import androidx.compose.material.icons.filled.Waves
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PrimaryTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.engine.bridge.ModulationNative
import dev.geode.ui.theme.GeodeSpacing

/** Customize's way into the modulation screens: how many assignments there are, and the ♛ without Pro. */
@Composable
internal fun ModulationEntry(
    screen: ModScreenState,
    proLock: ProLock,
) {
    val visuals: VisualsViewModel = geodeViewModel()
    val matrix by visuals.matrix.collectAsStateWithLifecycle()
    val count = remember(matrix) { ModulationNative.modMatrixRowCount(matrix) }
    val allowed = proLock.allows(MOD_PRO_KEY)
    val unlockLabel = stringResource(R.string.customize_a11y_unlock_pro)
    val openLabel = stringResource(R.string.modulation_a11y_open)
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = GeodeSpacing.TouchTarget)
            .clickable(role = Role.Button, onClickLabel = if (allowed) openLabel else unlockLabel) {
                if (allowed) screen.show() else proLock.onLocked()
            }.semantics(mergeDescendants = true) {}
            .padding(horizontal = GeodeSpacing.M),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.Waves, contentDescription = null, tint = accentTextColor())
        Text(
            stringResource(R.string.modulation_title),
            modifier = Modifier.padding(start = GeodeSpacing.S),
            style = MaterialTheme.typography.titleSmall,
        )
        if (!allowed) ProCrown()
        Text(
            if (count == 0) {
                stringResource(R.string.modulation_entry_none)
            } else {
                pluralStringResource(R.plurals.modulation_entry_count, count, count)
            },
            modifier = Modifier.weight(1f).padding(start = GeodeSpacing.M),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
        )
        Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

/**
 * The modulation screens, in the Customize panel's place so the visual stays in view: the LFOs, the envelopes and
 * the assignments (core/viz/modulation/ModMatrix).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ModulationScreen(
    screen: ModScreenState,
    modifier: Modifier = Modifier,
) {
    val visuals: VisualsViewModel = geodeViewModel()
    val matrix by visuals.matrix.collectAsStateWithLifecycle()
    val dismiss = rememberPredictiveDismiss(onDismiss = screen::close)
    val live = rememberModLive()
    val tab = ModTab.entries.getOrElse(screen.tab) { ModTab.LFOS }
    Column(modifier.fillMaxSize().dismissTransform(dismiss)) {
        ScreenHeader(visuals, screen)
        PrimaryTabRow(selectedTabIndex = tab.ordinal) {
            ModTab.entries.forEach { each ->
                Tab(
                    selected = each == tab,
                    onClick = { screen.tab = each.ordinal },
                    text = {
                        Text(
                            stringResource(
                                when (each) {
                                    ModTab.LFOS -> R.string.modulation_tab_lfos
                                    ModTab.ENVELOPES -> R.string.modulation_tab_envelopes
                                    ModTab.ASSIGNMENTS -> R.string.modulation_tab_assignments
                                },
                            ),
                            maxLines = 1,
                        )
                    },
                )
            }
        }
        if (tab == ModTab.ASSIGNMENTS) {
            AssignmentList(matrix, screen, visuals, Modifier.weight(1f).fillMaxWidth())
        } else {
            val lfos = tab == ModTab.LFOS
            val index =
                if (lfos) {
                    screen.lfo.coerceIn(0, ModulationNative.MATRIX_LFOS - 1)
                } else {
                    screen.env.coerceIn(0, ModulationNative.MATRIX_ENVS - 1)
                }
            SlotChips(matrix, lfos, index) { if (lfos) screen.lfo = it else screen.env = it }
            Column(
                Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.S),
            ) {
                if (lfos) {
                    LfoEditor(matrix, index, live, visuals)
                } else {
                    EnvelopeEditor(matrix, index, live, visuals)
                }
                AssignButton(if (lfos) ModSourceRef.Lfo(index).code else ModSourceRef.Env(index).code, matrix, visuals, screen)
            }
        }
    }
}

@Composable
private fun ScreenHeader(
    visuals: VisualsViewModel,
    screen: ModScreenState,
) {
    val history by visuals.paramHistory.collectAsStateWithLifecycle()
    var clearing by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().heightIn(min = GeodeSpacing.TouchTarget), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = screen::close) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.modulation_a11y_back))
        }
        Text(
            stringResource(R.string.modulation_title),
            modifier = Modifier.weight(1f).semantics { heading() },
            style = MaterialTheme.typography.titleMedium,
        )
        IconButton(onClick = visuals::undoParams, enabled = history.canUndo) {
            Icon(Icons.AutoMirrored.Filled.Undo, contentDescription = stringResource(R.string.customize_a11y_undo))
        }
        TextButton(onClick = { clearing = true }) { Text(stringResource(R.string.modulation_clear)) }
    }
    if (clearing) {
        AlertDialog(
            onDismissRequest = { clearing = false },
            title = { Text(stringResource(R.string.modulation_clear_title)) },
            text = { Text(stringResource(R.string.modulation_clear_text)) },
            confirmButton = {
                TextButton(onClick = {
                    visuals.editMatrix(ModulationNative.MATRIX_EDIT_CLEAR, 0, 0, 0f)
                    screen.row = ModScreenState.NO_ROW
                    clearing = false
                }) { Text(stringResource(R.string.modulation_clear)) }
            },
            dismissButton = { TextButton(onClick = { clearing = false }) { Text(stringResource(R.string.action_cancel)) } },
        )
    }
}

/** LFO 1..6 or Envelope 1..4, each with how many assignments read it. */
@Composable
private fun SlotChips(
    matrix: String,
    lfos: Boolean,
    selected: Int,
    onSelect: (Int) -> Unit,
) {
    val sceneId = LocalSceneId.current
    val rows = remember(matrix, sceneId) { matrixRows(matrix, sceneId) }
    FlowRow(
        Modifier.fillMaxWidth().padding(horizontal = GeodeSpacing.M),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
    ) {
        repeat(if (lfos) ModulationNative.MATRIX_LFOS else ModulationNative.MATRIX_ENVS) { i ->
            val code = if (lfos) ModSourceRef.Lfo(i).code else ModSourceRef.Env(i).code
            val used = rows.count { it.on && it.dest != 0 && (it.source == code || it.aux == code) }
            val name = modSourceName(code)
            FilterChip(
                selected = i == selected,
                onClick = { onSelect(i) },
                label = { Text(if (used == 0) name else stringResource(R.string.modulation_slot_used, name, used)) },
            )
        }
    }
}

/** Assigns the source on screen to a target picked from the full list. */
@Composable
private fun AssignButton(
    source: Int,
    matrix: String,
    visuals: VisualsViewModel,
    screen: ModScreenState,
) {
    var picking by remember { mutableStateOf(false) }
    val count = remember(matrix) { ModulationNative.modMatrixRowCount(matrix) }
    FilledTonalButton(onClick = { picking = true }, enabled = count < ModulationNative.MATRIX_ROWS) {
        Text(stringResource(R.string.modulation_assign, modSourceName(source)))
    }
    if (picking) {
        TargetPickerDialog(
            selected = 0,
            onPick = {
                picking = false
                visuals.editMatrix(ModulationNative.MATRIX_EDIT_ROUTE_ADD, 0, it, source.toFloat())
                screen.showRow(count)
            },
            onDismiss = { picking = false },
        )
    }
}
