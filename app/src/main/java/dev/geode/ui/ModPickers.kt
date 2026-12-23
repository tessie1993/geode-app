package dev.geode.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.engine.bridge.ModulationNative
import dev.geode.ui.theme.GeodeSpacing

internal val MOD_PICKER_HEIGHT = 400.dp

/** One choice in a picker dialog, a full-width row at least a touch target tall. */
@Composable
internal fun PickerItem(
    label: String,
    selected: Boolean,
    enabled: Boolean = true,
    note: String? = null,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = GeodeSpacing.TouchTarget)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics(mergeDescendants = true) { this.selected = selected },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).padding(start = GeodeSpacing.S)) {
            Text(
                label,
                style = MaterialTheme.typography.bodyLarge,
                color = if (enabled) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (note != null) {
                Text(note, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        if (selected) Icon(Icons.Filled.Check, contentDescription = null, tint = accentTextColor())
    }
}

@Composable
private fun PickerHeader(title: String) {
    Text(
        title,
        modifier = Modifier.padding(top = GeodeSpacing.S, start = GeodeSpacing.S).semantics { heading() },
        style = MaterialTheme.typography.labelLarge,
        color = accentTextColor(),
    )
}

/** "Name   value ▾", opening a picker dialog. */
@Composable
internal fun PickRow(
    name: String,
    value: String,
    onClick: () -> Unit,
) {
    val label = stringResource(R.string.customize_a11y_choose, name)
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = GeodeSpacing.TouchTarget)
            .clickable(role = Role.DropdownList, onClickLabel = label, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, style = MaterialTheme.typography.bodyMedium)
        Text(
            value,
            modifier = Modifier.weight(1f).padding(start = GeodeSpacing.M),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.End,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Icon(Icons.Filled.ArrowDropDown, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** Which sources a [SourcePickerDialog] offers besides the sounds. */
internal enum class SourceChoices {
    /** A row's source: LFOs, envelopes, sounds. */
    SOURCE,

    /** A row's aux: None, then the same. */
    AUX,

    /** A trigger: sounds only. */
    TRIGGER,

    /** A trigger that may be None. */
    OPTIONAL_TRIGGER,

    /** A level to hold on: None, then the sounds that are not single events. */
    LEVEL,
}

/**
 * Picks a source. [selected] and [onPick] speak row source codes ([ModSourceRef.code]) for [SourceChoices.SOURCE]
 * and [SourceChoices.AUX], else bare `react` ordinals with -1 for None.
 */
@Composable
internal fun SourcePickerDialog(
    title: String,
    choices: SourceChoices,
    selected: Int,
    onPick: (Int) -> Unit,
    onDismiss: () -> Unit,
) {
    val rowCodes = choices == SourceChoices.SOURCE || choices == SourceChoices.AUX
    val noneCode =
        when (choices) {
            SourceChoices.AUX -> ModSourceRef.None.code
            SourceChoices.OPTIONAL_TRIGGER, SourceChoices.LEVEL -> NO_SOUND
            else -> null
        }
    val sounds = ModCatalog.words("react").filter { choices != SourceChoices.LEVEL || it.more.getOrNull(1) != "1" }
    val groups = ModCatalog.words("group")
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            LazyColumn(Modifier.heightIn(max = MOD_PICKER_HEIGHT)) {
                if (noneCode != null) {
                    item { PickerItem(stringResource(R.string.modulation_none), selected == noneCode) { onPick(noneCode) } }
                }
                if (rowCodes) {
                    item { PickerHeader(stringResource(R.string.modulation_tab_lfos)) }
                    items(ModulationNative.MATRIX_LFOS) { i ->
                        val code = ModSourceRef.Lfo(i).code
                        PickerItem(modSourceName(code), selected == code) { onPick(code) }
                    }
                    item { PickerHeader(stringResource(R.string.modulation_tab_envelopes)) }
                    items(ModulationNative.MATRIX_ENVS) { i ->
                        val code = ModSourceRef.Env(i).code
                        PickerItem(modSourceName(code), selected == code) { onPick(code) }
                    }
                }
                groups.forEach { group ->
                    val inGroup = sounds.filter { it.more.firstOrNull() == group.name }
                    if (inGroup.isNotEmpty()) {
                        item { PickerHeader(group.label) }
                        items(inGroup.size) { i ->
                            val sound = inGroup[i]
                            val code = if (rowCodes) ModSourceRef.Sound(sound.ordinal).code else sound.ordinal
                            PickerItem(sound.label, selected == code) { onPick(code) }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}

/** A bare `react` ordinal for no sound. */
internal const val NO_SOUND = -1

/** Picks what a row moves: every target, searchable, under its Customize category, those off this style marked. */
@Composable
internal fun TargetPickerDialog(
    selected: Int,
    onPick: (Int) -> Unit,
    onDismiss: () -> Unit,
) {
    val sceneId = LocalSceneId.current
    var query by rememberSaveable { mutableStateOf("") }
    val offered = remember(sceneId) { ModulationNative.modMatrixDests(sceneId).toSet() }
    val general =
        remember {
            ModCatalog.words("target").filter { it.ordinal != 0 && it.label.isNotBlank() && it.ordinal !in DEAD_TARGETS }
        }
    val targets = general.map { it.copy(label = targetName(sceneId, it.name, it.label)) }
    val other = stringResource(R.string.modulation_group_other)
    val groups =
        remember(targets, other) {
            val categoryOf =
                buildMap {
                    CustomizeMapTable.sections.forEach { section ->
                        section.controls.forEach { put(it, section.category.title) }
                    }
                }
            groupTargets(targets, categoryOf, CustomizeCategory.entries.map { it.title }, other)
        }
    val shown =
        groups
            .map { (title, words) -> title to words.filter { it.matches(query) } }
            .filter { it.second.isNotEmpty() }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.modulation_pick_target)) },
        text = {
            Column {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    modifier = Modifier.fillMaxWidth(),
                    singleLine = true,
                    label = { Text(stringResource(R.string.modulation_search_targets)) },
                )
                LazyColumn(Modifier.heightIn(max = MOD_PICKER_HEIGHT)) {
                    shown.forEach { (title, words) ->
                        item(key = "group:$title") { PickerHeader(title) }
                        items(words.size, key = { words[it].ordinal }) { i ->
                            val word = words[i]
                            PickerItem(
                                label = word.label,
                                selected = word.ordinal == selected,
                                note = if (word.ordinal in offered) null else stringResource(R.string.modulation_no_reach),
                            ) { onPick(word.ordinal) }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}

/** A search finds a target by the words it reads as and by its control's key, as Customize's own search does. */
private fun ModWord.matches(query: String): Boolean =
    CustomizeNative.customizeMatches(query, label) || CustomizeNative.customizeMatches(query, control)
