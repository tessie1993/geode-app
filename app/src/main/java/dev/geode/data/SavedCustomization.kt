package dev.geode.data

import dev.geode.data.prefs.BackupClass
import dev.geode.data.prefs.PrefKey
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys

/**
 * What the Customize module saved while the app had one: the look as it was edited, the knobs, the waves, envelopes and
 * reactions, the controls to keep, the layer, the palettes laid over each other, and the panel's open groups. Nothing reads or writes these now. They stay
 * on the phone, and in a backup, as they are, for the module that takes its place.
 *
 * The one exception is the style in [KEY_LIVE_STATE], which [LookStore.savedLook] reads on the first start without
 * Customize, so the app opens on the style it was left on.
 */
object SavedCustomization {
    const val KEY_LIVE_STATE = "live_state"
    const val KEY_REACTIONS = "reactions"
    const val KEY_REACTIONS_UNREAD = "reactions_unread"

    val PREF_KEYS: List<PrefKey> =
        prefKeys(GeodePrefsFiles.VIZ) { portable(PrefType.STRING, KEY_LIVE_STATE) } +
            prefKeys(GeodePrefsFiles.MODULATION) { portable(PrefType.STRING_SET, "locked_params") } +
            prefKeys(GeodePrefsFiles.GENERAL) {
                portable(PrefType.STRING, "lfos", "adsrs", KEY_REACTIONS, KEY_REACTIONS_UNREAD, "macro_bank", "customize_layer")
                portable(PrefType.STRING, "palette_stack", "gui_knob_size")
                portable(PrefType.INT, "reactions_hand")
                // The first six knobs' keys; core/backup/Backup.cpp files them device-local.
                retired(PrefType.STRING, "macro_knobs", "macro_presets", backup = BackupClass.DEVICE)
                retired(PrefType.INT, "macro_locks", backup = BackupClass.DEVICE)
                // Screen memory: a backup leaves these out.
                state(PrefType.STRING_SET, "customize_open_groups")
                state(PrefType.STRING, "customize_tab")
            }
}
