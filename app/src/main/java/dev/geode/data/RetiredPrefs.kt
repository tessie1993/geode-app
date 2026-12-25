package dev.geode.data

import dev.geode.data.prefs.BackupClass
import dev.geode.data.prefs.PrefKey
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys

/**
 * Keys no build reads or writes any more, on record so nothing takes a name an older install still holds. They stay
 * on the phone as they are; a new backup leaves them out, and an older one that holds them restores without them
 * (core/backup/Backup.cpp).
 */
object RetiredPrefs {
    /** The prefs file of `locked_params` alone. */
    const val MODULATION = "geode-mod"

    val PREF_KEYS: List<PrefKey> =
        prefKeys(GeodePrefsFiles.VIZ) {
            retired(PrefType.STRING, "style_knobs", "transition_id", backup = BackupClass.DEVICE)
            retired(PrefType.FLOAT, "transition_duration_sec", backup = BackupClass.DEVICE)
        } +
            prefKeys(MODULATION) { retired(PrefType.STRING_SET, "locked_params", backup = BackupClass.DEVICE) } +
            prefKeys(GeodePrefsFiles.GENERAL) {
                retired(PrefType.STRING, "lfos", "adsrs", "reactions", "reactions_unread", backup = BackupClass.DEVICE)
                retired(PrefType.STRING, "macro_bank", "macro_knobs", "macro_presets", backup = BackupClass.DEVICE)
                retired(PrefType.STRING, "customize_layer", "customize_tab", backup = BackupClass.DEVICE)
                retired(PrefType.STRING, "palette_stack", "gui_knob_size", backup = BackupClass.DEVICE)
                retired(PrefType.INT, "reactions_hand", "macro_locks", backup = BackupClass.DEVICE)
                retired(PrefType.STRING_SET, "customize_open_groups", backup = BackupClass.DEVICE)
            }
}
