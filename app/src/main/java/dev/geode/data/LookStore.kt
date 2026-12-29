package dev.geode.data

import android.content.ContentResolver
import android.content.SharedPreferences
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys

/**
 * The look as the app last saved it (#345), for the surfaces that run without the app's session: the
 * Cast. It reads the same keys the session writes (`data/VizStateStore` for the
 * style and its params; [SoundInputSettingsCodec] for Settings › Audio, [SystemMotion] for reduce motion),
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
        val live = saved(prefsFiles.viz, PresetStore::fromJson)
        val defaults = LookSnapshot()
        return LookSnapshot(
            sceneId = live?.sceneId ?: defaults.sceneId,
            params = live?.params ?: defaults.params,
            soundTuning = SoundInputSettingsCodec.readSoundTuning(prefsFiles.general),
            reducedMotion = SystemMotion.isReduced(resolver),
        )
    }

    internal companion object {
        // The session's keys (VizStateStore writes them); one spelling, here below `ui`.
        const val KEY_LOOK = "look"
        const val KEY_LIVE_STATE = "live_state"

        val PREF_KEYS =
            prefKeys(GeodePrefsFiles.VIZ) {
                portable(PrefType.STRING, KEY_LOOK)
                // The look an older build saved. Only its style is read, until a look is saved under the new key.
                retired(PrefType.STRING, KEY_LIVE_STATE)
            }

        /**
         * The look saved in [prefs], [read] from its text, or null when none can be read. On an install that has saved
         * none under [KEY_LOOK] yet it is the style of [KEY_LIVE_STATE] as it is built.
         */
        fun saved(
            prefs: SharedPreferences,
            read: (text: String) -> Preset,
        ): Preset? {
            fun look(key: String) = prefs.getString(key, null)?.let { runCatching { read(it) }.getOrNull() }
            if (prefs.contains(KEY_LOOK)) return look(KEY_LOOK)
            return look(KEY_LIVE_STATE)?.let { Preset(it.name, it.sceneId, NativeLookDefaults.attack, NativeLookDefaults.decay) }
        }
    }
}
