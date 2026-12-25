package dev.geode.ui

import androidx.annotation.OptIn
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import dev.geode.playback.PlaybackEngine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Settings › Playback › Fade: pause, resume and skip fade out and back in. When to fade, and what to do
 * once a fade-out is heard, is decided here; the ramp itself is native (`geode_dsp_ramp_to`), linear in
 * dB on the samples, so it has no steps (#483). The samples run up to a sink buffer ahead of the speaker,
 * so an action after a fade-out waits the fade plus [PlaybackEngine.sinkLagMs], and a resume after
 * one of these pauses fades back in from the silence it left in that buffer.
 */
internal class PlaybackFades(
    private val scope: CoroutineScope,
    private val host: Host,
) {
    interface Host {
        val player: Player
        val fadeMs: Int

        /** The native UI fade, to full level ([audible]) or to silence, over [ms]. */
        fun rampTo(
            audible: Boolean,
            ms: Int,
        )
    }

    /** The UI fade was last sent to silence and not yet brought back. */
    private var silenced = false

    private var fadeJob: Job? = null

    /** What the fade-out in flight will do when it lands; [release] does it early. */
    private var pending: (() -> Unit)? = null

    /** [pending] while it is a pause and nothing else: play pressed again takes that back. */
    private var pause: (() -> Unit)? = null

    /** Fades to silence, then runs [then] once the faded audio has reached the speaker. */
    private fun fadeOutThen(then: () -> Unit) {
        val durationMs = host.fadeMs
        fadeJob?.cancel()
        silenced = true
        pending = then
        host.rampTo(false, durationMs)
        lateinit var self: Job
        self =
            scope.launch {
                delay(durationMs + PlaybackEngine.sinkLagMs())
                // Not [then] alone: skips asked for during the fade were added to [pending].
                val due = pending
                pending = null
                due?.invoke()
                // `then()` (skipFaded's fade-in) may have started a new fadeJob; only clear our own.
                if (fadeJob === self) fadeJob = null
            }
        fadeJob = self
    }

    private fun fadeIn() {
        fadeJob?.cancel()
        fadeJob = null
        pending = null
        silenced = false
        host.rampTo(true, host.fadeMs)
    }

    @OptIn(UnstableApi::class)
    fun togglePlayPauseFaded() {
        val player = host.player
        val earlier = pending
        if (earlier != null && earlier === pause) {
            // Another app can have paused it during the fade, so this plays it and not only fades it in.
            resume(player)
        } else if (earlier != null) {
            // Skips are on their way: what they lead to is what is paused, or played.
            pending = {
                earlier()
                if (Util.shouldShowPlayButton(player)) resume(player) else player.pause()
            }
        } else if (player.isPlaying && host.fadeMs > 0) {
            fadeOutThen { player.pause() }
            pause = pending
        } else if (player.isPlaying) {
            player.pause()
        } else {
            resume(player)
        }
    }

    @OptIn(UnstableApi::class)
    private fun resume(player: Player) {
        // Only a pause of ours left silence to fade in from. One from elsewhere (the notification, a
        // headset) left full-level audio in the sink buffer, which plays first on resume, so dipping
        // to silence after it would be a dropout, not a fade.
        if (silenced) fadeIn()
        // play() alone is a no-op once the track has ENDED (repeat off); this rewinds first.
        Util.handlePlayButtonAction(player)
    }

    fun skipFaded(action: () -> Unit) {
        val earlier = pending
        if (earlier != null) {
            // The fade-out on its way takes this one too: starting another would drop the first.
            pending = {
                earlier()
                action()
            }
            return
        }
        if (host.fadeMs <= 0 || !host.player.isPlaying) {
            action()
            return
        }
        fadeOutThen {
            action()
            fadeIn()
        }
    }

    fun ensureAudibleAfterExternalPlay() {
        if (silenced && fadeJob?.isActive != true) fadeIn()
    }

    /**
     * The session is going away while the player lives on in the service: finishes a fade-out in
     * flight now and leaves the level at full, so nothing plays on in silence with no one to undo it.
     */
    fun release() {
        fadeJob?.cancel()
        fadeJob = null
        pending?.also { pending = null }?.invoke()
        if (silenced) {
            silenced = false
            host.rampTo(true, 0)
        }
    }
}
