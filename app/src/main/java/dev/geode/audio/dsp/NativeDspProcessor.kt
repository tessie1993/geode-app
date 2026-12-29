package dev.geode.audio.dsp

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.Timeline
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import dev.geode.engine.bridge.GeodeNative
import java.nio.ByteBuffer

/** Everything the native chain is told; re-applied whenever a format change builds a new chain. */
data class DspSettings(
    val enabled: Boolean = false,
    val bandsMb: List<Int> = emptyList(),
    val bassBoost: Int = 0,
    val loudnessMb: Int = 0,
    val crossfeed: Boolean = false,
)

/**
 * The Media3 processor that runs `geode_dsp_stream_bytes` over the sink's PCM, in place.
 *
 * Native copies each block once into the output buffer and processes it there, 16-bit or float as
 * it came; no byte of it is touched here. While the DAC takes the stream
 * bit-perfect ([bitPerfect], issue #353) native leaves every byte as it came. This class is only the
 * Media3 shell: it forwards configure, flush and each block to one native `geode_dsp`
 * (`core/audio/dsp/DspProcessor`), which owns a chain per format and the switch between them. That
 * switch follows the [AudioProcessor] contract: [onConfigure] describes the format queued after the
 * next flush, and the old format may still drain through [queueInput] until then (issue #356), so
 * native only stages the next chain at configure and makes it live at [onFlush]. Each block goes down with the encoding and
 * channel count it was queued in and the buffer's capacity; native says how many bytes of whole frames to pass on, and passes
 * a block it cannot fit through untouched. While an effect that can boost is on, the peak limiter at the end of the
 * chain looks a few ms ahead by holding that much back, so a block can come out shorter than it went in; [getOutput]
 * hands out the rest once the input has ended, and [isEnded] waits for it, as Media3's own TrimmingAudioProcessor does.
 * Native frees its chains only in [release], after the player is gone, so a setter racing a format change never
 * reaches a freed one.
 *
 * A format the chain cannot run (more than two channels, a 5.1 or 7.1 file; an encoding other than
 * 16-bit or float; native's rule, `geode_dsp_configure_input`) is not an error: [onConfigure] answers [AudioProcessor.AudioFormat.NOT_SET], which
 * makes the processor inactive, and Media3 passes that track's PCM straight through it. Throwing
 * instead, as this used to, fails the sink's configure, and ExoPlayer reports the whole file as
 * unplayable. The equalizer, crossfeed and the playback gain do not apply to such a track; the tap
 * before this processor still hears it, so the visuals do.
 *
 * The playback gain (ReplayGain, fades, crossfade, sleep) is native too (`core/audio/dsp/GainStage`), and
 * needs to know which item its samples belong to: [onFlush] names the stream that starts at the next
 * sample, in stream order, which is the only point that knows (#351), and [onQueueEndOfStream] says one
 * played out to its end. The shell's setters reach native through [nativeHandle].
 */
@OptIn(UnstableApi::class)
class NativeDspProcessor : BaseAudioProcessor() {
    @Volatile
    private var handle = 0L

    @Volatile
    var settings: DspSettings = DspSettings()
        private set

    private val period = Timeline.Period()
    private val window = Timeline.Window()

    private var released = false

    /**
     * The native DSP, made on first use (a setter or the first configure), so JVM tests never load it; 0
     * after [release], which every native call takes as "nothing to do".
     */
    @Synchronized
    fun nativeHandle(): Long {
        if (handle == 0L && !released) handle = GeodeNative.dspCreate().also { if (it != 0L) apply(it, settings) }
        return handle
    }

    /** Set by `playback/BitPerfectOutput` as each AudioTrack is built; native latches it at the next flush. */
    @Volatile
    var bitPerfect = false
        set(on) {
            field = on
            val h = handle
            if (h != 0L) GeodeNative.dspSetBitPerfect(h, on)
        }

    @Synchronized fun update(next: DspSettings) {
        settings = next
        val h = handle
        if (h != 0L) apply(h, next)
    }

    override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
        val f = inputAudioFormat
        val h = if (GeodeNative.dspRuns(f.encoding, f.channelCount)) nativeHandle() else handle
        return if (GeodeNative.dspConfigure(h, f.encoding, f.sampleRate, f.channelCount)) f else AudioProcessor.AudioFormat.NOT_SET
    }

    override fun queueInput(inputBuffer: ByteBuffer) {
        // Media3 queues its shared EMPTY_BUFFER, which is also our first output.
        if (!inputBuffer.hasRemaining()) return
        val f = inputAudioFormat
        val input = inputBuffer
        val output = replaceOutputBuffer(input.remaining())
        output.limit(GeodeNative.dspProcessInto(handle, input, input.position(), input.remaining(), output, f.encoding, f.channelCount))
        input.position(input.limit())
    }

    // Not in onQueueEndOfStream: the pipeline may call that again while the last block still waits in the buffer
    // this would write to. It asks for output only once the last one is used up.
    override fun getOutput(): ByteBuffer {
        val held = if (super.isEnded()) heldBytes() else 0
        if (held > 0) {
            val f = inputAudioFormat
            val output = replaceOutputBuffer(held)
            output.limit(GeodeNative.dspProcessInto(handle, AudioProcessor.EMPTY_BUFFER, 0, 0, output, f.encoding, f.channelCount))
        }
        return super.getOutput()
    }

    override fun isEnded(): Boolean = super.isEnded() && heldBytes() == 0

    private fun heldBytes(): Int = handle.let { if (it == 0L) 0 else GeodeNative.dspHeldBytes(it, inputAudioFormat.encoding) }

    override fun onFlush(streamMetadata: AudioProcessor.StreamMetadata) {
        val h = handle
        if (h == 0L) return
        GeodeNative.dspFlush(h)
        val item = streamWindow(streamMetadata)
        GeodeNative.dspBeginStream(h, streamName(item?.mediaItem), streamMetadata.positionOffsetUs, item?.durationUs ?: C.TIME_UNSET)
    }

    override fun onQueueEndOfStream() {
        val h = handle
        if (h != 0L) GeodeNative.dspEndStream(h)
    }

    /** The item a flush's stream belongs to; null when the flush carries no playlist. */
    private fun streamWindow(meta: AudioProcessor.StreamMetadata): Timeline.Window? {
        val index = meta.periodUid?.let(meta.timeline::getIndexOfPeriod) ?: return null
        if (index == C.INDEX_UNSET) return null
        return meta.timeline.getWindow(meta.timeline.getPeriod(index, period).windowIndex, window)
    }

    /** Frees every chain; only after the player that owned the playback thread is released. */
    @Synchronized
    fun release() {
        released = true
        val h = handle
        handle = 0L
        if (h != 0L) GeodeNative.dspDestroy(h)
    }

    internal fun apply(
        h: Long,
        s: DspSettings,
    ) {
        GeodeNative.dspSetEnabled(h, s.enabled)
        s.bandsMb.forEachIndexed { band, mb -> GeodeNative.dspSetBand(h, band, mb) }
        GeodeNative.dspSetBassBoost(h, s.bassBoost)
        GeodeNative.dspSetLoudnessMb(h, s.loudnessMb)
        GeodeNative.dspSetCrossfeed(h, s.crossfeed)
        GeodeNative.dspSetBitPerfect(h, bitPerfect)
    }

    companion object {
        /** The name the native gain keys a stream by: its item's URI, as `playback/ReplayGain` names it too. */
        fun streamName(item: MediaItem?): String? = item?.localConfiguration?.uri?.toString()
    }
}
