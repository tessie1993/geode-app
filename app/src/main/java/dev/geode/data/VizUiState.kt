package dev.geode.data

import dev.geode.model.SceneParams
import dev.geode.model.StyleKnobs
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
    /** The style knobs of the styles not on screen; [sceneId]'s own are in [params]. */
    val styleKnobs: StyleKnobs = StyleKnobs.NONE,
    val vizPlaylist: List<VizPlaylistEntry> = emptyList(),
    val vizPlaylistEnabled: Boolean = false,
    val vizPlaylistIntervalSec: Int = NativeLookDefaults.playlistTimerSec,
    /** Native's transition id (a built-in such as "fade", "random", or a gl-transitions name). */
    val transitionId: String = NativeLookDefaults.transitionId,
    val transitionDurationSec: Float = NativeLookDefaults.transitionMs / MS_PER_SECOND,
    val randomEnabled: Boolean = false,
    val randomIntervalSec: Int = NativeLookDefaults.styleTimerSec,
    val randomIncludeStyles: Boolean = true,
    val randomIncludePresets: Boolean = true,
) {
    /**
     * This state with style [id] up: every change of style is this one step. The six style knobs stay with the style
     * they were turned on and [id] comes with its own, in the same value, so no frame pairs one's style with the other's.
     */
    fun onStyle(id: String): VizUiState {
        if (id == sceneId) return this
        val left = styleKnobs.leaving(sceneId, params)
        return copy(sceneId = id, params = left.onto(params, id), styleKnobs = left.without(id))
    }
}

private const val MS_PER_SECOND = 1000f
