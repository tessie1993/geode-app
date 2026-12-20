package dev.geode.audio

import dev.geode.engine.bridge.IngestNative
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

object AudioBus {
    private val ring = MutableStateFlow(IngestNative.pcmRingLive())

    /** The ring a renderer hears now: the player's (native holds it while a session does). */
    val heard: StateFlow<Long> = ring.asStateFlow()

    /** A playback session holds the player's ring ([on]) or lets it go. */
    fun sessionLive(on: Boolean) {
        IngestNative.pcmRingSetLive(on)
        publish()
    }

    @Synchronized
    private fun publish() {
        ring.value = IngestNative.pcmRingLive()
    }
}
