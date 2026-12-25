package dev.geode.ui

import dev.geode.data.Preset
import dev.geode.data.VizStateStore
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.TouchNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.update

internal class VisualSettingsController(
    private val vizStateStore: VizStateStore,
    private val host: Host,
    /** A look with the live params' input preferences kept ([SceneParams.keepingInputsOf] in the app). */
    private val keepInputs: (look: SceneParams, current: SceneParams) -> SceneParams = SceneParams::keepingInputsOf,
    private val history: LookHistory = LookHistory.process,
) {
    interface Host {
        /** Settings › Visuals' blend between looks, in seconds. */
        val presetMorphSeconds: Float
    }

    private val state get() = vizStateStore.state

    private val _morphFade = MutableSharedFlow<Float>(extraBufferCapacity = 4)
    val morphFade: SharedFlow<Float> = _morphFade

    fun selectScene(sceneId: String) {
        vizStateStore.committed = null
        state.update { it.onStyle(sceneId) }
        vizStateStore.persist()
    }

    /**
     * Shows [sceneId] on the stage without choosing it (the Styles grid's tap). The first preview
     * remembers the chosen look; later ones just swap what is shown.
     */
    fun previewScene(sceneId: String) {
        val chosen = vizStateStore.committed ?: state.value.also { vizStateStore.committed = it }
        state.update { if (sceneId == chosen.sceneId) it.withLookOf(chosen) else it.onStyle(sceneId) }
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
        if (!mayKeep(state.value.sceneId)) state.update { it.withLookOf(chosen) }
        vizStateStore.persist()
    }

    /**
     * A pinch and twist on the visual move the real Zoom and Rotation params, not a view-only
     * transform, so a gesture is kept in presets. The maths and the clamp to each
     * param's range are native (`core/viz/TouchTransform`).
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
        setParams(next)
    }

    /** Puts back the look before the last change Undo covers, if there is one. */
    fun undoLook() {
        setParams(history.undo(state.value.sceneId) ?: return)
    }

    private fun setParams(params: SceneParams) {
        state.update { it.copy(params = params) }
        vizStateStore.persist()
    }

    /** Puts the look of [before] back: its style and everything set on it ([PlayerSession.randomizeEverything]'s Undo). */
    fun restoreLook(before: VizUiState) {
        vizStateStore.committed = null
        state.update { it.withLookOf(before) }
        vizStateStore.persist()
    }

    fun reportShaderError(error: String?) {
        state.update { it.copy(shaderError = error) }
    }

    /** Puts [preset]'s look up whole: its style, its params, and its attack and decay. */
    fun applyPreset(preset: Preset) {
        // A preset is a choice: it ends any style preview rather than being saved under it.
        vizStateStore.committed = null
        val before = state.value
        // Right before the look: the engine starts the glide on the next frame, whether or not the look is there.
        emitPresetMorph()
        state.update { shown ->
            val now = shown.onStyle(preset.sceneId)
            now.copy(params = keepInputs(preset.params, now.params), attack = preset.attack, decay = preset.decay)
        }
        if (state.value.params != before.params) history.record(before.params, before.sceneId, discrete = true)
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
