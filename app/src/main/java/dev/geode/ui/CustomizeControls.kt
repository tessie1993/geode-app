package dev.geode.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.structuralEqualityPolicy
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.geodeContainer
import dev.geode.model.ParamScope
import dev.geode.model.SceneParams
import dev.geode.ui.theme.LocalUiSounds
import dev.geode.ui.theme.UiSound

/**
 * Draws a Customize section's controls as core/viz/CustomizeRows hands them over: one row per control that
 * draws on this look and style, with its widget, words, value, range, default, unit and steps. Which widget
 * and whether a control shows at all are native, a panel piece's words are the shell's by the id native names; this draws each row and hands a move to the one
 * write path ([VisualsViewModel.editSceneParams]). Every widget still asks [LocalProLock] whether this user
 * may keep a change, so a Pro control can be tried.
 */
@Composable
internal fun CustomizeControls(
    section: CustomizeSection,
    host: AdvancedHost,
) {
    // Not read here: a row reads it when a move arrives, so a viz change alone recomposes no section.
    val vizState = host.viewModel.vizState.collectAsStateWithLifecycle()
    LocalSectionRows.current.value[section.path]
        .orEmpty()
        .forEach { ControlRow(it, host, vizState) }
}

/** The rows of every section the panel draws, by section path, from [rememberSectionRows]. */
internal val LocalSectionRows = staticCompositionLocalOf<State<Map<String, List<ControlFields>>>> { mutableStateOf(emptyMap()) }

/**
 * The rows of [sections] in one native read (core/viz/CustomizeRows `sectionRows`) per change of the look, the
 * transition, the style, the search or Liquid, instead of one read per section. The look is read inside the derived
 * state, so a slider drag reads native once and recomposes only the sections whose rows it hands back changed.
 */
@Composable
internal fun rememberSectionRows(
    sections: List<CustomizeSection>,
    host: AdvancedHost,
): State<Map<String, List<ControlFields>>> {
    val vizState = host.viewModel.vizState.collectAsStateWithLifecycle()
    val liquidMode by host.visualsViewModel.liquidMode.collectAsStateWithLifecycle()
    val sceneId = LocalSceneId.current
    val query = LocalParamQuery.current
    val keys = remember(sections) { sections.joinToString("\n\n") { it.controls.joinToString("\n") } }
    val look = remember { derivedStateOf(structuralEqualityPolicy()) { vizState.value.params to (vizState.value.transitionId != null) } }
    return remember(sections, keys, sceneId, query, liquidMode) {
        derivedStateOf(structuralEqualityPolicy()) {
            val (params, transition) = look.value
            sectionRowsOf(sections, CustomizeNative.customizeSectionRows(sceneId, keys, query, transition, liquidMode, params.frame()))
        }
    }
}

/** Native's SECTION|<index> lines name which of [sections] the rows under them belong to. */
private fun sectionRowsOf(
    sections: List<CustomizeSection>,
    text: String,
): Map<String, List<ControlFields>> {
    val out = HashMap<String, MutableList<ControlFields>>()
    var current: MutableList<ControlFields>? = null
    text.lineSequence().drop(1).filter { it.isNotEmpty() }.forEach { line ->
        val f = line.split('|')
        if (f[0] == "SECTION") {
            current = sections.getOrNull(f[1].toInt())?.let { out.getOrPut(it.path) { mutableListOf() } }
        } else {
            current?.add(ControlFields(f))
        }
    }
    return out
}

/** One native row's fields; structural equality, so a row whose fields did not change skips recomposition. */
@Immutable
internal data class ControlFields(
    val list: List<String>,
)

/** One native row (core/viz/CustomizeRows.hpp names its fields), drawn by its type. */
@Composable
private fun ControlRow(
    row: ControlFields,
    host: AdvancedHost,
    vizState: State<VizUiState>,
) {
    val f = row.list
    // Read when a move arrives, not while composing: a row recomposes when its own fields change.
    val edit: (Float) -> Unit = { host.visualsViewModel.editSceneParams(vizState.value.params.with(f[2], it)) }
    when (f[0]) {
        "SLIDER" ->
            LabeledSlider(
                label = f[1],
                value = f[4].toFloat(),
                range = f[5].toFloat()..f[6].toFloat(),
                display = f[3],
                scope = ParamScope.UNIVERSAL,
                default = f[7].toFloatOrNull(),
                unit = f[8].toInt(),
                steps = f[9].toInt(),
                onChange = edit,
            )
        "INT" -> LabeledIntSlider(f[1], f[4].toInt(), f[5].toInt()..f[6].toInt(), f[3], ParamScope.UNIVERSAL) { edit(it.toFloat()) }
        "CHECK" -> CheckRow(f[1], f[4] == "1", f[3], ParamScope.UNIVERSAL) { edit(if (it) 1f else 0f) }
        "CHIPS" -> ParamChips(f[1], f.drop(CHOICES), f[4].toInt(), ParamScope.UNIVERSAL) { edit(it.toFloat()) }
        "PICK" ->
            ProGated(f[1], value = f.getOrNull(CHOICES + f[4].toInt())) {
                DropdownRow(f[3], f.drop(CHOICES), f[4].toInt()) { edit(it.toFloat()) }
            }
        "HINT" -> ControlHint(cellText(f[2]))
        "NOTE" ->
            Text(
                f[2],
                modifier = Modifier.padding(top = 4.dp, bottom = 2.dp),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.error,
            )
        "SHELL" -> ShellSlider(f, host, vizState)
        "PIECE" -> PanelPiece(f[1], f[2], cellText(f[3]), cellText(f[4]), host, vizState)
        else -> Unit
    }
}

/** A slider over a value the shell holds rather than a scene param: the rise, the fall, the transition's length. */
@Composable
private fun ShellSlider(
    f: List<String>,
    host: AdvancedHost,
    vizState: State<VizUiState>,
) {
    val viz = vizState.value
    val range = f[4].toFloat()..f[5].toFloat()
    val unit = f[6].toInt()
    val vm = host.viewModel
    val display = cellText(f[3])
    when (f[2]) {
        "ATTACK" -> LabeledSlider(f[1], viz.attack, range, display, ParamScope.UNIVERSAL, unit = unit) { vm.setReactivity(it, viz.decay) }
        "DECAY" -> LabeledSlider(f[1], viz.decay, range, display, ParamScope.UNIVERSAL, unit = unit) { vm.setReactivity(viz.attack, it) }
        "TRANSITION" ->
            LabeledSlider(f[1], viz.transitionDurationSec, range, display, ParamScope.UNIVERSAL, unit = unit) {
                vm.setTransitionDuration(it)
            }
        else -> Unit
    }
}

/**
 * A panel piece that is not one parameter, by its native id: the macro knobs, the Song events page, the route
 * editor, the palette pages. [lockKey] is what Pro gates it by, [label] what Pro and the screen reader name it,
 * [text] its button's words. In a Pro section a free user sees it and a tap opens the paywall.
 */
@Composable
private fun PanelPiece(
    id: String,
    lockKey: String,
    label: String,
    text: String,
    host: AdvancedHost,
    vizState: State<VizUiState>,
) {
    val viz = vizState.value
    val context = LocalContext.current
    val vm = host.visualsViewModel
    val p = viz.params
    val onChange: (SceneParams) -> Unit = vm::editSceneParams
    when (id) {
        "@macros" -> {
            val store = remember { context.geodeContainer.macros }
            val macros by store.state.collectAsStateWithLifecycle()
            MacrosTab(macros, store, viz.sceneId, LocalProLock.current)
        }
        "@macro_editor" -> {
            val store = remember { context.geodeContainer.macros }
            val macros by store.state.collectAsStateWithLifecycle()
            ProGated(lockKey, label) { MacroEditor(macros, store, viz.sceneId) }
        }
        "@palette_maker" -> ProGated(lockKey, label) { YourColoursCard(p, onChange, rememberSavedPalettes()) }
        "@song_events" -> {
            val reactions by vm.reactions.collectAsStateWithLifecycle()
            val handMask by vm.handMask.collectAsStateWithLifecycle()
            ProGated(lockKey, label) { SongEventsPage(p, reactions, handMask, vm) }
        }
        "@reactions" -> {
            val reactions by vm.reactions.collectAsStateWithLifecycle()
            val handMask by vm.handMask.collectAsStateWithLifecycle()
            ProGated(lockKey, label) { ReactionsSection(p, reactions, handMask, vm::editReactions, vm::rerollReactions) }
        }
        "@transition_style" -> TransitionPicker(viz.transitionId, host.viewModel::setTransitionId)
        "@envelopes" -> {
            val adsrs by vm.adsrs.collectAsStateWithLifecycle()
            ProGated(lockKey, label) {
                Column {
                    for (i in 0 until ModCatalog.count("envelopes")) {
                        AdsrCard(index = i, adsrs = adsrs, onChange = { field, value -> vm.setAdsr(i, field, value) })
                    }
                }
            }
        }
        "@waves" -> {
            val lfos by vm.lfos.collectAsStateWithLifecycle()
            ProGated(lockKey, label) {
                Column {
                    TapButton(text) { vm.randomizeWaves() }
                    for (i in 0 until ModCatalog.count("waves")) {
                        ModulatorCard(index = i, lfos = lfos, onChange = { field, value -> vm.setLfo(i, field, value) })
                    }
                }
            }
        }
        "@layers" -> ProGated(lockKey, label) { LayersPage() }
        "@shader_code" -> ProGated(lockKey, label) { ShaderCodePage(host) }
        "@art_palette" -> {
            val artNote by host.viewModel.artPaletteNote.collectAsStateWithLifecycle()
            ProGated(lockKey, label) { TapButton(text) { host.viewModel.applyArtworkPalette() } }
            artNote?.let { ControlHint(it) }
        }
        "@palette_stack" -> PaletteStackCard(p, onChange)
        "@palette_list" -> ProGated(lockKey) { PaletteDropdown(lockKey, p, onChange, rememberSavedPalettes()) }
        "@personality" -> {
            // Native lists this piece under any search: its words are the shell's, so the match is made here.
            val query = LocalParamQuery.current
            if (CustomizeNative.customizeMatches(query, lockKey) || CustomizeNative.customizeMatches(query, label)) {
                ControlLabelRow(label, lockKey)
                ProGated(lockKey, label) { TapButton(text) { vm.rerollReactions() } }
            }
        }
        else -> Unit
    }
}

/** A tonal button that ticks before it acts. */
@Composable
private fun TapButton(
    text: String,
    onClick: () -> Unit,
) {
    val sounds = LocalUiSounds.current
    FilledTonalButton(onClick = {
        sounds.play(UiSound.TAP)
        onClick()
    }) { Text(text) }
}

/** Where a pick row's choices start (core/viz/CustomizeRows.hpp). */
private const val CHOICES = 5
