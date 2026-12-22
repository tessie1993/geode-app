package dev.geode.playback

import android.content.Context
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import dev.geode.billing.ProSnapshot
import dev.geode.data.AutoDirectorStore
import dev.geode.data.SongAnalyser
import dev.geode.geodeContainer
import dev.geode.pro.FeatureGate
import dev.geode.pro.ProFeature
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Tells the auto-director (core/viz/Director, through [AutoDirectorStore]) when a new play starts and,
 * while playing, how far in it is, so the free taste can end after its minute. While the director is on, each new
 * track goes to [SongAnalyser], and the player's place in it to native, at every change and once a second. The entitlement is read
 * with [ProSnapshot] like Cast does, at each new play and play/pause, and on a tick only while
 * the taste can still end (switch on, not Pro): a buyer's ticks never re-run the purchase signature check,
 * and a purchase still reaches the next tick. Listener callbacks and the ticker run on the main thread.
 */
class AutoDirectorFeed(
    private val context: Context,
    private val player: Player,
    private val scope: CoroutineScope,
) : Player.Listener {
    private val store = context.geodeContainer.autoDirector
    private val songs = context.geodeContainer.songAnalyser
    private var ticker: Job? = null
    private var gate: FeatureGate = ProSnapshot.gate(context)

    private val directing: Job

    init {
        store.newPlay(gate)
        store.onPlaying(player.isPlaying, gate)
        if (player.isPlaying) startTicker()
        directing = scope.launch { store.enabled.collect { playSong() } }
    }

    override fun onMediaItemTransition(
        mediaItem: MediaItem?,
        reason: Int,
    ) {
        gate = ProSnapshot.gate(context)
        store.newPlay(gate)
        playSong()
    }

    // A seek, or the player's step into the next track: told as the next track's, never as a place in the last one.
    override fun onPositionDiscontinuity(
        oldPosition: Player.PositionInfo,
        newPosition: Player.PositionInfo,
        reason: Int,
    ) {
        songs.track(player.currentMediaItem?.localConfiguration?.uri)
        tellSong()
    }

    override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) = tellSong()

    override fun onIsPlayingChanged(isPlaying: Boolean) {
        gate = ProSnapshot.gate(context)
        store.onPlaying(isPlaying, gate)
        tellSong()
        if (isPlaying) startTicker() else stopTicker()
    }

    fun release() {
        directing.cancel()
        stopTicker()
        songs.track(null)
        songs.play(null, 0L, null)
    }

    /** The track playing goes to be analysed, or none while the director is off: nothing would use it. */
    private fun playSong() {
        val playing = player.currentMediaItem?.localConfiguration?.uri
        songs.track(playing)
        val track = playing.takeIf { store.enabled.value }
        val next = player.nextMediaItemIndex.takeIf { it != C.INDEX_UNSET }?.let { player.getMediaItemAt(it).localConfiguration?.uri }
        songs.play(track, player.duration.coerceAtLeast(0L), next)
        tellSong()
    }

    private fun tellSong() = songs.tell(player.currentPosition, player.isPlaying, player.playbackParameters.speed)

    private fun startTicker() {
        if (ticker?.isActive == true) return
        ticker =
            scope.launch {
                while (isActive) {
                    if (store.enabled.value && !gate.allows(ProFeature.AUTO_DIRECTOR)) {
                        gate = ProSnapshot.gate(context)
                    }
                    store.onPosition(player.currentPosition, gate)
                    tellSong()
                    delay(TICK_MS)
                }
            }
    }

    private fun stopTicker() {
        ticker?.cancel()
        ticker = null
    }

    private companion object {
        const val TICK_MS = 1_000L
    }
}
