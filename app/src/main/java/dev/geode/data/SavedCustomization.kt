package dev.geode.data

import dev.geode.data.prefs.BackupClass
import dev.geode.data.prefs.PrefKey
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys

/**
 * What the Customize module saved while the app had one: the style knobs, the waves, envelopes and reactions, the user's
 * own knobs, the controls to keep, the layer, the palettes laid over each other, the transition and the panel's open
 * groups. Nothing draws these now. They stay on the phone, and in a backup, as they are.
 */
object SavedCustomization {
    const val KEY_REACTIONS = "reactions"
    const val KEY_REACTIONS_UNREAD = "reactions_unread"

    val PREF_KEYS: List<PrefKey> =
        prefKeys(GeodePrefsFiles.VIZ) {
            portable(PrefType.STRING, "style_knobs", "transition_id")
            portable(PrefType.FLOAT, "transition_duration_sec")
        } +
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
