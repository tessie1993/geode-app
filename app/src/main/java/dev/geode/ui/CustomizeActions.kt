package dev.geode.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Redo
import androidx.compose.material.icons.filled.UnfoldLess
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.Preset
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.geodeContainer
import dev.geode.model.GestureTip
import dev.geode.model.SceneParams
import dev.geode.model.TourSpot
import dev.geode.stage.StageView
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LocalUiSounds
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.UiSound
import dev.geode.ui.theme.litPanel
import dev.geode.ui.theme.performStoneHaptic
import dev.geode.ui.tour.LocalTourNudge
import dev.geode.ui.tour.tourTarget
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map

/*
 * What Customize does to a whole tab or to all of them, apart from its controls: the row under a tab's first controls,
 * the heading's lines for it, and what the visual's band says about the look.
 */

/**
 * Under a tab's first controls: shuffle the tab, save the look, and a menu with the tab's Reset, Copy from a preset and
 * Keep. It sits there, not above the tabs, so it reads as this tab's and the controls come first. [canShuffle] is
 * native's: a tab with nothing to roll has no shuffle, never a dead button. Wraps when the font is large.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun CustomizeActions(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    category: CustomizeCategory,
    canShuffle: Boolean,
    proLock: ProLock,
) {
    var saving by remember { mutableStateOf(false) }
    val shuffle = rememberShuffleTab(viewModel, category, proLock)
    FlowRow(
        Modifier.padding(vertical = GeodeSpacing.M).tourTarget(TourSpot.CUSTOMIZE_RANDOMIZE),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
        verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
    ) {
        if (canShuffle) CellButton(LineIcon.DICE, shuffleLabel(category), shuffle)
        // One piece, so a large font never drops the ⋮ alone onto a line of its own.
        Row(verticalAlignment = Alignment.CenterVertically) {
            CellButton(
                LineIcon.BOOKMARK,
                stringResource(R.string.customize_save_as_preset),
                { saving = true },
                Modifier.weight(1f, fill = false),
            )
            TabMenu(viewModel, category, proLock)
        }
    }
    if (saving) SaveLookDialog(viewModel, visualizerView) { saving = false }
}

@Composable
private fun shuffleLabel(category: CustomizeCategory): String =
    if (category == CustomizeCategory.QUICK_KNOBS) {
        stringResource(R.string.macro_randomize_turns)
    } else {
        stringResource(R.string.customize_shuffle_tab, category.title.replaceFirstChar { it.lowercase() })
    }

/**
 * New settings for one tab. Without Pro a tab rolls its free Basics, and offers Pro where it has none to roll; the
 * knobs are free. Native decides what each one moves. A roll of controls is taken back by the heading's undo; the
 * knobs' turns are not part of that history, so theirs comes with the note.
 */
@Composable
private fun rememberShuffleTab(
    viewModel: PlayerViewModel,
    category: CustomizeCategory,
    proLock: ProLock,
): () -> Unit {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val context = LocalContext.current
    val nudge = LocalTourNudge.current
    return remember(viewModel, visualsViewModel, category, proLock, nudge, context) {
        {
            nudge(GestureTip.SWIRL_RANDOMIZE)
            if (category == CustomizeCategory.QUICK_KNOBS) {
                shuffleKnobs(context, context.geodeContainer.macros, viewModel.vizState.value.sceneId)
            } else {
                val rolled = visualsViewModel.randomizeParams(category, basicsOnly = !proLock.unlocked)
                if (!rolled && !proLock.unlocked) proLock.onLocked()
            }
        }
    }
}

/** A small raised button beside others: an icon in the accent and its words. */
@Composable
private fun CellButton(
    icon: LineIcon,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val view = LocalView.current
    Row(
        modifier
            .litPanel(MaterialTheme.shapes.medium)
            .clickable(role = Role.Button) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            }.heightIn(min = GeodeSpacing.TouchTarget)
            .padding(horizontal = GeodeSpacing.M),
        // Close together, so both buttons and the ⋮ share one line on a 390 dp phone.
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.XS),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LineIconArt(icon, null, Modifier.size(20.dp), tint = accentTextColor())
        Text(label, style = MaterialTheme.typography.labelLarge, color = cs.onBackground)
    }
}

/** This tab's ⋮: Reset, and for a tab of controls Copy from a preset and Keep. */
@Composable
private fun TabMenu(
    viewModel: PlayerViewModel,
    category: CustomizeCategory,
    proLock: ProLock,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val context = LocalContext.current
    val onKnobs = category == CustomizeCategory.QUICK_KNOBS
    var open by remember { mutableStateOf(false) }
    var borrowing by remember { mutableStateOf(false) }
    Box {
        LineIconButton(LineIcon.MORE, stringResource(R.string.customize_a11y_more_for, category.title), { open = true })
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            DropdownMenuItem(
                text = { Text(stringResource(R.string.customize_reset_named, category.title)) },
                onClick = {
                    open = false
                    if (onKnobs) context.geodeContainer.macros.centreAll() else visualsViewModel.resetCustomizeCategory(category)
                },
            )
            if (!onKnobs) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.customize_take_from_preset, category.title)) },
                    onClick = {
                        open = false
                        if (proLock.unlocked) borrowing = true else proLock.onLocked()
                    },
                )
                // The engine expands the marker to the category's controls (core/viz/CustomizeMap).
                val (kept, toggleKeep) = LocalParamLocks.current
                val keepKey = "#${category.name}"
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.customize_keep_named, category.title)) },
                    trailingIcon = { Checkbox(checked = keepKey in kept, onCheckedChange = null) },
                    onClick = {
                        open = false
                        toggleKeep(keepKey)
                    },
                )
            }
        }
    }
    if (borrowing) {
        BorrowCategoryDialog(
            category = category,
            viewModel = viewModel,
            onPick = { from ->
                borrowing = false
                visualsViewModel.borrowCustomizeCategory(category, from)
            },
            onDismiss = { borrowing = false },
        )
    }
}

/**
 * ⋮ › Copy a category from a preset: one part of another look laid over this
 * one. Only the list is drawn here; which fields the category owns is native.
 */
@Composable
private fun BorrowCategoryDialog(
    category: CustomizeCategory,
    viewModel: PlayerViewModel,
    onPick: (Preset) -> Unit,
    onDismiss: () -> Unit,
) {
    val presets by remember(viewModel) {
        viewModel.vizState.map { it.presets }.distinctUntilChanged()
    }.collectAsStateWithLifecycle(remember(viewModel) { viewModel.vizState.value.presets })
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.customize_take_from, category.title)) },
        text = {
            if (presets.isEmpty()) {
                Text(stringResource(R.string.customize_take_none))
            } else {
                LazyColumn(Modifier.heightIn(max = BORROW_LIST_MAX_HEIGHT)) {
                    items(presets) { preset ->
                        DropdownMenuItem(text = { Text(presetLineLabel(preset.name, preset.sceneId)) }, onClick = { onPick(preset) })
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}

/**
 * The heading's lines while Customize is on: what acts on every tab at once, the tips, and this tab's groups. Composed
 * only while the menu is open, so its counts are read then. [pick] closes the menu and runs the line.
 */
@Composable
internal fun CustomizeMenuLines(
    viewModel: PlayerViewModel,
    state: CustomizeState,
    sceneId: String,
    pick: (() -> Unit) -> Unit,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val history by visualsViewModel.paramHistory.collectAsStateWithLifecycle()
    val changed by rememberChangedCount(viewModel)
    val proLock = rememberCustomizeLock()
    val nudge = LocalTourNudge.current
    MenuLine(Icons.AutoMirrored.Filled.Redo, stringResource(R.string.action_redo), enabled = history.canRedo) {
        pick(visualsViewModel::redoParams)
    }
    MenuLine(LineIcon.DICE.vector, stringResource(R.string.customize_a11y_randomize_all)) {
        pick {
            nudge(GestureTip.SWIRL_RANDOMIZE)
            val rolled = visualsViewModel.randomizeParams(null, basicsOnly = !proLock.unlocked)
            if (!rolled && !proLock.unlocked) proLock.onLocked()
        }
    }
    val reset =
        if (changed == 0) {
            stringResource(R.string.customize_reset_everything)
        } else {
            stringResource(R.string.customize_reset_everything_changed, changed)
        }
    MenuLine(null, reset, enabled = changed > 0) { pick { state.confirmingReset = true } }
    GroupLines(sceneId, pick)
    MenuLine(LineIcon.CHECK.vector.takeIf { state.showTips }, stringResource(R.string.customize_show_tips), on = state.showTips) {
        pick { state.showTips = !state.showTips }
    }
    HorizontalDivider()
}

/** Expand all and Collapse all, for the groups of the tab on screen. */
@Composable
private fun GroupLines(
    sceneId: String,
    pick: (() -> Unit) -> Unit,
) {
    val context = LocalContext.current
    val groups = remember { context.geodeContainer.customizeGroups }
    val remembered by groups.groups.collectAsStateWithLifecycle()
    val offer = rememberCustomizeOffer(sceneId)
    val tab = offer.tab(remembered.tab)
    val folds = offer.foldsOf(tab)
    MenuLine(
        Icons.Filled.UnfoldMore,
        stringResource(R.string.customize_expand_all),
        enabled = folds.any { it.path !in remembered.open },
    ) { pick { folds.forEach { groups.expand(it.path) } } }
    MenuLine(
        Icons.Filled.UnfoldLess,
        stringResource(R.string.customize_collapse_all),
        enabled = folds.any { it.path in remembered.open },
    ) { pick { groups.collapseAll(tab.name) } }
}

/** The question before Reset everything, which says how much it puts back. */
@Composable
internal fun ResetEverythingDialog(
    viewModel: PlayerViewModel,
    onDismiss: () -> Unit,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val changed by rememberChangedCount(viewModel)
    val sounds = LocalUiSounds.current
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.customize_reset_everything_title)) },
        text = { Text(stringResource(R.string.customize_reset_everything_text, changed)) },
        // Dialog actions are text buttons (M3); the confirm keeps the old button's confirm sound.
        confirmButton = {
            TextButton(onClick = {
                sounds.play(UiSound.CONFIRM)
                visualsViewModel.resetAllCustomize()
                onDismiss()
            }) { Text(stringResource(R.string.action_reset)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}

/**
 * Under the style's name on the band while Customize is on: how much of the look is the user's, since controls and
 * knobs follow them to every style. With nothing changed it says what the band says elsewhere.
 */
@Composable
internal fun ChangesOnBand(viewModel: PlayerViewModel) {
    val controls by rememberChangedCount(viewModel)
    val context = LocalContext.current
    val bank =
        context.geodeContainer.macros.state
            .collectAsStateWithLifecycle()
    val turned by remember(bank) { derivedStateOf { turnedKnobs(bank.value) } }
    val changes = controls + turned
    BandLine(
        if (changes ==
            0
        ) {
            stringResource(R.string.looks_on_now)
        } else {
            pluralStringResource(R.plurals.customize_changes_everywhere, changes, changes)
        },
    )
}

/** How many controls are off their defaults; counted off the main thread, since every step of a drag asks again. */
@Composable
private fun rememberChangedCount(viewModel: PlayerViewModel): State<Int> =
    remember(viewModel) {
        viewModel.vizState
            .map { changedCount(it.params) }
            .distinctUntilChanged()
            .flowOn(Dispatchers.Default)
    }.collectAsStateWithLifecycle(remember(viewModel) { changedCount(viewModel.vizState.value.params) })

private fun changedCount(params: SceneParams): Int = CustomizeNative.customizeChangedCount(params.frame())

private val BORROW_LIST_MAX_HEIGHT = 360.dp
