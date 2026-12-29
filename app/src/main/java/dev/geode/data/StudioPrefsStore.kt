package dev.geode.data

import android.content.SharedPreferences
import androidx.core.content.edit
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys

/** Whether a finished render is listed in My videos: always, asked before each single render, or never. */
enum class RenderListing { ALWAYS, ASK, NEVER }

/**
 * Studio's own small memory, kept across restarts.
 *
 * [lastTab] is the Studio tab the user was last on, so Studio opens where they left it (Render or
 * My videos; an "EDIT" saved before Edit was removed reads as Render, in `StudioSection.fromName`).
 * It is stored as the tab's name, never its position, so reordering the tabs
 * cannot restore onto a different one; an unknown or missing name means "first visit" and the
 * caller falls back to Render. It is a plain string because `data` may not name the UI's own
 * `StudioSection` type.
 *
 * [renderListing] says whether a finished render is listed in My videos. It is, unless the user chose otherwise in
 * Settings › Export: Render used to ask before every video, and "Just the video" there meant one nobody found again.
 * An answer kept from then ("don't ask again") still stands.
 *
 * [renderLyrics] says whether a render shows the song's timed lyrics over the picture (Studio › Render). Off unless
 * the user turned it on; the live picture has its own switch ([VisualsSettings.lyrics]).
 */
class StudioPrefsStore(
    private val prefs: SharedPreferences,
) {
    fun lastTab(): String? = prefs.getString(KEY_TAB, null)

    fun saveLastTab(tab: String) = prefs.edit { putString(KEY_TAB, tab) }

    fun renderListing(): RenderListing =
        when {
            prefs.getBoolean(KEY_ASK, false) -> RenderListing.ASK
            prefs.getBoolean(KEY_KEEP, true) -> RenderListing.ALWAYS
            else -> RenderListing.NEVER
        }

    fun saveRenderListing(listing: RenderListing) =
        prefs.edit {
            putBoolean(KEY_ASK, listing == RenderListing.ASK)
            putBoolean(KEY_KEEP, listing != RenderListing.NEVER)
        }

    fun renderLyrics(): Boolean = prefs.getBoolean(KEY_LYRICS, false)

    fun saveRenderLyrics(on: Boolean) = prefs.edit { putBoolean(KEY_LYRICS, on) }

    internal companion object {
        const val KEY_TAB = "studio_last_tab"
        const val KEY_KEEP = "studio_keep_as_project"
        const val KEY_ASK = "studio_keep_ask"
        const val KEY_LYRICS = "studio_render_lyrics"

        val PREF_KEYS =
            prefKeys(GeodePrefsFiles.GENERAL) {
                portable(PrefType.STRING, KEY_TAB)
                portable(PrefType.BOOLEAN, KEY_KEEP)
                portable(PrefType.BOOLEAN, KEY_ASK)
                portable(PrefType.BOOLEAN, KEY_LYRICS)
            }
    }
}
