package dev.geode.data

import android.content.ContentResolver
import android.content.SharedPreferences
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys
import dev.geode.model.SceneParams

/**
 * The look as the app last saved it (#345), for the surfaces that run without the app's session: the
 * Cast. It reads the same keys the session writes (`data/VizStateStore` for the
 * style, params and transition; [SoundInputSettingsCodec] for Settings › Audio, [SystemMotion] for reduce motion),
 * so those surfaces can never draw a look the app does not.
 *
 * Here and not in `ui`, so `cast/` reads it without crossing the layer rule.
 * The background image is not loaded yet: it needs a decode at the surface's size, which only the
 * live stage does today.
 */
class LookStore(
    private val prefsFiles: GeodePrefsFiles,
    private val resolver: ContentResolver,
) : LookSource {
    override fun current(): LookSnapshot {
        val viz = prefsFiles.viz
        val live = savedLook(viz)
        val defaults = LookSnapshot()
        return LookSnapshot(
            sceneId = live?.sceneId ?: defaults.sceneId,
            params = live?.params ?: defaults.params,
            soundTuning = SoundInputSettingsCodec.readSoundTuning(prefsFiles.general),
            reducedMotion = SystemMotion.isReduced(resolver),
            transitionId = viz.getString(KEY_TRANSITION_ID, null) ?: defaults.transitionId,
            transitionMs =
                if (viz.contains(KEY_TRANSITION_DURATION_SEC)) {
                    (viz.getFloat(KEY_TRANSITION_DURATION_SEC, 0f) * MS_PER_SECOND).toLong()
                } else {
                    defaults.transitionMs
                },
        )
    }

    internal companion object {
        // The session's keys (VizStateStore writes them); one spelling, here below `ui`.
        const val KEY_LIVE_LOOK = "live_look"
        const val KEY_TRANSITION_ID = "transition_id"
        const val KEY_TRANSITION_DURATION_SEC = "transition_duration_sec"
        private const val MS_PER_SECOND = 1000

        val PREF_KEYS =
            prefKeys(GeodePrefsFiles.VIZ) {
                portable(PrefType.STRING, KEY_LIVE_LOOK, KEY_TRANSITION_ID)
                portable(PrefType.FLOAT, KEY_TRANSITION_DURATION_SEC)
            }

        /**
         * The look the session last wrote. Before its first write without Customize it is the style the app was left on,
         * as that style is built: the edited look stays in [SavedCustomization] and is not drawn.
         */
        fun savedLook(viz: SharedPreferences): Preset? {
            viz.getString(KEY_LIVE_LOOK, null)?.let { return readLook(it) }
            val left = viz.getString(SavedCustomization.KEY_LIVE_STATE, null)?.let(::readLook) ?: return null
            return Preset(left.name, left.sceneId, NativeLookDefaults.attack, NativeLookDefaults.decay, null, SceneParams.DEFAULT)
        }

        private fun readLook(json: String): Preset? = runCatching { PresetStore.fromJson(json) }.getOrNull()
    }
}
