package dev.geode.ui

import android.os.SystemClock
import dev.geode.data.KeepSetStore
import dev.geode.data.LfoStore
import dev.geode.data.Preset
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.engine.bridge.ModulationNative
import dev.geode.engine.bridge.PanelNative
import dev.geode.engine.bridge.ResponderNative
import dev.geode.model.SceneParams
import dev.geode.model.withStyleKnobsOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch

/** What the panel's undo/redo buttons should look like right now. */
data class ParamHistoryState(
    val canUndo: Boolean = false,
    val canRedo: Boolean = false,
)

/**
 * The panel's undo history as every writer of the look reaches it. Native holds the entries, process-wide
 * (core/viz/panel/ParamHistory); this records into it and mirrors its buttons.
 */
internal class PanelHistory(
    private val recordLook: (before: FloatArray, palette: String, style: String, nowMs: Long, discrete: Boolean) -> Int,
    private val now: () -> Long,
) {
    private val _state = MutableStateFlow(ParamHistoryState())
    val state: StateFlow<ParamHistoryState> = _state

    /** True while a control the user may not keep is tried: the look is shown and put back, never recorded. */
    @Volatile
    var trying = false

    fun record(
        before: SceneParams,
        style: String,
        discrete: Boolean,
    ) {
        if (trying) return
        show(recordLook(before.frame(), before.customPaletteId, style, now(), discrete))
    }

    fun show(bits: Int) {
        _state.value =
            ParamHistoryState(
                canUndo = bits and PanelNative.PARAM_HISTORY_UNDO != 0,
                canRedo = bits and PanelNative.PARAM_HISTORY_REDO != 0,
            )
    }

    companion object {
        val process: PanelHistory by lazy {
            PanelHistory({ before, palette, style, nowMs, discrete ->
                PanelNative.paramHistoryRecord(before, palette, style, nowMs, discrete)
            }, { SystemClock.elapsedRealtime() })
        }
    }
}

/**
 * Everything the Customize panel does to a parameter set that is not "type a new number".
 *
 * The modulation matrix, the per-parameter randomize locks and the panel's undo/redo
 * history. They live together because they all edit the SAME thing — the
 * one live parameter set — and splitting them would mean three places that each have to remember
 * to record history. The history and the rolls are native (core/viz/ParamHistory, core/viz/PanelRoll);
 * this carries the look there and back while the look itself is still the shell's (VizStateStore).
 *
 * The modulation (the matrix, the reaction routes with their hand mask) and the keep set
 * are native's (core/viz/ModState): an edit here is an event sent there that returns nothing, and native
 * applies it with every rule. [matrix], [reactions] and [handMask] are read-only mirrors of what
 * native holds, read back after each event for the editors and the renderer's look.
 */
@OptIn(FlowPreview::class)
internal class ModulationController(
    private val lfoStore: LfoStore,
    /** Customize's keep set: native holds it and applies a tap (core/viz/ModState); the store saves and shows it. */
    private val keepSet: KeepSetStore,
    private val host: Host,
    scope: CoroutineScope,
    private val panelHistory: PanelHistory = PanelHistory.process,
) {
    interface Host {
        val params: SceneParams

        val sceneId: String

        fun setSceneParams(params: SceneParams)
    }

    // What was saved goes to native once; native pushes the hand mask process-wide, where every renderer plays the
    // user's own routes in place of the live DNA and every director keeps off them.
    init {
        ModulationNative.modStateLoad(lfoStore.load(), lfoStore.loadAdsrs(), lfoStore.loadReactions(), lfoStore.loadHandMask())
    }

    private val _matrix = MutableStateFlow(held(ModulationNative.MOD_STATE_LFOS).orEmpty())

    /** The modulation matrix as text; read it with `ModulationNative.modMatrix*`. Empty while nothing was ever set. */
    val matrix: StateFlow<String> = _matrix

    // Null while the style's DNA plays; the first edit makes native copy the DNA into a list of the user's own.
    private val _reactions = MutableStateFlow(held(ModulationNative.MOD_STATE_REACTIONS))
    val reactions: StateFlow<String?> = _reactions

    // Whether that list plays in place of the style's DNA (GeodeNative.HAND_ALL, else 0), saved beside it.
    private val _handMask = MutableStateFlow(ModulationNative.modStateHandMask())
    val handMask: StateFlow<Int> = _handMask

    init {
        // A drag sends an event per frame: the prefs are written once it settles, not per event.
        // What was saved before the matrix is written back as the matrix once.
        if (lfoStore.loadAdsrs().isNotEmpty()) lfoStore.save(_matrix.value)
        scope.launch { _matrix.drop(1).debounce(SAVE_QUIET_MS).collect { lfoStore.save(it) } }
        // The routes and their mask are one record, so they are saved together.
        scope.launch {
            combine(_reactions, _handMask, ::Pair)
                .drop(1)
                .debounce(SAVE_QUIET_MS)
                .collect { (routes, mask) -> lfoStore.saveReactions(routes, mask) }
        }
    }

    /** Saves now what a quiet period would have saved: called when the app leaves the screen or shuts down. */
    fun flush() {
        lfoStore.save(_matrix.value)
        lfoStore.saveReactions(_reactions.value, _handMask.value)
    }

    val lockedParams: StateFlow<Set<String>> get() = keepSet.keys

    val history: StateFlow<ParamHistoryState> get() = panelHistory.state

    /** A Keep tap: native toggles [label] in the set it holds and hands the director the new set. */
    fun toggleParamLock(label: String) = keepSet.tap(label)

    /**
     * The single write path for a panel edit, so undo covers the whole panel. Native folds a slider
     * drag into one entry (core/viz/ParamHistory).
     */
    fun editSceneParams(params: SceneParams) = write(params, discrete = false)

    /** A discrete edit — a preset load, a randomize, a reset — always its own undo entry. */
    fun commitSceneParams(params: SceneParams) = write(params, discrete = true)

    fun undo() = step(redo = false)

    fun redo() = step(redo = true)

    private fun write(
        params: SceneParams,
        discrete: Boolean,
    ) {
        val previous = host.params
        if (params == previous) return
        panelHistory.record(previous, host.sceneId, discrete)
        host.setSceneParams(params)
    }

    private fun step(redo: Boolean) {
        val current = host.params
        val out = FloatArray(SceneParams.FIELDS)
        val palette = PanelNative.paramHistoryStep(redo, current.frame(), current.customPaletteId, host.sceneId, out)
        // A step that puts nothing up may still have dropped another style's entries.
        panelHistory.show(PanelNative.paramHistoryState())
        if (palette == null) return
        readMatrix()
        host.setSceneParams(SceneParams.read(out, palette))
    }

    /**
     * Rolls [category], or everything when null; [basicsOnly] is the roll without Pro. The roll, its seed,
     * the locks and whether the waves follow are native (core/viz/PanelRoll); this carries the frame there
     * and back. The knobs are not params: Quick knobs rolls their turns through MacroStore, and has no
     * roll here. True when the look changed.
     */
    fun randomizeParams(
        category: CustomizeCategory? = null,
        basicsOnly: Boolean = false,
    ): Boolean {
        if (category == CustomizeCategory.QUICK_KNOBS) return false
        val out = FloatArray(SceneParams.FIELDS)
        val bits = PanelNative.panelRoll(host.sceneId, category?.name, kept(), basicsOnly, host.params.frame(), out)
        return follow(bits, out)
    }

    /**
     * Randomize everything's roll (core/viz/RandomizeAll), after its style and preset are on screen: the
     * kept controls go back to their values in [before], then every category is rolled from [seed]. Native.
     */
    fun randomizeAllRoll(
        before: SceneParams,
        seed: Long,
        basicsOnly: Boolean,
    ) {
        val out = FloatArray(SceneParams.FIELDS)
        follow(PanelNative.panelRollAll(host.sceneId, kept(), basicsOnly, seed, before.frame(), host.params.frame(), out), out)
    }

    /** Randomize for the first three LFOs (core/viz/WaveRandomizer): [all] is the editor's button. Native. */
    fun randomizeWaves(all: Boolean) {
        // The button's roll is its own undo step; a roll that follows the look's already has one.
        if (all) recordStep(discrete = true)
        PanelNative.modStateWavesRoll(host.sceneId, all, host.params.frame())
        readMatrix()
    }

    /** Puts up what a roll [out] wrote and rolls the waves when native asks; true when the look changed. */
    private fun follow(
        bits: Int,
        out: FloatArray,
    ): Boolean {
        val changed = bits and PanelNative.PANEL_ROLL_CHANGED != 0
        if (changed) commitSceneParams(SceneParams.fromFrame(out, host.params))
        if (bits and PanelNative.PANEL_ROLL_WAVES != 0) randomizeWaves(all = false)
        return changed
    }

    private fun kept(): String = keepSet.document.value

    /**
     * Puts one category's controls back to their defaults (native: every field its controls
     * write) and leaves every other category alone. Music's Reset also drops the user's own
     * reaction routes, which are not params.
     */
    fun resetCategory(category: CustomizeCategory) {
        if (category == CustomizeCategory.QUICK_KNOBS) return
        if (category == CustomizeCategory.MUSIC) editReactions(ModulationNative.MOD_EDIT_CLEAR)
        val out = FloatArray(SceneParams.FIELDS)
        CustomizeNative.customizeReset(category.name, host.params.frame(), out)
        commitSceneParams(SceneParams.fromFrame(out, host.params))
    }

    /**
     * Takes one category's controls from another look ([from]) and leaves the rest. Native. The style knobs come only
     * from a preset of the style on screen: on another style they mean another thing.
     */
    fun borrowCategory(
        category: CustomizeCategory,
        from: Preset,
    ) {
        if (category == CustomizeCategory.QUICK_KNOBS) return
        val source = if (from.sceneId == host.sceneId) from.params else from.params.withStyleKnobsOf(host.params)
        val out = FloatArray(SceneParams.FIELDS)
        CustomizeNative.customizeBorrow(category.name, host.params.frame(), source.keepingInputsOf(host.params).frame(), out)
        commitSceneParams(SceneParams.fromFrame(out, host.params))
    }

    /** Every control back to its default and the modulation cleared, as one undo step. */
    fun resetAll() {
        val params = SceneParams.DEFAULT.keepingInputsOf(host.params)
        val modulated = _matrix.value.isNotEmpty()
        if (params == host.params && !modulated) return
        recordStep(discrete = true)
        host.setSceneParams(params)
        if (modulated) loadMatrix("", record = false)
    }

    /** The look and the matrix as they are about to be replaced, for Undo (native holds the matrix's half). */
    private fun recordStep(discrete: Boolean) = panelHistory.record(host.params, host.sceneId, discrete)

    /** One matrix edit: an event ([ModulationNative.modStateMatrixEdit]); native applies it and keeps it in range. */
    fun editMatrix(
        op: Int,
        index: Int,
        field: Int = 0,
        value: Float = 0f,
    ) {
        // A field moved is a drag, which folds into one undo step; a route added or removed is its own.
        recordStep(
            discrete =
                op != ModulationNative.MATRIX_EDIT_LFO_SET &&
                    op != ModulationNative.MATRIX_EDIT_ENV_SET &&
                    op != ModulationNative.MATRIX_EDIT_ROUTE_SET,
        )
        ModulationNative.modStateMatrixEdit(op, index, field, value)
        readMatrix()
    }

    /** Draws one LFO's shape as x, y, curve triples. */
    fun setLfoShape(
        lfo: Int,
        points: FloatArray,
    ) {
        recordStep(discrete = false)
        ModulationNative.modStateMatrixShape(lfo, points)
        readMatrix()
    }

    /** Puts a whole matrix up (a preset's). [record] false when the caller's own write already made the undo step. */
    fun loadMatrix(
        matrix: String,
        record: Boolean = true,
    ) {
        if (record) recordStep(discrete = true)
        ModulationNative.modStateMatrixLoad(matrix)
        readMatrix()
    }

    private fun readMatrix() {
        _matrix.value = held(ModulationNative.MOD_STATE_LFOS).orEmpty()
    }

    /**
     * One edit of the reactions (a `ModulationNative.MOD_EDIT_*` [op] with its [a], [b] and [value]): an event.
     * Native works out the user's routes from what plays on this style, hands the matrix back to the style's DNA
     * when no route is the user's, and pushes the hand mask.
     */
    fun editReactions(
        op: Int,
        a: Int = 0,
        b: Int = 0,
        value: Float = 0f,
    ) {
        ModulationNative.modStateReactionsEdit(host.sceneId, host.params.int("reactSeed"), op, a, b, value)
        readReactions()
    }

    /**
     * One edit of the Event Responder's rows and responses ([ResponderNative.RESP_EDIT_ROW_ON] and the rest): an event.
     * Native edits the saved text and hands the new one back; it goes where an edit of the routes goes.
     */
    fun editResponder(
        op: Int,
        row: Int,
        index: Int = 0,
        field: Int = 0,
        value: Float = 0f,
    ) {
        ResponderNative.responderEdit(_reactions.value, op, row, index, field, value)?.let(::takeReactions)
    }

    /** One edit of the Song events catalogue ([ResponderNative.RESP_CATALOG_ADD] and the rest), as [editResponder]. */
    fun editResponderCatalog(
        op: Int,
        row: Int,
        index: Int = 0,
        value: Float = 0f,
    ) = takeReactions(ResponderNative.responderCatalogEdit(_reactions.value, op, row, index, value))

    /** Puts back the text the reactions had (a row's Undo): the same path as an edit. Null is the style's own. */
    fun restoreReactions(text: String?) = takeReactions(text)

    /**
     * Keeps [text] as the user's reactions: native reads the hand mask it holds, holds the text with the waves and
     * envelopes, and what it holds is what the editors, the renderer's look and the prefs get. A text that is no
     * list (native says -1) changes nothing.
     */
    private fun takeReactions(text: String?) {
        if (text != null && text.isEmpty()) return
        val mask = if (text == null) 0 else ModulationNative.modHandLoad(text, true, _handMask.value)
        if (mask < 0) return
        // The matrix goes back as the mirror has it, which every matrix change keeps current.
        ModulationNative.modStateLoad(_matrix.value, "", text, mask)
        readReactions()
    }

    private fun readReactions() {
        _reactions.value = held(ModulationNative.MOD_STATE_REACTIONS)
        _handMask.value = ModulationNative.modStateHandMask()
    }

    /** A new personality for this style: the next DNA variant, and back to DNA if it was custom. */
    fun rerollReactions() {
        editReactions(ModulationNative.MOD_EDIT_CLEAR)
        val out = FloatArray(SceneParams.FIELDS)
        PanelNative.paramsRerollReactions(host.params.frame(), out)
        commitSceneParams(SceneParams.read(out, host.params.customPaletteId))
    }

    private fun held(which: Int): String? = ModulationNative.modStateText(which)

    companion object {
        /** How long a modulation drag rests before what native holds is saved. */
        private const val SAVE_QUIET_MS = 400L
    }
}
