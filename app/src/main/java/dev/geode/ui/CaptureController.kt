package dev.geode.ui

import android.Manifest
import android.app.Application
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.projection.MediaProjection
import androidx.core.content.ContextCompat
import dev.geode.audio.CaptureEnd
import dev.geode.audio.CaptureFailure
import dev.geode.audio.NowPlayingBridge
import dev.geode.audio.PlaybackCapture
import dev.geode.audio.PlaybackCaptureService
import dev.geode.cast.CastService
import dev.geode.engine.bridge.IngestNative
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.concurrent.atomic.AtomicInteger

data class MicState(
    val active: Boolean = false,
    val failure: CaptureFailure? = null,
)

data class ExternalAudioState(
    val active: Boolean = false,
    val awaitingConsent: Boolean = false,
    val failure: CaptureFailure? = null,
    val nowPlaying: NowPlayingBridge.External? = null,
    val hasSessionAccess: Boolean = false,
    val refusedByApp: Boolean = false,
    /** Capturing, but only silence for a while: nothing plays, or the playing app blocks capture. */
    val hearingSilence: Boolean = false,
    /** Android ended the capture without the person (the screen locked, the status-bar chip): kept until they resume or stop. */
    val ended: CaptureEnd? = null,
    /** Android consented and the capture is being opened off the main thread; [awaitingConsent] stays on screen until it is. */
    val opening: Boolean = false,
) {
    /** A capture (or one about to run), or what one Android ended left behind: the player's own play or the mic replaces it. */
    val holdsSource: Boolean get() = active || opening || ended != null

    fun stopped(): ExternalAudioState =
        copy(
            active = false,
            awaitingConsent = false,
            refusedByApp = false,
            hearingSilence = false,
            ended = null,
            opening = false,
        )

    /** The capture stopped writing: [reason] is Android's when its projection went, null otherwise. */
    fun ended(reason: CaptureEnd?): ExternalAudioState =
        copy(
            active = false,
            // A capture ended while it was still opening has had its consent; a consent asked for since waits on.
            awaitingConsent = awaitingConsent && !opening,
            refusedByApp = false,
            hearingSilence = false,
            ended = reason,
            opening = false,
        )

    val refusingApp: String? get() = if (refusedByApp) nowPlaying?.appLabel else null

    /** The other app while it is the sound source and its media session answers: the transport is its, not the player's. */
    val driven: NowPlayingBridge.External? get() = nowPlaying.takeIf { active }

    /** Heard, and its session (when read) not paused. */
    val playing: Boolean get() = active && !hearingSilence && driven?.playing != false

    /** Capturing without notification access: the other app can be heard but not named or driven. */
    val sessionUnreadable: Boolean get() = active && !hasSessionAccess
}

/** A capture's outcome the app tells about wherever the person is, with a one-tap way back. */
sealed interface CaptureNotice {
    data class Ended(
        val reason: CaptureEnd,
    ) : CaptureNotice

    data class Failed(
        val failure: CaptureFailure,
    ) : CaptureNotice
}

/**
 * Sound is driving the visual, the input Auto holds on: the app's own player, the mic, or another app's capture.
 * A capture pauses the player, so the player alone would hold Auto for as long as another app is visualized.
 */
internal fun soundPlaying(
    playerPlaying: Boolean,
    external: ExternalAudioState,
    mic: MicState,
): Boolean = playerPlaying || mic.active || external.playing

/**
 * Whether the session's poll has anything to tick for: a playing player (its position, listen time, the A-B loop,
 * bookmarks), a capture running or waiting for consent (it can end on its own), or the mic (the same). A paused
 * player with no live input changes only through events, which wake the poll for one pass.
 */
internal fun pollWanted(
    playerPlaying: Boolean,
    external: ExternalAudioState,
    mic: MicState,
): Boolean = playerPlaying || mic.active || external.active || external.awaitingConsent

/**
 * The libgeode captures the controller drives, apart so a JVM test can stand in for them. The start and stop calls
 * wait for the audio server, so they run on the capture lane only; the rest are plain reads for any thread.
 */
internal interface CaptureNatives {
    fun micActive(): Boolean

    /** Opens the mic; false when the device gives no stream. */
    fun startMic(): Boolean

    fun stopMic()

    /** Another app's capture ([PlaybackCapture]). */
    val capturing: Boolean

    val quiet: Boolean

    fun startCapture(projection: MediaProjection): CaptureFailure?

    fun stopCapture()
}

private class LibgeodeCaptures(
    private val application: Application,
    ring: Long,
    private val micRing: Long,
) : CaptureNatives {
    private val playback = PlaybackCapture(ring)

    override fun micActive() = IngestNative.micActive()

    /** The mic's stream is native (`core/audio/ingest/MicInput`); this hands it the ring and the device's answers. */
    override fun startMic(): Boolean {
        // A new epoch before the first block: nothing an earlier run left in the ring is heard.
        IngestNative.pcmRingBeginEpoch(micRing)
        val audio = application.getSystemService(AudioManager::class.java)
        val rate = audio?.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)?.toIntOrNull() ?: 0
        val unprocessed = audio?.getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED) == "true"
        return IngestNative.micStart(rate, unprocessed)
    }

    /**
     * The epoch ends the mic's stream for every reader: what waited in a renderer's mix is dropped, and a paused
     * player counts as the source again.
     */
    override fun stopMic() {
        IngestNative.micStop()
        IngestNative.pcmRingBeginEpoch(micRing)
    }

    override val capturing get() = playback.active

    override val quiet get() = playback.quiet

    override fun startCapture(projection: MediaProjection) = playback.start(projection)

    override fun stopCapture() = playback.stop()
}

/**
 * Opening and closing a capture waits for the audio server (up to seconds when it is stuck), so none of it runs on
 * the main thread. One lane, in the order asked: a start and the stop after it cannot swap. The process's, not a
 * session's, because the mic and the rings are: a session's last stop runs before the next session's first start.
 */
@OptIn(ExperimentalCoroutinesApi::class)
private val captureLane: CoroutineDispatcher = Dispatchers.IO.limitedParallelism(1)

/** Main-thread methods, whose device work goes to [lane] in call order and reports back on [scope]. */
internal class CaptureController(
    private val application: Application,
    private val scope: CoroutineScope,
    capture: Long,
    /** The mic's own ring, layered over the player's natively: the mic never takes [capture]. */
    micRing: Long,
    private val host: Host,
    private val natives: CaptureNatives = LibgeodeCaptures(application, capture, micRing),
    private val io: CoroutineDispatcher = Dispatchers.IO,
    lane: CoroutineDispatcher = captureLane,
) {
    interface Host {
        /** Before another app's audio is captured; the mic never pauses the player. */
        fun pausePlayback()

        /**
         * The ring changes hands: a new epoch, and whether the player (not a capture of another app) writes
         * it. Called with false before a capture starts writing and with the new owner once one has
         * stopped, so the ring never has two writers. Runs on the capture lane, in order with both.
         */
        fun resetSound(playerOwnsRing: Boolean)

        fun setMicReactivePref(on: Boolean)

        /** The persisted "mic was on" preference, read once on [start] to restore capture. */
        val micReactivePref: Boolean
    }

    private val _micState = MutableStateFlow(MicState())

    val micState: StateFlow<MicState> = _micState

    private val nowPlayingBridge = NowPlayingBridge(application) { now -> _externalAudio.update { it.copy(nowPlaying = now) } }

    private val _externalAudio = MutableStateFlow(ExternalAudioState())

    val externalAudio: StateFlow<ExternalAudioState> = _externalAudio

    // Held until shown, not a one-shot event: the screen lock ends a capture while nothing on screen collects.
    private val _notice = MutableStateFlow<CaptureNotice?>(null)

    val notice: StateFlow<CaptureNotice?> = _notice

    fun clearNotice() {
        _notice.value = null
    }

    /** Not [scope]'s child, and never cancelled: [shutdown]'s stops still run after the session's scope has gone. */
    private val laneScope = CoroutineScope(SupervisorJob() + lane)

    /** [work] after everything asked of the lane before it, then [publish] on main unless the session has ended. */
    private fun <T> onLane(
        publish: (T) -> Unit = {},
        work: () -> T,
    ) {
        laneScope.launch {
            val result = work()
            scope.launch { publish(result) }
        }
    }

    /** What main last asked of the mic: the native stream follows it, a lane's wait behind. */
    private enum class MicRequest { CLOSED, OPENING, OPEN }

    private var mic = MicRequest.CLOSED

    /** Counts the mic's starts and stops: a start superseded before the lane reached it, or while it opened, is dropped. */
    private val micGeneration = AtomicInteger()

    /** The same for the capture of another app. */
    private val captureGeneration = AtomicInteger()

    private fun micRunning(): Boolean = mic == MicRequest.OPENING || (mic == MicRequest.OPEN && natives.micActive())

    /** The mic was stopped because the app left the screen, and comes back with it ([onForeground]). */
    private var micPausedInBackground = false

    private var inBackground = false

    /** Stops the mic. The close is always queued, behind any start still opening, so a late open is closed too. */
    private fun stopMic() {
        micGeneration.incrementAndGet()
        mic = MicRequest.CLOSED
        onLane<Unit> { natives.stopMic() }
        CastService.setMicWanted(application, false)
    }

    /**
     * The app left the screen. Live input exists to drive visuals someone is looking at, and
     * without a microphone foreground service Android gives a background app silence anyway,
     * so the native input stream is closed instead of reading zeros. The
     * preference and the on-screen state stay as they are for [onForeground] to resume.
     * A cast is still somebody looking: while it holds the microphone type the mic keeps going.
     */
    fun onBackground() {
        inBackground = true
        if (!micRunning() || CastService.micHeld.value) return
        pauseMicInBackground()
    }

    private fun pauseMicInBackground() {
        stopMic()
        micPausedInBackground = true
    }

    /** The app is back on screen: resume the mic [onBackground] stopped, unless access went meanwhile. */
    fun onForeground() {
        inBackground = false
        // Notification access is granted in system settings, so coming back is when to look again.
        notificationAccessAbsent = false
        if (!micPausedInBackground) return
        micPausedInBackground = false
        if (hasMicPermission()) setMicEnabled(true) else refreshMicState()
    }

    /**
     * Begins watching for a media projection.
     *
     * Deliberately not an `init` block. [MediaProjectionHolder.projection] is a process-global
     * StateFlow that outlives a [PlayerSession], so a projection can already be live when one is
     * built; collecting it on `Dispatchers.Main.immediate` then runs [startPlaybackCapture]
     * synchronously inside the constructor, which calls back into a session whose later fields
     * — `player` among them — have not been assigned yet. The owner calls this once it is fully
     * constructed instead.
     */
    fun start() {
        // Restore a mic-reactive session across process death. The pref was written on every
        // mic toggle but never read back, so a restart silently dropped it. Never request the
        // permission here: if it has since been revoked, leave the pref as-is and stay silent —
        // the person can re-enable it from the mic control, which will prompt as usual.
        if (host.micReactivePref && hasMicPermission()) {
            setMicEnabled(true)
        }
        // The cast ended (or lost the microphone type) with the app away: Android would hand the mic silence.
        scope.launch {
            CastService.micHeld.collect { held ->
                if (!held && inBackground && micRunning()) pauseMicInBackground()
            }
        }
        scope.launch {
            dev.geode.audio.MediaProjectionHolder.projection
                .collect { projection ->
                    if (projection != null) {
                        startPlaybackCapture(projection)
                    } else if (projectionInUse != null) {
                        onProjectionGone(dev.geode.audio.MediaProjectionHolder.endedBy)
                    }
                }
        }
        scope.launch {
            dev.geode.audio.MediaProjectionHolder.startFailures
                .drop(1)
                .collect { noteExternalAudioStartFailed() }
        }
    }

    /** The projection the capture reads (or is being opened on), kept past a capture that died on its own until the projection's end says why. */
    private var projectionInUse: MediaProjection? = null

    /**
     * The capture's projection went without the app stopping it: by the notification's Stop ([reason] null) or by
     * Android. Nothing is listened to after it: Android ended the capture the person agreed to.
     */
    private fun onProjectionGone(reason: CaptureEnd?) {
        projectionInUse = null
        releaseCapture()
        _externalAudio.update { it.ended(reason) }
        _notice.value = reason?.let(CaptureNotice::Ended)
    }

    /** The other app's capture stops, and the ring goes back to the player. */
    private fun releaseCapture() {
        captureGeneration.incrementAndGet()
        nowPlayingBridge.unwatch()
        onLane<Unit> {
            natives.stopCapture()
            host.resetSound(!externalAudioOwnsRing())
        }
    }

    /**
     * The capture ended on its own. The lock and the status-bar chip end the AudioRecord before the projection's
     * onStop says why, so the service is left to that; an AudioRecord error under a live projection stops it later.
     */
    private fun captureDied() {
        val projection = projectionInUse ?: return stopExternalAudio()
        releaseCapture()
        _externalAudio.update { it.ended(null) }
        scope.launch {
            delay(PROJECTION_END_WAIT_MS)
            if (projectionInUse === projection) stopExternalAudio()
        }
    }

    private fun externalAudioOwnsRing(): Boolean = natives.capturing

    /**
     * The mic as a layer over playback: it writes its own ring, so the player keeps playing and keeps its
     * ring, and the visuals hear both. Only a capture of another app still gives way to it.
     *
     * Returns a refusal known at once (no permission). The device opens off the main thread: [micState] says how
     * that went, and [onOpened] runs on main once the mic is on, never for a start that failed or was stopped.
     */
    fun setMicEnabled(
        enabled: Boolean,
        onOpened: () -> Unit = {},
    ): CaptureFailure? {
        if (!enabled) {
            micPausedInBackground = false
            stopMic()
            _micState.value = MicState(active = false)
            host.setMicReactivePref(false)
            return null
        }
        if (mic == MicRequest.OPEN && natives.micActive()) {
            onOpened()
            return null
        }
        if (_externalAudio.value.holdsSource) stopExternalAudio()
        if (!hasMicPermission()) {
            _micState.value = MicState(active = false, failure = CaptureFailure.PERMISSION)
            return CaptureFailure.PERMISSION
        }
        openMic(onOpened)
        return null
    }

    private fun openMic(onOpened: () -> Unit) {
        val generation = micGeneration.incrementAndGet()
        mic = MicRequest.OPENING
        onLane(publish = { opened: Boolean -> if (generation == micGeneration.get()) onMicStarted(opened, onOpened) }) {
            generation == micGeneration.get() && natives.startMic()
        }
    }

    private fun onMicStarted(
        opened: Boolean,
        onOpened: () -> Unit,
    ) {
        if (!opened) {
            mic = MicRequest.CLOSED
            _micState.value = MicState(active = false, failure = CaptureFailure.UNAVAILABLE)
            return
        }
        mic = MicRequest.OPEN
        _micState.value = MicState(active = true)
        host.setMicReactivePref(true)
        CastService.setMicWanted(application, true)
        onOpened()
    }

    fun hasMicPermission(): Boolean =
        ContextCompat.checkSelfPermission(application, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    fun noteExternalAudioConsentPending() {
        _externalAudio.update { it.copy(awaitingConsent = true, failure = null) }
    }

    /** The other app's transport, through its media session: needs the notification access [refreshExternalAudio] reports. */
    fun externalPlayPause() = control { nowPlayingBridge.playPause() }

    fun externalNext() = control { nowPlayingBridge.next() }

    fun externalPrevious() = control { nowPlayingBridge.previous() }

    fun externalSeekTo(fraction: Float) = control { nowPlayingBridge.seekTo(fraction) }

    /** The other app's playhead while its session is followed, else null. */
    fun externalPositionMs(): Long? = if (_externalAudio.value.driven != null) nowPlayingBridge.positionMs() else null

    fun openNotificationAccess(from: android.content.Context) = nowPlayingBridge.openAccessSettings(from)

    private fun control(action: () -> Unit) {
        scope.launch(Dispatchers.IO) { action() }
    }

    /** The person cancelled Android's dialog: their answer, so said in Settings only. */
    fun noteExternalAudioConsentDenied() {
        _externalAudio.update {
            it.copy(awaitingConsent = false, failure = CaptureFailure.CONSENT)
        }
    }

    /** Android consented but the capture's service could not start. */
    fun noteExternalAudioStartFailed() {
        _externalAudio.update {
            it.copy(awaitingConsent = false, failure = CaptureFailure.UNAVAILABLE)
        }
        _notice.value = CaptureNotice.Failed(CaptureFailure.UNAVAILABLE)
    }

    /** The mic permission was refused before Android's capture dialog: a different refusal, with Settings as the way back. */
    fun noteExternalAudioPermissionDenied() {
        _externalAudio.update {
            it.copy(awaitingConsent = false, failure = CaptureFailure.PERMISSION)
        }
    }

    private fun startPlaybackCapture(projection: MediaProjection) {
        _notice.value = null
        if (!hasMicPermission()) {
            // No capture without the permission: the service and its projection go, as when a start fails below.
            PlaybackCaptureService.stop(application)
            _externalAudio.update {
                it.copy(awaitingConsent = false, failure = CaptureFailure.PERMISSION, ended = null)
            }
            _notice.value = CaptureNotice.Failed(CaptureFailure.PERMISSION)
            return
        }
        host.pausePlayback()
        if (micRunning()) setMicEnabled(false)
        // Held from here, so the projection going while the capture opens is seen as its end.
        projectionInUse = projection
        _externalAudio.update { it.copy(opening = true) }
        val generation = captureGeneration.incrementAndGet()
        onLane(publish = { failure: CaptureFailure? ->
            // Stopped, ended or replaced while it opened: that is already on screen, and its close already queued.
            if (generation == captureGeneration.get()) onCaptureStarted(projection, failure)
        }) {
            if (generation == captureGeneration.get()) openCapture(projection) else null
        }
    }

    /** On the lane: the ring is the capture's while it starts, and the player's again when it could not. */
    private fun openCapture(projection: MediaProjection): CaptureFailure? {
        host.resetSound(playerOwnsRing = false)
        val failure = natives.startCapture(projection)
        host.resetSound(!externalAudioOwnsRing())
        return failure
    }

    private fun onCaptureStarted(
        projection: MediaProjection,
        failure: CaptureFailure?,
    ) {
        if (failure != null) PlaybackCaptureService.stop(application)
        projectionInUse = projection.takeIf { failure == null }
        _externalAudio.update {
            it.copy(
                active = failure == null,
                awaitingConsent = false,
                failure = failure,
                refusedByApp = false,
                ended = null,
                opening = false,
            )
        }
        failure?.let { _notice.value = CaptureNotice.Failed(it) }
        followSession()
    }

    /**
     * Follows the other app's media session while a capture runs and access is granted, so its title, art and
     * state arrive as they change (callbacks, not the poll); stops following otherwise.
     */
    private fun followSession() {
        val state = _externalAudio.value
        if (state.active && state.hasSessionAccess) nowPlayingBridge.watch() else nowPlayingBridge.unwatch()
    }

    fun stopExternalAudio() {
        projectionInUse = null
        releaseCapture()
        PlaybackCaptureService.stop(application)
        _externalAudio.update { it.stopped() }
        _notice.value = null
    }

    @Volatile
    private var externalAudioRefreshInFlight = false

    /** Notification access was checked and is not granted: [refreshExternalAudio] stops asking until [onForeground]. */
    @Volatile
    private var notificationAccessAbsent = false

    /**
     * Polled every 500 ms from Main. [NowPlayingBridge.hasAccess] is a synchronous binder call, so it
     * runs on IO instead of blocking Main; what the other app plays arrives through [NowPlayingBridge]'s
     * callbacks ([followSession]), not through this poll. Skipped only once there is truly nothing
     * left to learn: no capture is active or
     * pending, and notification-listener access is already known: granted, or absent and not looked at
     * again until the app is back on screen ([onForeground]), which is where a grant in system
     * settings is seen. [ExternalAudioSettings] shows its "allow reading" prompt from
     * [hasSessionAccess] alone and expects it to flip then.
     */
    fun refreshExternalAudio() {
        val state = _externalAudio.value
        val idle = !state.active && !state.awaitingConsent
        val accessKnown = state.hasSessionAccess || notificationAccessAbsent
        if (idle && accessKnown) return
        if (externalAudioRefreshInFlight) return
        externalAudioRefreshInFlight = true
        scope.launch {
            try {
                val access = withContext(io) { nowPlayingBridge.hasAccess() }
                notificationAccessAbsent = !access
                // Read once: the capture thread can end between two reads of the native state. Neither a capture still
                // opening nor one stopped whose close is queued is this poll's to judge: what was asked for says.
                val asked = _externalAudio.value.let { it.active && !it.opening }
                val capturing = asked && natives.capturing
                // A capture that ended on its own (an AudioRecord error, the audio server restarting, the lock) must
                // hand the ring back as a stop does; mirrored as merely inactive, the player stays shut out of its ring.
                if (asked && !capturing) {
                    captureDied()
                    _externalAudio.update { it.copy(hasSessionAccess = access) }
                    return@launch
                }
                // A quiet capture stays silence: nothing else is opened to hear an app that refuses capture (#1528).
                val quiet = capturing && natives.quiet
                _externalAudio.update {
                    it.copy(
                        hasSessionAccess = access,
                        refusedByApp = quiet && (it.nowPlaying?.playing ?: false),
                        hearingSilence = quiet,
                    )
                }
                followSession()
            } finally {
                externalAudioRefreshInFlight = false
            }
        }
    }

    /** A mic that stopped on its own is reported and forgotten; one [onBackground] paused is not dead, it comes back with the app. */
    fun refreshMicState() {
        if (micPausedInBackground || !_micState.value.active || micRunning()) return
        stopMic()
        _micState.value = MicState(active = false, failure = CaptureFailure.UNAVAILABLE)
        host.setMicReactivePref(false)
    }

    /**
     * Ends every capture without waiting for it: the closes go to the lane at once, behind at most the one device
     * call it is in, and [laneScope] outlives the session, so a start still opening is closed as well.
     */
    fun shutdown() {
        nowPlayingBridge.unwatch()
        stopMic()
        // Stop the pump on the pump's own state, not the UI mirror of it. After this the owning
        // scope is cancelled, so the projection collector that would otherwise notice is gone —
        // a pump left running here keeps an AudioRecord and its reader thread alive, writing into
        // a released playback session, for the rest of the process.
        if (natives.capturing || _externalAudio.value.active || projectionInUse != null) stopExternalAudio()
        // The playback session outlives this one: its tap must not stay shut out of its own ring.
        onLane<Unit> { host.resetSound(playerOwnsRing = true) }
    }
}

/** Long enough for Android's onStop to follow the AudioRecord it ended. */
private const val PROJECTION_END_WAIT_MS = 2_000L
