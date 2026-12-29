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
    /** Where the knobs of every style were left ([LookKnobs]); "" while all rest. */
    val styleKnobs: String = "",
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
     * set belongs to the look it was set on, so it does not follow to the next style. The knobs do stay: each style has its
     * own, and comes up with them where they were left.
     */
    fun onStyle(id: String): VizUiState =
        copy(
            sceneId = id,
            params = SceneParams.DEFAULT,
            attack = NativeLookDefaults.attack,
            decay = NativeLookDefaults.decay,
        )

    /** This state with the look of [other] up: its style and everything set on it. */
    fun withLookOf(other: VizUiState): VizUiState =
        copy(
            sceneId = other.sceneId,
            params = other.params,
            attack = other.attack,
            decay = other.decay,
            styleKnobs = other.styleKnobs,
        )

    /** Whether the picture is the one [other] draws. */
    fun showsLookOf(other: VizUiState): Boolean = sceneId == other.sceneId && params == other.params && styleKnobs == other.styleKnobs
}
