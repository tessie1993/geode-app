package dev.geode.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Waves
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.engine.bridge.ModulationNative
import dev.geode.ui.theme.GeodeSpacing

/**
 * What a Customize slider needs to know about modulation: which destinations are moved and by what, which this
 * style offers, and how to assign a source. Null where no panel provides it, and then sliders show nothing of it.
 */
@Immutable
internal class ModLinks(
    val marks: Map<Int, List<Int>>,
    val offered: Set<Int>,
    val allowed: Boolean,
    val full: Boolean,
    val assign: (dest: Int, source: Int) -> Unit,
    val onLocked: () -> Unit,
)

internal val LocalModLinks = compositionLocalOf<ModLinks?> { null }

/** Provides [LocalModLinks] from the matrix as it stands on [sceneId]; assigning opens the row in [screen]. */
@Composable
internal fun ProvideModLinks(
    sceneId: String,
    proLock: ProLock,
    screen: ModScreenState,
    content: @Composable () -> Unit,
) {
    val visuals: VisualsViewModel = geodeViewModel()
    val matrix by visuals.matrix.collectAsStateWithLifecycle()
    val rows = remember(matrix, sceneId) { matrixRows(matrix, sceneId) }
    val offered = remember(sceneId) { ModulationNative.modMatrixDests(sceneId).toSet() }
    val allowed = proLock.allows(MOD_PRO_KEY)
    val marks = remember(rows) { modulatedBy(rows) }
    val links =
        remember(rows, marks, offered, allowed, proLock, screen, visuals) {
            ModLinks(
                marks = marks,
                offered = offered,
                allowed = allowed,
                full = rows.size >= ModulationNative.MATRIX_ROWS,
                assign = { dest, source ->
                    val there = rows.indexOfFirst { it.dest == dest && it.source == source }
                    if (there >= 0) {
                        screen.showRow(there)
                    } else if (rows.size < ModulationNative.MATRIX_ROWS) {
                        visuals.editMatrix(ModulationNative.MATRIX_EDIT_ROUTE_ADD, 0, dest, source.toFloat())
                        screen.showRow(rows.size)
                    }
                },
                onLocked = proLock.onLocked,
            )
        }
    CompositionLocalProvider(LocalModLinks provides links, content = content)
}

/** The words for a row's source code: "LFO 1", "Envelope 2", a sound's name, or None. */
@Composable
internal fun modSourceName(code: Int): String =
    when (val source = ModSourceRef.of(code)) {
        ModSourceRef.None -> stringResource(R.string.modulation_none)
        is ModSourceRef.Lfo -> stringResource(R.string.modulation_lfo_n, source.index + 1)
        is ModSourceRef.Env -> stringResource(R.string.modulation_env_n, source.index + 1)
        is ModSourceRef.Sound -> ModCatalog.label("react", source.ordinal)
    }

/** The mark beside a slider something modulates, naming what does. */
@Composable
internal fun ModMark(dest: Int?) {
    val sources = dest?.let { LocalModLinks.current?.marks?.get(it) } ?: return
    val names = sources.map { modSourceName(it) }.joinToString()
    Icon(
        Icons.Filled.Waves,
        contentDescription = stringResource(R.string.modulation_a11y_moved_by, names),
        modifier = Modifier.padding(start = GeodeSpacing.XS).size(14.dp),
        tint = accentTextColor(),
    )
}

/** Slider ⋮ › Move automatically: pick an LFO or an envelope to move [dest]. */
@Composable
internal fun ModulateDialog(
    name: String,
    dest: Int,
    links: ModLinks,
    onDismiss: () -> Unit,
) {
    val sources =
        List(ModulationNative.MATRIX_LFOS) { ModSourceRef.Lfo(it).code } +
            List(ModulationNative.MATRIX_ENVS) { ModSourceRef.Env(it).code }
    val moving = links.marks[dest].orEmpty()
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.modulation_modulate_title, name)) },
        text = {
            Column(Modifier.heightIn(max = MOD_PICKER_HEIGHT).verticalScroll(rememberScrollState())) {
                if (links.full) {
                    Text(stringResource(R.string.modulation_rows_full), style = MaterialTheme.typography.bodySmall)
                }
                sources.forEach { code ->
                    PickerItem(
                        label = modSourceName(code),
                        selected = code in moving,
                        enabled = !links.full || code in moving,
                    ) {
                        onDismiss()
                        links.assign(dest, code)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}
