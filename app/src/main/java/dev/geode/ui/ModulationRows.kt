package dev.geode.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import dev.geode.R
import dev.geode.engine.bridge.ModulationNative
import dev.geode.ui.theme.GeodeSpacing

/** The assignments: which source moves what, and how far. */
@Composable
internal fun AssignmentList(
    matrix: String,
    screen: ModScreenState,
    visuals: VisualsViewModel,
    modifier: Modifier = Modifier,
) {
    val sceneId = LocalSceneId.current
    val rows = remember(matrix, sceneId) { matrixRows(matrix, sceneId) }
    val list = rememberLazyListState()
    // A row opened from a slider is brought into view.
    LaunchedEffect(Unit) {
        if (screen.row in rows.indices) list.scrollToItem(screen.row)
    }
    LazyColumn(
        state = list,
        modifier = modifier,
        contentPadding = PaddingValues(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.S),
    ) {
        // Keyed by place: native names a row by its index, and removing one moves the rows after it up.
        items(rows.size) { i ->
            AssignmentRow(
                number = i + 1,
                row = rows[i],
                open = screen.row == i,
                onOpen = { screen.row = if (screen.row == i) ModScreenState.NO_ROW else i },
                onSet = { field, value -> visuals.editMatrix(ModulationNative.MATRIX_EDIT_ROUTE_SET, i, field, value) },
                onRemove = {
                    screen.row = ModScreenState.NO_ROW
                    visuals.editMatrix(ModulationNative.MATRIX_EDIT_ROUTE_REMOVE, i, 0, 0f)
                },
            )
            HorizontalDivider()
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S)) {
                if (rows.isEmpty()) {
                    Text(stringResource(R.string.modulation_empty), style = MaterialTheme.typography.bodyMedium)
                }
                Text(
                    stringResource(R.string.modulation_rows_used, rows.size, ModulationNative.MATRIX_ROWS),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                FilledTonalButton(
                    enabled = rows.size < ModulationNative.MATRIX_ROWS,
                    onClick = {
                        visuals.editMatrix(ModulationNative.MATRIX_EDIT_ROUTE_ADD, 0, 0, ModSourceRef.Lfo(0).code.toFloat())
                        screen.row = rows.size
                    },
                ) { Text(stringResource(R.string.modulation_add_assignment)) }
            }
        }
    }
}

private enum class RowPick { SOURCE, TARGET, AUX }

@Composable
private fun AssignmentRow(
    number: Int,
    row: MatrixRow,
    open: Boolean,
    onOpen: () -> Unit,
    onSet: (field: Int, value: Float) -> Unit,
    onRemove: () -> Unit,
) {
    var picking by remember { mutableStateOf<RowPick?>(null) }
    val source = modSourceName(row.source)
    val word = ModCatalog.words("target").firstOrNull { it.ordinal == row.dest }
    val named = targetName(LocalSceneId.current, word?.name.orEmpty(), ModCatalog.label("target", row.dest))
    val target = named.takeIf { row.dest != 0 } ?: stringResource(R.string.modulation_choose_target)
    val title = stringResource(R.string.modulation_route_title, source, target)
    val amount = percentText(row.amount)
    val note =
        if (row.dest != 0 && !row.reaches) {
            stringResource(R.string.modulation_route_no_reach, amount)
        } else {
            amount
        }
    val switchLabel = stringResource(R.string.modulation_a11y_route_on, number)
    val openState = stringResource(if (open) R.string.customize_card_expanded else R.string.customize_card_collapsed)
    Column(Modifier.fillMaxWidth().padding(vertical = GeodeSpacing.XS)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(
                Modifier
                    .weight(1f)
                    .heightIn(min = GeodeSpacing.TouchTarget)
                    .clickable(role = Role.Button, onClick = onOpen)
                    .semantics(mergeDescendants = true) { stateDescription = openState },
                verticalArrangement = Arrangement.Center,
            ) {
                Text(title, style = MaterialTheme.typography.bodyLarge)
                Text(note, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Switch(
                checked = row.on,
                onCheckedChange = { onSet(ModulationNative.MATRIX_ROW_ON, if (it) 1f else 0f) },
                modifier = Modifier.semantics { contentDescription = switchLabel },
            )
        }
        if (open) {
            PickRow(stringResource(R.string.modulation_source), source) { picking = RowPick.SOURCE }
            PickRow(stringResource(R.string.modulation_target), target) { picking = RowPick.TARGET }
            if (ModCatalog.words("target").firstOrNull { it.ordinal == row.dest }?.name == MACRO_TARGET) {
                MacroKnobRow(row.knob) { onSet(ModulationNative.MATRIX_ROW_KNOB, it.toFloat()) }
            }
            ModSlider(
                name = stringResource(R.string.modulation_amount),
                value = row.amount,
                range = ModCatalog.range("matrix.amount"),
                default = ModCatalog.default("matrix.amount"),
                text = amount,
            ) { onSet(ModulationNative.MATRIX_ROW_AMOUNT, it) }
            ModSwitchRow(stringResource(R.string.modulation_bipolar), row.bipolar) {
                onSet(ModulationNative.MATRIX_ROW_BIPOLAR, if (it) 1f else 0f)
            }
            ModWordRow(stringResource(R.string.modulation_curve), "curve", row.curve) {
                onSet(ModulationNative.MATRIX_ROW_CURVE, it.toFloat())
            }
            PickRow(stringResource(R.string.modulation_aux), modSourceName(row.aux)) { picking = RowPick.AUX }
            if (row.aux != ModSourceRef.None.code) {
                ModSwitchRow(stringResource(R.string.modulation_aux_invert), row.auxInvert) {
                    onSet(ModulationNative.MATRIX_ROW_AUX_INVERT, if (it) 1f else 0f)
                }
            }
            TextButton(onClick = onRemove) { Text(stringResource(R.string.modulation_delete_assignment)) }
        }
    }
    when (val which = picking) {
        null -> Unit
        RowPick.TARGET ->
            TargetPickerDialog(
                selected = row.dest,
                onPick = {
                    onSet(ModulationNative.MATRIX_ROW_DEST, it.toFloat())
                    picking = null
                },
                onDismiss = { picking = null },
            )
        else -> {
            val isSource = which == RowPick.SOURCE
            SourcePickerDialog(
                title = stringResource(if (isSource) R.string.modulation_source else R.string.modulation_aux),
                choices = if (isSource) SourceChoices.SOURCE else SourceChoices.AUX,
                selected = if (isSource) row.source else row.aux,
                onPick = {
                    onSet(if (isSource) ModulationNative.MATRIX_ROW_SOURCE else ModulationNative.MATRIX_ROW_AUX, it.toFloat())
                    picking = null
                },
                onDismiss = { picking = null },
            )
        }
    }
}

/** The saved name of the Macro knob target, which also needs a knob picked. */
private const val MACRO_TARGET = "MACRO"
