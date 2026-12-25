package dev.geode.ui

import dev.geode.data.Preset
import dev.geode.data.VizStateStore
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.DirectorNative
import dev.geode.engine.bridge.ModulationNative
import dev.geode.engine.bridge.ParamsNative
import dev.geode.engine.bridge.TouchNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.update

/**
 * The shader a preset load hands to the stage: the preset's own, where the user has shader code
 * (Pro). A look from a link or a file can carry one whoever imports it.
 */
internal fun shaderToSubmit(
    preset: Preset,
    shadersAllowed: Boolean,
): String? = preset.customShader.takeIf { shadersAllowed }

/**
 * What a preset load tells the stage about the style's shader, always: the preset's own, or "" to
 * clear the override. Without the clear a style kept the last shader submitted for it, under a look
 * that has none and for a user who may not draw one.
 */
internal fun shaderApplyFor(
    preset: Preset,
    shadersAllowed: Boolean,
): VizApply = VizApply(customShader = shaderToSubmit(preset, shadersAllowed).orEmpty(), sceneId = preset.sceneId)

/**
 * The params a preset load puts up: the whole look with Advanced Customization, else [freeLook] of
 * it over [current]. Every preset reaches the stage through here, whether it was saved, bundled,
 * imported from a file, a link or the clipboard, or came from a template.
 */
internal fun lookToApply(
    look: SceneParams,
    current: SceneParams,
    advancedAllowed: Boolean,
    freeLook: (current: SceneParams, look: SceneParams) -> SceneParams,
): SceneParams = if (advancedAllowed) look else freeLook(current, look)

/**
 * [look]'s Basics over [current]: every field a Basics control writes is the look's, every control below
 * a Basics stays as it is. Which fields those are is native (core/viz/panel/CustomizeMap `keepBasics`).
 * The palette is a free control, so the saved palette named is the look's.
 */
internal fun basicsOfLook(
    current: SceneParams,
    look: SceneParams,
): SceneParams = SceneParams.fromFrame(ParamsNative.paramsKeepBasics(current.frame(), look.frame()), look)

/**
 * The Rise and Fall a preset load puts up: the preset's with Advanced Customization, else [current]'s,
 * as both are Pro controls.
 */
internal fun reactivityToApply(
    preset: Preset,
    current: Pair<Float, Float>,
    advancedAllowed: Boolean,
): Pair<Float, Float> = if (advancedAllowed) preset.attack to preset.decay else current

/**
 * The styles drawing a preset's shader. The override table is process-wide (core/viz/glsl/ShaderOverrides:
 * export and Cast draw it too) and outlives the screen, so what was submitted is remembered here to be
 * taken back when the entitlement goes. [set] is native's setter, where "" clears.
 */
internal class PresetShaders(
    private val set: (sceneId: String, source: String) -> Unit,
) {
    private val styles = mutableSetOf<String>()

    /** Puts a preset load's shader in the table, or clears its style's: whatever draws the style next has it, screen or none. */
    fun put(apply: VizApply) {
        val sceneId = apply.sceneId ?: return
        set(sceneId, apply.customShader.orEmpty())
        note(apply)
    }

    fun note(apply: VizApply) {
        val sceneId = apply.sceneId ?: return
        if (apply.customShader.isNullOrEmpty()) styles -= sceneId else styles += sceneId
    }

    /** Clears every override a preset set, at once: no renderer, resident or new, draws one after this. */
    fun revoke() {
        styles.forEach { set(it, "") }
        styles.clear()
    }

    companion object {
        val process: PresetShaders by lazy { PresetShaders(DirectorNative::shaderOverrideSet) }
    }
}

/**
 * The modulation matrix native holds beside the look (core/viz/modulation/ModState), which its undo records and puts
 * back with the params. A JVM test, which cannot load libgeode, hands in its own.
 */
internal interface HeldModulation {
    fun hold(matrix: String)

    fun held(): String

    object Native : HeldModulation {
        override fun hold(matrix: String) = ModulationNative.modStateMatrixLoad(matrix)

        override fun held(): String = ModulationNative.modStateText(ModulationNative.MOD_STATE_LFOS).orEmpty()
    }
}

internal class VisualSettingsController(
    private val vizStateStore: VizStateStore,
    private val host: Host,
    /**
     * A look as a user without Advanced Customization may apply it over the live params: its free controls,
     * with every Pro control left as it is ([basicsOfLook] in the app).
     */
    private val freeLook: (current: SceneParams, look: SceneParams) -> SceneParams,
    /** A look with the live params' input preferences kept ([SceneParams.keepingInputsOf] in the app). */
    private val keepInputs: (look: SceneParams, current: SceneParams) -> SceneParams = SceneParams::keepingInputsOf,
    private val shaders: PresetShaders = PresetShaders.process,
    private val history: LookHistory = LookHistory.process,
    private val modulation: HeldModulation = HeldModulation.Native,
) {
    interface Host {
        /** Settings › Visuals' blend between looks, in seconds. */
        val presetMorphSeconds: Float

        /**
         * Whether a preset's custom shader may be drawn: the Pro gate of the shader code editor,
         * `ADVANCED_CUSTOMIZATION`, which is also the gate of every control that is not free.
         */
        val customShadersAllowed: Boolean
    }

    private val state get() = vizStateStore.state

    init {
        modulation.hold(state.value.modulation)
    }

    private val _morphFade = MutableSharedFlow<Float>(extraBufferCapacity = 4)
    val morphFade: SharedFlow<Float> = _morphFade

    fun selectScene(sceneId: String) {
        vizStateStore.committed = null
        show { it.onStyle(sceneId) }
        vizStateStore.persist()
    }

    /**
     * Shows [sceneId] on the stage without choosing it (the Styles grid's tap). The first preview
     * remembers the chosen look; later ones just swap what is shown.
     */
    fun previewScene(sceneId: String) {
        val chosen = vizStateStore.committed ?: state.value.also { vizStateStore.committed = it }
        show { if (sceneId == chosen.sceneId) it.withLookOf(chosen) else it.onStyle(sceneId) }
    }

    /**
     * The style the user has chosen: the one on screen, or, while another is previewed, the one
     * the preview will fall back to. Entitlement checks read this, not the stage: a Pro style is
     * allowed on the stage as a preview, and must not be mistaken for a choice the user may not keep.
     */
    val chosenSceneId: String get() = (vizStateStore.committed ?: state.value).sceneId

    /**
     * The grid was left (Presets, another tab) with a preview up. A tapped card is what
     * people mean as their pick, so the shown style becomes the chosen one if [mayKeep] allows it;
     * only a locked Pro preview falls back, to the chosen look as it was.
     */
    fun leavePreview(mayKeep: (String) -> Boolean) {
        val chosen = vizStateStore.committed ?: return
        vizStateStore.committed = null
        if (!mayKeep(state.value.sceneId)) show { it.withLookOf(chosen) }
        vizStateStore.persist()
    }

    /** Every change of the look on screen: native's undo then holds the modulation that goes with it. */
    private fun show(change: (VizUiState) -> VizUiState) {
        state.update(change)
        modulation.hold(state.value.modulation)
    }

    fun setSceneParams(params: SceneParams) {
        state.update { it.copy(params = params) }
        vizStateStore.persist()
    }

    /**
     * A pinch and twist on the visual move the real Zoom and Rotation params, not a view-only
     * transform, so a gesture is kept in presets. The maths and the clamp to each
     * slider's range are native (`core/viz/TouchTransform`).
     */
    fun nudgeTransform(
        zoomFactor: Float,
        degrees: Float,
    ) {
        val p = state.value.params
        val next =
            p
                .with("zoom", TouchNative.touchZoom(p["zoom"], zoomFactor))
                .with("rotation", TouchNative.touchRotation(p["rotation"], degrees))
        if (next == p) return
        history.record(p, state.value.sceneId, discrete = false)
        setSceneParams(next)
    }

    /** Puts back the look before the last change Undo covers, if there is one. */
    fun undoLook() {
        val now = state.value
        val params = history.undo(now.params, now.sceneId) ?: return
        state.update { it.copy(params = params, modulation = modulation.held()) }
        vizStateStore.persist()
    }

    /** Puts the look of [before] back: its style and everything set on it ([PlayerSession.randomizeEverything]'s Undo). */
    fun restoreLook(before: VizUiState) {
        vizStateStore.committed = null
        show { it.withLookOf(before) }
        vizStateStore.persist()
    }

    fun reportShaderError(error: String?) {
        state.update { it.copy(shaderError = error) }
    }

    /**
     * The entitlement as it stands now, told on every change. Without Advanced Customization no
     * preset's shader stays in the table: a trial that ran out or a refund takes them all back.
     */
    fun onCustomShaderAccess(allowed: Boolean) {
        if (!allowed) shaders.revoke()
    }

    /** Puts [preset]'s look up: its params, and its modulation where this user may have the whole look. */
    fun applyPreset(preset: Preset) {
        // Read once, here: the entitlement is enforced where the look is applied, whoever asked.
        val advanced = host.customShadersAllowed
        // A preset is a choice: it ends any style preview rather than being saved under it.
        vizStateStore.committed = null
        val before = state.value
        // The shader goes out before the look it belongs to: the engine builds its style once, with it in place.
        if (!advanced) shaders.revoke()
        shaders.put(shaderApplyFor(preset, advanced))
        // The glide too, but right before: the engine starts it on the next frame, whether or not the look is there.
        emitPresetMorph()
        val waves = preset.modulation.orEmpty().takeIf { advanced }.orEmpty()
        state.update { shown ->
            val now = shown.onStyle(preset.sceneId)
            val (attack, decay) = reactivityToApply(preset, now.attack to now.decay, advanced)
            now.copy(
                params = keepInputs(lookToApply(preset.params, now.params, advanced, freeLook), now.params),
                modulation = waves,
                attack = attack,
                decay = decay,
            )
        }
        // Recorded before native holds the new modulation, so one Undo takes back both.
        if (state.value.params != before.params || waves != before.modulation) {
            history.record(before.params, before.sceneId, discrete = true)
        }
        modulation.hold(waves)
        vizStateStore.persist()
    }

    /**
     * How long a preset load glides in for.
     *
     * It is a duration the user set, in seconds; nothing consults the analyser or assumes a tempo.
     */
    private fun emitPresetMorph() {
        val seconds = host.presetMorphSeconds
        if (seconds <= 0f) return
        _morphFade.tryEmit(seconds)
    }
}
