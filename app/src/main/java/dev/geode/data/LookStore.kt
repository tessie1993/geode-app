package dev.geode.data

import android.content.ContentResolver
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys

/**
 * The look as the app last saved it (#345), for the surfaces that run without the app's session: the
 * Cast. It reads the same keys the session writes (`data/VizStateStore` for the
 * style, its params and modulation; [SoundInputSettingsCodec] for Settings › Audio, [SystemMotion] for reduce motion),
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
        val live = prefsFiles.viz.getString(KEY_LIVE_STATE, null)?.let { runCatching { PresetStore.fromJson(it) }.getOrNull() }
        val defaults = LookSnapshot()
        return LookSnapshot(
            sceneId = live?.sceneId ?: defaults.sceneId,
            params = live?.params ?: defaults.params,
            lfos = live?.modulation.orEmpty(),
            soundTuning = SoundInputSettingsCodec.readSoundTuning(prefsFiles.general),
            reducedMotion = SystemMotion.isReduced(resolver),
        )
    }

    internal companion object {
        // The session's keys (VizStateStore writes them); one spelling, here below `ui`.
        const val KEY_LIVE_STATE = "live_state"

        val PREF_KEYS = prefKeys(GeodePrefsFiles.VIZ) { portable(PrefType.STRING, KEY_LIVE_STATE) }
    }
}
