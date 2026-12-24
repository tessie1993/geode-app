package dev.geode.ui

import dev.geode.data.Preset
import dev.geode.data.VizStateStore
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.DirectorNative
import dev.geode.engine.bridge.ParamsNative
import dev.geode.engine.bridge.TouchNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.update

/** The style left on screen when the Styles grid closes over a preview of [shown]. */
internal fun sceneAfterPreview(
    shown: String,
    chosen: String,
    mayKeep: (String) -> Boolean,
): String = if (mayKeep(shown)) shown else chosen

/**
 * The shader a preset load hands to the stage: the preset's own, where the user has shader code
 * (Customize › Expert, Pro). A look from a link or a file can carry one whoever imports it.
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
 * The palette is a Basics control, so the saved palette named is the look's.
 */
internal fun basicsOfLook(
    current: SceneParams,
    look: SceneParams,
): SceneParams = SceneParams.fromFrame(ParamsNative.paramsKeepBasics(current.frame(), look.frame()), look)

/**
 * The Rise and Fall a preset load puts up: the preset's with Advanced Customization, else [current]'s,
 * as both sit below Music's Basics.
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

internal class VisualSettingsController(
    private val vizStateStore: VizStateStore,
    private val host: Host,
    /**
     * A look as a user without Advanced Customization may apply it over the live params: its Basics,
     * with every Pro control left as it is ([basicsOfLook] in the app).
     */
    private val freeLook: (current: SceneParams, look: SceneParams) -> SceneParams,
    /** A look with the live params' input preferences kept ([SceneParams.keepingInputsOf] in the app). */
    private val keepInputs: (look: SceneParams, current: SceneParams) -> SceneParams = SceneParams::keepingInputsOf,
    private val shaders: PresetShaders = PresetShaders.process,
    private val history: PanelHistory = PanelHistory.process,
) {
    interface Host {
        /** Settings › Visuals' blend between looks, in seconds. */
        val presetMorphSeconds: Float

        /**
         * Whether a preset's custom shader may be drawn: the Pro gate of the shader code editor,
         * `ADVANCED_CUSTOMIZATION`, which is also the gate of every control below a Basics.
         */
        val customShadersAllowed: Boolean
    }

    private val state get() = vizStateStore.state

    private val _morphFade = MutableSharedFlow<Float>(extraBufferCapacity = 4)
    val morphFade: SharedFlow<Float> = _morphFade

    fun selectScene(sceneId: String) {
        vizStateStore.committedSceneId = null
        state.update { it.onStyle(sceneId) }
        vizStateStore.persist()
    }

    /**
     * Shows [sceneId] on the stage without choosing it (the Styles grid's tap). The first preview
     * remembers the chosen style; later ones just swap what is shown.
     */
    fun previewScene(sceneId: String) {
        if (vizStateStore.committedSceneId == null) vizStateStore.committedSceneId = state.value.sceneId
        state.update { it.onStyle(sceneId) }
    }

    /**
     * The style the user has chosen: the one on screen, or, while another is previewed, the one
     * the preview will fall back to. Entitlement checks read this, not the stage: a Pro style is
     * allowed on the stage as a preview, and must not be mistaken for a choice the user may not keep.
     */
    val chosenSceneId: String get() = vizStateStore.committedSceneId ?: state.value.sceneId

    /**
     * The grid was left (Customize, Presets, another tab) with a preview up. A tapped card is what
     * people mean as their pick, so the shown style becomes the chosen one if [mayKeep] allows it;
     * only a locked Pro preview falls back. Reverting here used to throw the pick away the moment
     * Customize opened, and the scene rebuild landed under the first macro turn, back on the old
     * (on a fresh install, the default) style.
     */
    fun leavePreview(mayKeep: (String) -> Boolean) {
        val chosen = vizStateStore.committedSceneId ?: return
        vizStateStore.committedSceneId = null
        val next = sceneAfterPreview(state.value.sceneId, chosen, mayKeep)
        state.update { it.onStyle(next) }
        vizStateStore.persist()
    }

    fun setReactivity(
        attack: Float,
        decay: Float,
    ) {
        state.update { it.copy(attack = attack, decay = decay) }
        vizStateStore.persist()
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

    /**
     * Puts the look of [before] back: its style, every control, every style's knobs and Rise and Fall
     * ([PlayerSession.randomizeEverything]'s Undo).
     */
    fun restoreLook(before: VizUiState) {
        vizStateStore.committedSceneId = null
        state.update {
            it.copy(
                sceneId = before.sceneId,
                params = before.params,
                styleKnobs = before.styleKnobs,
                attack = before.attack,
                decay = before.decay,
            )
        }
        vizStateStore.persist()
    }

    fun reportShaderError(error: String?) {
        state.update { it.copy(shaderError = error) }
    }

    fun setTransitionId(id: String) {
        state.update { it.copy(transitionId = id) }
        vizStateStore.persist()
    }

    fun setTransitionDuration(seconds: Float) {
        state.update { it.copy(transitionDurationSec = seconds) }
        vizStateStore.persist()
    }

    /**
     * The entitlement as it stands now, told on every change. Without Advanced Customization no
     * preset's shader stays in the table: a trial that ran out or a refund takes them all back.
     */
    fun onCustomShaderAccess(allowed: Boolean) {
        if (!allowed) shaders.revoke()
    }

    /** Puts [preset]'s look up; true when that changed the params and so recorded an undo step. */
    fun applyPreset(preset: Preset): Boolean {
        // Read once, here: the entitlement is enforced where the look is applied, whoever asked.
        val advanced = host.customShadersAllowed
        // A preset is a choice: it ends any style preview rather than being saved under it.
        vizStateStore.committedSceneId = null
        val before = state.value
        // The shader goes out before the look it belongs to: the engine builds its style once, with it in place.
        if (!advanced) shaders.revoke()
        shaders.put(shaderApplyFor(preset, advanced))
        // The glide too, but right before: the engine starts it on the next frame, whether or not the look is there.
        emitPresetMorph()
        state.update { shown ->
            val now = shown.onStyle(preset.sceneId)
            val (attack, decay) = reactivityToApply(preset, now.attack to now.decay, advanced)
            now.copy(
                params = keepInputs(lookToApply(preset.params, now.params, advanced, freeLook), now.params),
                attack = attack,
                decay = decay,
            )
        }
        val changed = state.value.params != before.params
        if (changed) history.record(before.params, before.sceneId, discrete = true)
        vizStateStore.persist()
        return changed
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
