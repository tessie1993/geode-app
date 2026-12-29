package dev.geode.playback

import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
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

    /** The length of the track last seen playing or moved in: once the player has moved on it answers for the next one only. */
    private var known: Pair<String, Long>? = null
    private var ticker: Job? = null

    // The track first: a pause that comes with it is then saved at the bookmark, not at the start, which clears it.
    override fun onEvents(
        player: Player,
        events: Player.Events,
    ) {
        if (events.contains(Player.EVENT_MEDIA_ITEM_TRANSITION)) onTrackStarted()
        if (events.contains(Player.EVENT_IS_PLAYING_CHANGED)) onPlaying(player.isPlaying)
    }

    // Before onEvents, with the place the old track was left at. A track that ran to its end has no place to come
    // back to: the last tick was up to twenty seconds short of it, and its bookmark would start the next play there.
    @OptIn(UnstableApi::class)
    override fun onPositionDiscontinuity(
        oldPosition: Player.PositionInfo,
        newPosition: Player.PositionInfo,
        reason: Int,
    ) {
        val left = uriOf(oldPosition.mediaItem) ?: return
        if (!enabled()) return
        if (reason == Player.DISCONTINUITY_REASON_AUTO_TRANSITION) {
            store.clear(left)
        } else if (oldPosition.mediaItemIndex != newPosition.mediaItemIndex || left != uriOf(newPosition.mediaItem)) {
            val (uri, durationMs) = known ?: return
            if (uri == left) keep(left, oldPosition.positionMs, durationMs)
        } else {
            // Moved while paused, maybe in a track that never played.
            noteLength()
        }
    }

    fun onTrackStarted() {
        val uri = currentUri() ?: return
        // Playing on from the track before, nothing says that this one plays.
        noteLength()
        if (uri == resumedUri) return
        resumedUri = uri
        if (!enabled()) return
        val position = store.positionFor(uri) ?: return
        if (rules.resumesFrom(player.currentPosition)) player.seekTo(position)
    }

    /** Paused or stopped: the position is written now, so the slower tick loses nothing. */
    fun onPlaying(playing: Boolean) {
        if (playing) {
            noteLength()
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
        noteLength()
        keep(uri, player.currentPosition, player.duration)
    }

    private fun noteLength() {
        val uri = currentUri() ?: return
        known = uri to player.duration
    }

    private fun keep(
        uri: String,
        positionMs: Long,
        durationMs: Long,
    ) {
        when (rules.verdict(positionMs, durationMs)) {
            GeodeNative.BOOKMARK_SAVE -> store.save(uri, positionMs)
            GeodeNative.BOOKMARK_CLEAR -> store.clear(uri)
        }
    }

    private fun currentUri(): String? = uriOf(player.currentMediaItem)

    private fun uriOf(item: MediaItem?): String? = item?.localConfiguration?.uri?.toString()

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
