package dev.geode.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.geodeContainer
import dev.geode.pro.FreeTier
import dev.geode.stage.StageView
import dev.geode.ui.theme.GeodeSpacing

/**
 * Looks › Customize: eleven categories by what their controls do (issue #333), drawn by
 * [CustomizeBrowser], with [CustomizeActions] under each tab's first controls.
 *
 * Everything about the controls is native (core/viz/CustomizeMap): which category and section
 * each sits in, which sections are Basics (always drawn, free) and which are Pro, which
 * categories and sections the style on screen has (Camera's framing only on 3D styles,
 * Style extras on Fluid and Cymatics), and what a category's shuffle and Reset do.
 * This file wires that to the screen: the free tier through [ProLock] (a Pro control can be
 * tried, then springs back and the paywall offers it), and the tab on screen with the groups open in
 * each (`CustomizeGroupsStore`, kept across restarts: a tab is no back step, so back leaves
 * Customize). What acts on every tab is in Looks' own heading ([CustomizeMenuLines]); [state] is what the two share.
 */
@Composable
internal fun CustomizePanel(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    state: CustomizeState,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    val sceneId by remember { derivedStateOf { vizState.value.sceneId } }
    val liquidMode = visualsViewModel.liquidMode.collectAsStateWithLifecycle()
    val proLock = rememberCustomizeLock()
    val host = remember(viewModel, visualsViewModel, visualizerView) { AdvancedHost(viewModel, visualsViewModel, visualizerView) }
    val offer = rememberCustomizeOffer(sceneId)
    val locked by visualsViewModel.lockedParams.collectAsStateWithLifecycle()
    val query = if (state.searching) state.query else ""
    CompositionLocalProvider(
        LocalParamLocks provides (locked to visualsViewModel::toggleParamLock),
        LocalProLock provides proLock,
        LocalShowTips provides state.showTips,
    ) {
        ProvideKnobLinks(sceneId, proLock) {
            ParamSurface(sceneId = sceneId, query = query) {
                // The modulation screens take the panel's place; a trial that ends while they are open closes them.
                if (state.modulation.open && proLock.allows(MOD_PRO_KEY)) {
                    ParamSurface(sceneId = sceneId, query = "") { ModulationScreen(state.modulation) }
                } else {
                    ProvideModLinks(sceneId, proLock, state.modulation) {
                        if (state.searching) {
                            CustomizeSearch(state, offer, proLock, host, vizState, liquidMode)
                        } else {
                            CustomizeTabsPage(state, offer, proLock, host, vizState, liquidMode)
                        }
                    }
                }
            }
        }
    }
    if (state.confirmingReset) ResetEverythingDialog(viewModel) { state.confirmingReset = false }
}

/** The tabs and the one on screen, with its groups as the user left them. */
@Composable
private fun CustomizeTabsPage(
    state: CustomizeState,
    offer: CustomizeOffer,
    proLock: ProLock,
    host: AdvancedHost,
    vizState: State<VizUiState>,
    liquidMode: State<Int>,
) {
    val context = LocalContext.current
    val groups = remember { context.geodeContainer.customizeGroups }
    val remembered by groups.groups.collectAsStateWithLifecycle()
    CustomizeBrowser(
        categories = offer.categories,
        selected = offer.tab(remembered.tab),
        onSelect = { groups.selectTab(it.name) },
        sectionsOf = offer::sectionsOf,
        openGroups = remembered.open,
        onToggleGroup = { groups.toggle(it.path) },
        // This tab only; groups.collapseAll(null) would close every tab's.
        onCollapseAll = { groups.collapseAll(it.name) },
        sectionLocked = { !proLock.unlocked && !FreeTier.customizeSectionFree(it.basics) },
        modifier = Modifier.fillMaxSize(),
        actions = { CustomizeActions(host.viewModel, host.visualizerView, it, offer.rolls(it), proLock) },
        footer = { CustomizeFooter(it, state, proLock) },
    ) { section -> CustomizeControls(section.controls, host, vizState, liquidMode) }
}

/** What ends a tab: more knobs on Quick knobs, the modulation screens on Music, and why the style holds still. */
@Composable
private fun CustomizeFooter(
    category: CustomizeCategory,
    state: CustomizeState,
    proLock: ProLock,
) {
    val context = LocalContext.current
    val directing by context.geodeContainer.autoDirector.enabled
        .collectAsStateWithLifecycle()
    Column(Modifier.fillMaxWidth()) {
        if (category == CustomizeCategory.QUICK_KNOBS) AddKnobRow(LocalSceneId.current, proLock)
        if (category == CustomizeCategory.MUSIC) ModulationEntry(state.modulation, proLock)
        // Native holds Auto's style changes while Customize is up (PlayerViewModel.setCustomizing); the look still moves.
        if (directing) {
            Text(
                stringResource(R.string.customize_director_waits),
                modifier = Modifier.padding(vertical = GeodeSpacing.M),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/**
 * The search the heading's magnifier opens: the field and what it finds in every tab, and nothing else, so the
 * results are in view with the keyboard up. Back closes it, as the heading's × does.
 */
@Composable
private fun CustomizeSearch(
    state: CustomizeState,
    offer: CustomizeOffer,
    proLock: ProLock,
    host: AdvancedHost,
    vizState: State<VizUiState>,
    liquidMode: State<Int>,
) {
    val focus = remember { FocusRequester() }
    CloseOnBack(enabled = true, onBack = state::closeSearch)
    Column(Modifier.fillMaxSize()) {
        OutlinedTextField(
            value = state.query,
            onValueChange = { state.query = it },
            modifier = Modifier.fillMaxWidth().padding(horizontal = ScreenMargin).focusRequester(focus),
            singleLine = true,
            label = { Text(stringResource(R.string.customize_a11y_search)) },
        )
        LaunchedEffect(focus) { focus.requestFocus() }
        if (state.query.isBlank()) return@Column
        val movement =
            listOf(
                stringResource(R.string.modulation_entry_title),
                stringResource(R.string.modulation_entry_none),
                stringResource(R.string.modulation_title),
            )
        val showsMovement = remember(state.query, movement) { movement.any { CustomizeNative.customizeMatches(state.query, it) } }
        CustomizeResults(
            offer.controls,
            host,
            vizState,
            liquidMode,
            Modifier.weight(1f).fillMaxWidth(),
            more = if (showsMovement) ({ ModulationEntry(state.modulation, proLock) }) else null,
        )
    }
}

/** Save as preset from here: the Presets page's own form and save path. */
@Composable
internal fun SaveLookDialog(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    onDone: () -> Unit,
) {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val folders by visualsViewModel.presetFolders.collectAsStateWithLifecycle()
    val presets = remember(viewModel) { viewModel.vizState.value.presets }
    SavePresetDialog(
        initialFolder = "",
        folders = folders.folders,
        presets = presets,
        onDismiss = onDone,
        onSave = { name, folder ->
            visualsViewModel.savePreset(name, visualizerView.stage.customShaderFor(viewModel.vizState.value.sceneId), folder)
            onDone()
        },
    )
}
