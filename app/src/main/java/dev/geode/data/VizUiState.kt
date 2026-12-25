package dev.geode.data

import dev.geode.model.SceneParams
import dev.geode.model.VizPlaylistEntry
import dev.geode.pro.FreeTier

data class VizUiState(
    /** A fresh install (no saved live look) opens on the free showpiece, for Pro and free alike. */
    val sceneId: String = FreeTier.FIRST_STYLE_ID,
    val attack: Float = NativeLookDefaults.attack,
    val decay: Float = NativeLookDefaults.decay,
    val shaderError: String? = null,
    val presets: List<Preset> = emptyList(),
    val params: SceneParams = SceneParams.DEFAULT,
    /** The modulation matrix of the look on screen, a preset's own; "" for none. */
    val modulation: String = "",
    val vizPlaylist: List<VizPlaylistEntry> = emptyList(),
    val vizPlaylistEnabled: Boolean = false,
    val vizPlaylistIntervalSec: Int = NativeLookDefaults.playlistTimerSec,
    val randomEnabled: Boolean = false,
    val randomIntervalSec: Int = NativeLookDefaults.styleTimerSec,
    val randomIncludeStyles: Boolean = true,
    val randomIncludePresets: Boolean = true,
) {
    /**
     * This state with style [id] up as it is built: every change of style is this one step. What a preset or a pinch
     * set belongs to the look it was set on, so it does not follow to the next style.
     */
    fun onStyle(id: String): VizUiState =
        if (id == sceneId) {
            this
        } else {
            copy(
                sceneId = id,
                params = SceneParams.DEFAULT,
                modulation = "",
                attack = NativeLookDefaults.attack,
                decay = NativeLookDefaults.decay,
            )
        }

    /** This state with the look of [other] up: its style and everything set on it. */
    fun withLookOf(other: VizUiState): VizUiState =
        copy(
            sceneId = other.sceneId,
            params = other.params,
            modulation = other.modulation,
            attack = other.attack,
            decay = other.decay,
        )
}
