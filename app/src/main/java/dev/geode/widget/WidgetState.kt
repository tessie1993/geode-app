package dev.geode.widget

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import dev.geode.data.GeodePrefsFiles
import dev.geode.data.prefs.BackupClass
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.prefKeys
import dev.geode.geodeContainer
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File

/**
 * What the home-screen widget shows, written by the playback service (track, transport, progress),
 * by the app's session (the style on screen, through [WidgetStyles]) and read when the widget redraws.
 *
 * [positionMs] is a snapshot, not a clock: a widget cannot animate, so [WidgetPublisher] writes a
 * fresh one on every transport change and on its slow tick while playing, and the bar moves in
 * steps. [tick] counts those ticks; the generated visual drifts with it, which is what makes the
 * visual "periodic" without a live renderer on the home screen.
 */
data class WidgetState(
    val title: String = "",
    val artist: String = "",
    val playing: Boolean = false,
    val artPath: String? = null,
    val positionMs: Long = 0L,
    val durationMs: Long = 0L,
    val styleId: String? = null,
    val artHue: Float = NO_HUE,
    val artSpan: Float = 0f,
    val tick: Int = 0,
) {
    val hasTrack: Boolean get() = title.isNotBlank()

    /** Played share of the track, 0..1; 0 while the duration is unknown (a stream, or still preparing). */
    val progress: Float
        get() = if (durationMs > 0) (positionMs.toFloat() / durationMs).coerceIn(0f, 1f) else 0f

    companion object {
        /** [artHue] when the artwork gave no colour (none, or greyscale). */
        const val NO_HUE = -1f

        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_ART = "art"
        private const val KEY_POSITION = "position_ms"
        private const val KEY_DURATION = "duration_ms"
        private const val KEY_STYLE = "style_id"
        private const val KEY_ART_HUE = "art_hue"
        private const val KEY_ART_SPAN = "art_span"
        private const val KEY_TICK = "tick"
        private const val ART_FILE = "widget_art.png"

        internal val PREF_KEYS =
            prefKeys(GeodePrefsFiles.WIDGET) {
                cache(PrefType.STRING, KEY_TITLE, KEY_ARTIST, KEY_ART, KEY_STYLE)
                cache(PrefType.LONG, KEY_POSITION, KEY_DURATION)
                cache(PrefType.FLOAT, KEY_ART_HUE, KEY_ART_SPAN)
                cache(PrefType.INT, KEY_TICK)
                retired(PrefType.BOOLEAN, "playing", backup = BackupClass.CACHE)
            }

        // The live copy for a widget session that is already composed. Glance keeps a session's
        // composition alive between updates, so state read once in provideGlance would go stale;
        // NowPlayingWidget collects this instead, and updateAll only has to start sessions.
        private val latest = MutableStateFlow<WidgetState?>(null)

        /** Every saved state, in this process; null until the first load or save. */
        val changes: StateFlow<WidgetState?> = latest.asStateFlow()

        /** The state as last saved. Read back from disk it is paused: the player died with the process that saved it. */
        fun load(context: Context): WidgetState {
            latest.value?.let { return it.withLiveArt() }
            val prefs = context.geodeContainer.prefsFiles.widget
            val state =
                WidgetState(
                    title = prefs.getString(KEY_TITLE, "").orEmpty(),
                    artist = prefs.getString(KEY_ARTIST, "").orEmpty(),
                    artPath = prefs.getString(KEY_ART, null),
                    positionMs = prefs.getLong(KEY_POSITION, 0L),
                    durationMs = prefs.getLong(KEY_DURATION, 0L),
                    styleId = prefs.getString(KEY_STYLE, null),
                    artHue = prefs.getFloat(KEY_ART_HUE, NO_HUE),
                    artSpan = prefs.getFloat(KEY_ART_SPAN, 0f),
                    tick = prefs.getInt(KEY_TICK, 0),
                ).withLiveArt()
            latest.compareAndSet(null, state)
            return latest.value ?: state
        }

        fun save(
            context: Context,
            state: WidgetState,
        ) = save(context.geodeContainer.prefsFiles.widget, state)

        /** [save] into the widget's prefs file ([GeodePrefsFiles.widget]) as given; the schema test drives this one. */
        internal fun save(
            prefs: SharedPreferences,
            state: WidgetState,
        ) {
            latest.value = state
            prefs
                .edit()
                .putString(KEY_TITLE, state.title)
                .putString(KEY_ARTIST, state.artist)
                .putString(KEY_ART, state.artPath)
                .putLong(KEY_POSITION, state.positionMs)
                .putLong(KEY_DURATION, state.durationMs)
                .putString(KEY_STYLE, state.styleId)
                .putFloat(KEY_ART_HUE, state.artHue)
                .putFloat(KEY_ART_SPAN, state.artSpan)
                .putInt(KEY_TICK, state.tick)
                .apply()
        }

        /**
         * Loads, changes and saves in one step. Three writers share the state (the service's
         * transport, its artwork job on IO, the session's style), so each change applies to the
         * latest copy instead of overwriting another writer's field with a stale one.
         */
        fun update(
            context: Context,
            change: (WidgetState) -> WidgetState,
        ) = synchronized(this) { save(context, change(load(context))) }

        /** Writes the artwork the widget will decode; null clears it. Returns the path stored. */
        fun writeArt(
            context: Context,
            art: Bitmap?,
        ): String? {
            val file = File(context.cacheDir, ART_FILE)
            if (art == null) {
                file.delete()
                return null
            }
            val written = runCatching { file.outputStream().use { art.compress(Bitmap.CompressFormat.PNG, 100, it) } }.isSuccess
            return if (written) file.absolutePath else null
        }

        // The cache directory can be cleared under us; a missing file is no artwork.
        private fun WidgetState.withLiveArt(): WidgetState = if (artPath != null && !File(artPath).isFile) copy(artPath = null) else this
    }
}
