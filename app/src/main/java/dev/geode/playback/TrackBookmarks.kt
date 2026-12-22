package dev.geode.playback

import androidx.media3.common.Player
import dev.geode.data.BookmarkStore
import dev.geode.engine.bridge.GeodeNative
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Keeps a long track's bookmark current while it plays, and seeks to it when the track starts.
 * [PlaybackSession] owns it, so a track played from Android Auto or a headset with the app closed is
 * remembered and resumed too, and only one seek is ever made.
 */
internal class TrackBookmarks(
    private val player: Player,
    private val store: BookmarkStore,
    private val scope: CoroutineScope,
    private val rules: Rules = NativeRules,
    private val enabled: () -> Boolean,
) : Player.Listener {
    /** Native's (`core/audio/dsp/TrackBookmark`); a seam so a JVM test needs no native library. */
    interface Rules {
        fun verdict(
            positionMs: Long,
            durationMs: Long,
        ): Int

        fun resumesFrom(positionMs: Long): Boolean
    }

    private var resumedUri: String? = null
    private var ticker: Job? = null

    // The track first: a pause that comes with it is then saved at the bookmark, not at the start, which clears it.
    override fun onEvents(
        player: Player,
        events: Player.Events,
    ) {
        if (events.contains(Player.EVENT_MEDIA_ITEM_TRANSITION)) onTrackStarted()
        if (events.contains(Player.EVENT_IS_PLAYING_CHANGED)) onPlaying(player.isPlaying)
    }

    fun onTrackStarted() {
        val uri = currentUri() ?: return
        if (uri == resumedUri) return
        resumedUri = uri
        if (!enabled()) return
        val position = store.positionFor(uri) ?: return
        if (rules.resumesFrom(player.currentPosition)) player.seekTo(position)
    }

    /** Paused or stopped: the position is written now, so the slower tick loses nothing. */
    fun onPlaying(playing: Boolean) {
        if (playing) {
            startTicker()
        } else {
            stopTicker()
            save()
        }
    }

    /** Before the player is released: the position of a track still playing. */
    fun release() {
        val playing = ticker != null
        stopTicker()
        if (playing) save()
    }

    private fun startTicker() {
        if (ticker?.isActive == true) return
        ticker =
            scope.launch {
                while (isActive) {
                    delay(SAVE_EVERY_MS)
                    save()
                }
            }
    }

    private fun stopTicker() {
        ticker?.cancel()
        ticker = null
    }

    private fun save() {
        if (!enabled()) return
        val uri = currentUri() ?: return
        val position = player.currentPosition
        when (rules.verdict(position, player.duration)) {
            GeodeNative.BOOKMARK_SAVE -> store.save(uri, position)
            GeodeNative.BOOKMARK_CLEAR -> store.clear(uri)
        }
    }

    private fun currentUri(): String? =
        player.currentMediaItem
            ?.localConfiguration
            ?.uri
            ?.toString()

    private object NativeRules : Rules {
        override fun verdict(
            positionMs: Long,
            durationMs: Long,
        ) = GeodeNative.bookmarkVerdict(positionMs, durationMs)

        override fun resumesFrom(positionMs: Long) = GeodeNative.bookmarkResumesFrom(positionMs)
    }

    internal companion object {
        const val SAVE_EVERY_MS = 20_000L
    }
}
