package dev.geode.playback

import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Counts how long each track was listened to, for as long as the player lives. It used to be the UI
 * session's poll, which missed everything played from the notification, a headset or Android Auto with the
 * app closed; [PlaybackSession] owns it, as it does [PlayRecorder], so it is counted once whoever holds the
 * player. Callbacks and the tick run on the main thread.
 *
 * Native parses and rewrites the whole history on every listen added, so [batch] gathers the ticks and adds
 * them in memory every few seconds. The disk is written at a track change, a pause, a stop, when the app
 * goes to the background ([flush]), and every [ListenBatch.DISK_INTERVAL_MS] of playing in between.
 */
internal class ListenTime(
    private val batch: ListenBatch,
    private val scope: CoroutineScope,
    /** The track sounding now, or null while nothing plays. */
    private val playingUri: () -> String?,
    private val clock: () -> Long = System::currentTimeMillis,
) : Player.Listener {
    private var countedToMs = 0L
    private var uri: String? = null
    private var ticker: Job? = null

    override fun onMediaItemTransition(
        mediaItem: MediaItem?,
        reason: Int,
    ) = count()

    override fun onIsPlayingChanged(isPlaying: Boolean) {
        count()
        if (isPlaying) startTicker() else stopTicker()
    }

    /** Everything heard so far goes to the history and to disk. */
    fun flush() {
        count()
        batch.commit()
    }

    fun release() {
        stopTicker()
        flush()
    }

    private fun count() {
        val now = clock()
        val was = uri
        val heardMs = now - countedToMs
        if (was != null && heardMs in 1..MAX_TICK_MS) batch.add(was, heardMs)
        countedToMs = now
        uri = playingUri()
        if (was != null && uri != was) batch.commit()
    }

    private fun startTicker() {
        if (ticker?.isActive == true) return
        ticker =
            scope.launch {
                while (isActive) {
                    delay(TICK_MS)
                    count()
                }
            }
    }

    private fun stopTicker() {
        ticker?.cancel()
        ticker = null
    }

    internal companion object {
        const val TICK_MS = 1_000L

        /** A longer gap between two counts is the clock being set or the process frozen, not listening. */
        const val MAX_TICK_MS = 5_000L
    }
}
