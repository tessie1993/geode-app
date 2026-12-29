package dev.geode.ui

import dev.geode.data.LookKnobs
import dev.geode.data.Preset
import dev.geode.data.VizStateStore
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.TouchNative
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.update

internal class VisualSettingsController(
    private val vizStateStore: VizStateStore,
    private val host: Host,
    private val knobs: LookKnobs,
    private val history: LookHistory = LookHistory.process,
) {
    interface Host {
        /** Settings › Visuals' blend between looks, in seconds. */
        val presetMorphSeconds: Float
    }

    private val state get() = vizStateStore.state

    private val _morphFade = MutableSharedFlow<Float>(extraBufferCapacity = 4)
    val morphFade: SharedFlow<Float> = _morphFade

    /**
     * Chooses style [sceneId], as it is built, its knobs where they were left. For the style that is up, that is the way back
     * from a changed look, its knobs included. [keepsKnobs]: nobody asked for that style by hand (Auto, a playlist), so even
     * then its knobs stay.
     */
    fun selectScene(
        sceneId: String,
        keepsKnobs: Boolean = false,
    ) {
        val again = !keepsKnobs && chosenLook.sceneId == sceneId
        putUp {
            val up = it.onStyle(sceneId)
            if (again) up.copy(styleKnobs = knobs.reset(up.styleKnobs, sceneId)) else up
        }
    }

    /** Puts another look up as the user's choice, which ends a preview. Undo goes back to the look they had. */
    private fun putUp(look: (VizUiState) -> VizUiState) {
        val left = chosenLook
        vizStateStore.committed = null
        state.update(look)
        if (!state.value.showsLookOf(left)) history.record(left.params, left.sceneId, left.styleKnobs, discrete = true)
        vizStateStore.persist()
    }

    /**
     * Shows [sceneId] on the stage without choosing it (the Styles grid's tap). The first preview
     * remembers the chosen look; later ones just swap what is shown.
     */
    fun previewScene(sceneId: String) {
        val chosen = chosenLook.also { vizStateStore.committed = it }
        state.update { if (sceneId == chosen.sceneId) it.withLookOf(chosen) else it.onStyle(sceneId) }
    }

    /**
     * The style the user has chosen: the one on screen, or, while another is previewed, the one
     * the preview will fall back to. Entitlement checks read this, not the stage: a Pro style is
     * allowed on the stage as a preview, and must not be mistaken for a choice the user may not keep.
     */
    val chosenSceneId: String get() = chosenLook.sceneId

    private val chosenLook: VizUiState get() = vizStateStore.committed ?: state.value

    /**
     * The grid was left (Presets, another tab) with a preview up. A tapped card is what
     * people mean as their pick, so the shown style becomes the chosen one if [mayKeep] allows it;
     * only a locked Pro preview falls back, to the chosen look as it was.
     */
    fun leavePreview(mayKeep: (String) -> Boolean) {
        val chosen = vizStateStore.committed ?: return
        val shown = state.value
        putUp { if (mayKeep(shown.sceneId)) it else it.withLookOf(chosen) }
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
        // A pinch on a preview goes with the preview.
        if (vizStateStore.committed == null) history.record(p, state.value.sceneId, state.value.styleKnobs, discrete = false)
        state.update { it.copy(params = next) }
        vizStateStore.persist()
    }

    /**
     * Turns one knob of [styleId] to [value]. Nothing once another style is up: Auto can change it under a finger, and the
     * turn was meant for the one that left.
     */
    fun turnKnob(
        styleId: String,
        knobId: String,
        value: Float,
    ) {
        if (state.value.sceneId == styleId) putKnobs(knobs.turn(state.value.styleKnobs, styleId, knobId, value), discrete = false)
    }

    /** Puts the eight knobs of the style on screen back at rest. False when they were. */
    fun resetKnobs(): Boolean = putKnobs(knobs.reset(state.value.styleKnobs, state.value.sceneId), discrete = true)

    private fun putKnobs(
        text: String,
        discrete: Boolean,
    ): Boolean {
        val was = state.value
        if (text == was.styleKnobs) return false
        // On a preview it goes with the preview, as a pinch does.
        if (vizStateStore.committed == null) history.record(was.params, was.sceneId, was.styleKnobs, discrete)
        state.update { it.copy(styleKnobs = text) }
        vizStateStore.persist()
        return true
    }

    /**
     * Puts back the look before the last change, on the style it was made on; one whose style [mayKeep] refuses is
     * passed over. While a preview is up, that look is the chosen one.
     */
    fun undoLook(mayKeep: (String) -> Boolean) {
        if (vizStateStore.committed != null) return leavePreview { false }
        val back = generateSequence(history::undo).firstOrNull { mayKeep(it.style) } ?: return
        state.update { it.onStyle(back.style).copy(params = back.params, styleKnobs = back.knobs) }
        vizStateStore.persist()
    }

    /** Puts the look of [before] back: its style and everything set on it ([PlayerSession.randomizeEverything]'s Undo). */
    fun restoreLook(before: VizUiState) = putUp { it.withLookOf(before) }

    fun reportShaderError(error: String?) {
        state.update { it.copy(shaderError = error) }
    }

    /**
     * Puts [preset]'s look up whole: its style, its params, its attack and decay, and its knobs, which rest where the preset
     * has none. [keepsKnobs]: nobody picked it by hand (Auto, a playlist, the dice), so a preset without knobs of its own
     * leaves those of the style as they are.
     */
    fun applyPreset(
        preset: Preset,
        keepsKnobs: Boolean = false,
    ) {
        // Right before the look: the engine starts the glide on the next frame, whether or not the look is there.
        emitPresetMorph()
        putUp {
            it.onStyle(preset.sceneId).copy(
                params = preset.params,
                attack = preset.attack,
                decay = preset.decay,
                styleKnobs =
                    if (keepsKnobs && preset.knobs.isEmpty()) {
                        it.styleKnobs
                    } else {
                        knobs.put(it.styleKnobs, preset.sceneId, preset.knobs)
                    },
            )
        }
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
