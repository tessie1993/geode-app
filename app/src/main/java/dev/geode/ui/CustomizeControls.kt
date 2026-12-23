package dev.geode.ui

import android.content.res.Resources
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.geodeContainer
import dev.geode.model.ParamScope
import dev.geode.model.SceneParams
import dev.geode.ui.theme.GeodeSpacing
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
    keys: List<String>,
    host: AdvancedHost,
    vizState: State<VizUiState>,
    liquidMode: State<Int>,
) {
    val rows by rememberControlRows(keys, vizState, liquidMode)
    rows.forEach { ControlRow(it, host, vizState) }
}

/** The native rows for [keys], read through a derived state, not in composition: a slider drag recomposes only a section whose rows changed. */
@Composable
private fun rememberControlRows(
    keys: List<String>,
    vizState: State<VizUiState>,
    liquidMode: State<Int>,
): State<List<ControlFields>> {
    val sceneId = LocalSceneId.current
    val query = LocalParamQuery.current
    return remember(keys, sceneId, query, vizState, liquidMode) {
        val section = SectionRows(sceneId, keys, query)
        derivedStateOf {
            val viz = vizState.value
            section.of(viz.params, viz.transitionId != null, liquidMode.value)
        }
    }
}

/**
 * What the panel's search finds among [keys]: one row a control, whatever tab it sits in, then [more]. A search that
 * finds nothing says so. A page of its own (the reactions, the palette maker) has no one row to find, so it is left
 * out; whether words match is native's ([CustomizeNative.customizeMatches]).
 */
@Composable
internal fun CustomizeResults(
    keys: List<String>,
    host: AdvancedHost,
    vizState: State<VizUiState>,
    liquidMode: State<Int>,
    modifier: Modifier = Modifier,
    more: (@Composable () -> Unit)? = null,
) {
    val rows by rememberControlRows(keys, vizState, liquidMode)
    val query = LocalParamQuery.current
    val resources = LocalResources.current
    val found = remember(rows, query, resources) { rows.filter { it.foundBy(query, resources) } }
    if (found.isEmpty() && more == null) {
        Text(
            stringResource(R.string.customize_search_nothing),
            modifier = Modifier.padding(ScreenMargin).semantics { liveRegion = LiveRegionMode.Polite },
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        return
    }
    LazyColumn(modifier, contentPadding = PaddingValues(horizontal = ScreenMargin, vertical = GeodeSpacing.S)) {
        items(found, key = { it.list[0] + it.list[1] }) { row -> Column(Modifier.fillMaxWidth()) { ControlRow(row, host, vizState) } }
        if (more != null) item(key = "more") { more() }
    }
}

/** Whether a search finds this row, by the words on it and by its control's key. */
private fun ControlFields.foundBy(
    query: String,
    resources: Resources,
): Boolean {
    fun word(cell: String): String = PanelWords.byId[cell.removePrefix(PanelWords.WORD)]?.let { resources.getString(it) }.orEmpty()

    val words =
        when (list[0]) {
            "SLIDER", "INT", "CHECK", "CHIPS", "PICK" -> listOf(list[1], list[KEY_WORDS])
            "SHELL" -> listOf(list[1], word(list[KEY_WORDS]))
            "PIECE" ->
                when (list[1]) {
                    "@macros" -> listOf(CustomizeCategory.QUICK_KNOBS.title)
                    "@macro_editor" -> listOf(word(list[KEY_WORDS]))
                    "@personality" -> listOf(list[2], word(list[KEY_WORDS]))
                    "@palette_stack", "@palette_list" -> listOf(list[2])
                    else -> emptyList()
                }
            else -> emptyList()
        }
    return words.any { CustomizeNative.customizeMatches(query, it) }
}

/** One section's rows as native last gave them: asked for again on a new look, parsed again only when the text differs. */
private class SectionRows(
    private val sceneId: String,
    keys: List<String>,
    private val query: String,
) {
    private val keys = keys.joinToString("\n")
    private var params: SceneParams? = null
    private var transition = false
    private var liquidMode = 0
    private var text: String? = null
    private var rows: List<ControlFields> = emptyList()

    fun of(
        params: SceneParams,
        transition: Boolean,
        liquidMode: Int,
    ): List<ControlFields> {
        if (params == this.params && transition == this.transition && liquidMode == this.liquidMode) return rows
        this.params = params
        this.transition = transition
        this.liquidMode = liquidMode
        val next = CustomizeNative.customizeRows(sceneId, keys, query, transition, liquidMode, params.frame())
        if (next != text) {
            text = next
            rows =
                next
                    .lines()
                    .drop(1)
                    .filter { it.isNotEmpty() }
                    .map { ControlFields(it.split('|')) }
        }
        return rows
    }
}

/** One native row's fields; structural equality, so a row whose fields did not change skips recomposition. */
@Immutable
private data class ControlFields(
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
                field = f[2],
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
            AddKnobRow(viz.sceneId, LocalProLock.current)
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

/** Where a row's own words are: a control's label, a piece's word (core/viz/CustomizeRows.hpp). */
private const val KEY_WORDS = 3

/** Where a pick row's choices start (core/viz/CustomizeRows.hpp). */
private const val CHOICES = 5
