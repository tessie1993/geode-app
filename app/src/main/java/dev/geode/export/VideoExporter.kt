package dev.geode.export

import android.content.ContentValues
import android.content.Context
import android.content.res.AssetFileDescriptor
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import androidx.annotation.StringRes
import dev.geode.R
import dev.geode.RingLog
import dev.geode.billing.ProSnapshot
import dev.geode.data.LookSnapshot
import dev.geode.data.Lyrics
import dev.geode.data.LyricsLoader
import dev.geode.data.pendingRows
import dev.geode.data.publishPending
import dev.geode.engine.bridge.ExportAudioNative
import dev.geode.engine.bridge.ExportNative
import dev.geode.engine.bridge.VideoExportNative
import dev.geode.model.LoudnessAdvice
import dev.geode.model.LoudnessTarget
import dev.geode.model.WatermarkChoice
import dev.geode.pro.ProFeature
import dev.geode.stage.LyricsArt
import dev.geode.util.bestEffort
import dev.geode.viz.BackgroundExportSpec
import dev.geode.viz.BackgroundImage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The codecs a render can be encoded with, each falling back to the ones above it. */
enum class ExportCodec(
    val mimeType: String,
) {
    H264(MediaFormat.MIMETYPE_VIDEO_AVC),
    HEVC(MediaFormat.MIMETYPE_VIDEO_HEVC),
    AV1(MediaFormat.MIMETYPE_VIDEO_AV1),
    ;

    /** The codecs to try for a render, in order: this one and those it falls back to that the device has, H.264 always. */
    fun candidates(
        aspect: ExportAspect,
        fps: Int,
    ): List<ExportCodec> = entries.take(ordinal + 1).asReversed().filter { it.canEncode(aspect, fps) }

    /** Whether the device can be asked for this codec. Only AV1 looks at the size and rate: its fallback keeps both. */
    fun canEncode(
        aspect: ExportAspect,
        fps: Int,
    ): Boolean =
        when (this) {
            H264 -> true
            HEVC -> hasEncoder(mimeType)
            AV1 -> av1Caps()?.areSizeAndRateSupported(aspect.width, aspect.height, fps.toDouble()) == true
        }

    /** The top frame rate the device lists for this codec at [aspect]'s size, 0 when it does not say. */
    fun topFps(aspect: ExportAspect): Int =
        runCatching { videoCaps(mimeType)?.getSupportedFrameRatesFor(aspect.width, aspect.height)?.upper?.toInt() }.getOrNull() ?: 0

    companion object {
        fun hasEncoder(mimeType: String): Boolean = videoCaps(mimeType) != null

        /** The codecs to show: AV1 only on a device that has it, or when it is already [chosen] (a restored backup). */
        fun offered(chosen: ExportCodec): List<ExportCodec> = entries.filter { it != AV1 || it == chosen || av1Caps() != null }

        /**
         * AV1's encoder, when a video file can be made with it: MediaMuxer takes AV1 in an MP4 from Android 14
         * (MediaMuxer.addTrack's codec table), and Android's own encoder on the CPU would take hours. The device's
         * first encoder is the one asked, as it is the one the render gets.
         */
        private fun av1Caps(): MediaCodecInfo.VideoCapabilities? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE && encoder(AV1.mimeType)?.isHardwareAccelerated == true) {
                videoCaps(AV1.mimeType)
            } else {
                null
            }

        private fun videoCaps(mimeType: String): MediaCodecInfo.VideoCapabilities? =
            encoder(mimeType)?.getCapabilitiesForType(mimeType)?.videoCapabilities

        private fun encoder(mimeType: String): MediaCodecInfo? =
            MediaCodecList(MediaCodecList.REGULAR_CODECS)
                .codecInfos
                .firstOrNull { info ->
                    info.isEncoder && info.supportedTypes.any { it.equals(mimeType, ignoreCase = true) }
                }
    }
}

/** The part of a track a render covers, as native picked it (`RenderPlanNative.exportRangeOf`, `exportRangeCapped`). */
data class ExportRange(
    val startMs: Long,
    val durationMs: Long,
)

enum class ExportQuality(
    val shortSide: Int,
    val bitRate: Int,
) {
    HD720(720, 6_000_000),
    FHD1080(1080, 12_000_000),
    UHD4K(2160, 40_000_000),
}

enum class ExportRatio(
    val label: String,
    val wRatio: Int,
    val hRatio: Int,
) {
    R16_9("16:9", 16, 9),
    R9_16("9:16", 9, 16),
    R1_1("1:1", 1, 1),
    R4_5("4:5", 4, 5),
    R4_3("4:3", 4, 3),
    R21_9("21:9", 21, 9),
}

class ExportAspect(
    val width: Int,
    val height: Int,
    val bitRate: Int,
) {
    companion object {
        /**
         * The encoded frame for a quality and a ratio: the long side follows the ratio, both shrink
         * together past 4096 (the longest side H.264 level 5.1 takes), each rounded up to even.
         * Native (`core/output/EncodePlan`, tested by `core/tests/output_test.cpp`).
         */
        fun of(
            quality: ExportQuality,
            ratio: ExportRatio,
        ): ExportAspect {
            val size = IntArray(2)
            ExportNative.exportFrameSize(quality.shortSide, ratio.wRatio, ratio.hRatio, size)
            return ExportAspect(size[0], size[1], quality.bitRate)
        }
    }
}

/**
 * The one-tap render's shell. The render itself is one native job (`core/output/VideoExport`): the bit rate,
 * the encoder ladder, every frame's draw, time and timestamp, the drain into the MP4, the audio's interleave,
 * the progress and the failure. This owns what needs Android: the MediaStore row (inserted `IS_PENDING`,
 * published or deleted) or the chosen document, the descriptors, the entitlement, the wordmark's text, and
 * the words a failure is shown with. It hands the job its values, polls it and passes a cancel on.
 */
class VideoExporter(
    private val context: Context,
) {
    // Kept referenced for as long as a job may use the native AAssetManager resolved from it.
    private val assets = context.assets

    companion object {
        private const val FPS: Int = 60

        // The double[] exportLoudnessMeasure fills.
        private const val LOUDNESS_DOUBLES = 9
    }

    sealed interface Result {
        data class Saved(
            val uri: Uri,
            /**
             * How the finished file's loudness compares to [loudnessTarget], or null when it could
             * not be measured (e.g. no audio track). Geode cannot yet apply the resulting gain — see
             * [measureLoudness] — so this is read-only telemetry for now, not an applied correction.
             */
            val loudnessAdvice: LoudnessAdvice? = null,
        ) : Result

        data class Failed(
            val message: String,
            @StringRes val messageRes: Int? = null,
            val messageArgs: List<Any> = emptyList(),
        ) : Result {
            /** Re-resolves [messageRes] against a live [context], for a UI layer that wants localisation. */
            @Suppress("SpreadOperator")
            fun describe(context: Context): String = messageRes?.let { context.getString(it, *messageArgs.toTypedArray()) } ?: message
        }

        data object Cancelled : Result
    }

    /** Builds a [Result.Failed] whose [Result.Failed.message] is already resolved from [resId]. */
    private fun failed(
        @StringRes resId: Int,
        vararg args: Any,
    ): Result.Failed = Result.Failed(context.getString(resId, *args), resId, args.toList())

    /** [onProgress] takes the bar and whether it is steady (the frames; the audio's transcode before them is not). */
    @Suppress("TooGenericExceptionCaught")
    suspend fun export(
        audioUri: Uri,
        sceneFactory: SceneFactory,
        aspect: ExportAspect,
        fileName: String,
        // The look the caller pinned when the render started; its underlay comes from [background].
        look: LookSnapshot,
        requestedFps: Int = FPS,
        range: ExportRange? = null,
        destination: Uri? = null,
        codec: ExportCodec = ExportCodec.H264,
        // Null skips the loudness read, a whole decode of the finished file: a batch shows no advice.
        loudnessTarget: LoudnessTarget? = LoudnessTarget.LeaveAsIs,
        background: BackgroundExportSpec? = null,
        onProgress: (Float, Boolean) -> Unit,
        isCancelled: () -> Boolean,
        // The wordmark, as the render pinned it at its start; see WatermarkOverlay.
        watermark: WatermarkChoice = WatermarkChoice.NONE,
        // The song's timed lyrics over the picture; a song without any renders as if this were off.
        lyrics: Boolean = false,
    ): Result =
        withContext(Dispatchers.Default) {
            val sung = if (lyrics) withContext(Dispatchers.IO) { LyricsLoader.load(context, audioUri) }?.takeIf { it.synced } else null
            val render =
                Render(audioUri, sceneFactory, aspect, look, background, requestedFps, range, codec, watermark, sung, destination)
            if (destination != null) {
                return@withContext exportToDestination(destination, fileName, render, loudnessTarget, onProgress, isCancelled)
            }
            val resolver = context.contentResolver
            val values =
                ContentValues().apply {
                    put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
                    put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                    put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/BeatRealms")
                    put(MediaStore.Video.Media.IS_PENDING, 1)
                }
            val outUri =
                resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
                    ?: return@withContext failed(R.string.export_error_library_insert)
            val pfd =
                runCatching { resolver.openFileDescriptor(outUri, "w") }
                    .onFailure { RingLog.note(TAG, "the new library row did not open", it) }
                    .getOrNull()
            if (pfd == null) {
                bestEffort(TAG, "resolver.delete(outUri, null, null)") { resolver.delete(outUri, null, null) }
                return@withContext failed(R.string.export_error_library_open)
            }
            try {
                val kept = pfd.use { encodeInto(it, render, onProgress, isCancelled) }
                if (!kept) {
                    bestEffort(TAG, "resolver.delete(outUri, null, null)") { resolver.delete(outUri, null, null) }
                    Result.Cancelled
                } else if (publishPending(resolver.pendingRows(), outUri)) {
                    Result.Saved(outUri, loudnessTarget?.let { measureLoudness(outUri, it) })
                } else {
                    failed(R.string.export_error_library_publish)
                }
            } catch (e: Throwable) {
                bestEffort(TAG, "resolver.delete(outUri, null, null)") { resolver.delete(outUri, null, null) }
                throw e
            }
        }

    /** What one render draws and how it is encoded, as the caller pinned it. */
    private class Render(
        val audioUri: Uri,
        val sceneFactory: SceneFactory,
        val aspect: ExportAspect,
        val look: LookSnapshot,
        val background: BackgroundExportSpec?,
        val requestedFps: Int,
        val range: ExportRange?,
        val codec: ExportCodec,
        val watermark: WatermarkChoice,
        val lyrics: Lyrics?,
        val destination: Uri?,
    )

    @Suppress("TooGenericExceptionCaught")
    private suspend fun exportToDestination(
        destination: Uri,
        fileName: String,
        render: Render,
        loudnessTarget: LoudnessTarget?,
        onProgress: (Float, Boolean) -> Unit,
        isCancelled: () -> Boolean,
    ): Result {
        // A picked file that was already there is the user's: see PickedOutput for what a failure may delete.
        val output = PickedOutput.of(context, destination)
        return try {
            val pfd = output.open()
            if (pfd == null) {
                output.discard()
                return failed(R.string.export_error_destination_write)
            }
            val kept = pfd.use { encodeInto(it, render, onProgress, isCancelled) }
            if (!kept) {
                output.discard()
                Result.Cancelled
            } else {
                // Measured first: a cancel during it then drops the staged render, and the user's file is untouched.
                val advice = loudnessTarget?.let { measureLoudness(output.written, it) }
                Result.Saved(output.commit(fileName), advice)
            }
        } catch (e: Throwable) {
            output.discard()
            throw e
        }
    }

    /**
     * Measures the audio Geode just muxed into [uri] and, if it decoded, turns that measurement
     * into advice for [target].
     *
     * This deliberately re-decodes the finished file rather than the source: it measures "the thing
     * that will actually be uploaded", and by the time [encodeInto] has run, the AAC track lives
     * inside a container the platform extractor opens, unlike [AudioTranscoder]'s raw `.bin`. Geode
     * does not yet apply the resulting gain: [AudioTranscoder] owns the only PCM Geode ever holds for
     * this file, so today this only reports what a platform would do to the file as exported. The
     * decode, the meter and the advice are native (`ExportAudioNative.exportLoudnessMeasure`).
     *
     * A file the encoder just finished writing successfully is not allowed to be reported as a
     * failed export over a problem in this purely-informational re-read, so any exception here is
     * swallowed to "no advice" rather than left to propagate into the caller's `catch`, which would
     * delete the file that was just saved.
     */
    @Suppress("TooGenericExceptionCaught")
    private suspend fun measureLoudness(
        uri: Uri,
        target: LoudnessTarget,
    ): LoudnessAdvice? =
        try {
            withContext(Dispatchers.IO) {
                context.contentResolver.openAssetFileDescriptor(uri, "r")?.let { afd ->
                    val length = afd.declaredLength
                    val offset = if (length == AssetFileDescriptor.UNKNOWN_LENGTH) 0L else afd.startOffset
                    val out = DoubleArray(LOUDNESS_DOUBLES)
                    val fd = afd.parcelFileDescriptor.detachFd()
                    val sentence = ExportAudioNative.exportLoudnessMeasure(fd, offset, length, target.nativeIndex, out)
                    if (sentence < 0) {
                        null
                    } else {
                        LoudnessAdvice(target, sentence, out[0], out[1], out[2], out[3], out[4], out[5], out[6], out[7], out[8] != 0.0)
                    }
                }
            }
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Throwable) {
            android.util.Log.w(TAG, "Post-export loudness measurement failed", e)
            null
        }

    /**
     * Writes the render into [pfd]: true when the file is finished and kept, false when the user cancelled
     * (the caller discards it). A failure throws, worded, so the caller discards the file and shows why.
     */
    private suspend fun encodeInto(
        pfd: ParcelFileDescriptor,
        render: Render,
        onProgress: (Float, Boolean) -> Unit,
        isCancelled: () -> Boolean,
    ): Boolean {
        val job = VideoExportNative.videoExportCreate()
        var aac: AudioTranscoder.Result? = null
        try {
            check(job != 0L) { "export job not created" }
            // The transcode is native (core/output/AacTranscode); its finished track goes straight to the export job.
            aac =
                AudioTranscoder(context).transcode(
                    uri = render.audioUri,
                    maxDurationMs = render.range?.durationMs ?: 0L,
                    startMs = render.range?.startMs ?: 0L,
                    isCancelled = isCancelled,
                    handOver = { aacJob, file ->
                        val taken = VideoExportNative.videoExportSetAudio(job, aacJob, file.absolutePath)
                        check(taken) { "the audio track cannot be read back" }
                    },
                ) { onProgress(VideoExportNative.videoExportLeadIn(it), false) }
            val aspect = render.aspect
            // The first moment the length is known, and before the long part.
            val bytes = ExportNative.exportFileBytes(aspect.bitRate, aac.durationUs)
            ExportRoom(context).refusal(bytes, render.destination)?.let { error(it) }
            VideoExportNative.videoExportSetOutput(
                job,
                pfd.fd,
                context.cacheDir.absolutePath,
                aspect.width,
                aspect.height,
                aspect.bitRate,
                render.requestedFps,
            )
            render.codec.candidates(aspect, render.requestedFps).forEach {
                VideoExportNative.videoExportAddCodec(job, it.mimeType, it.topFps(aspect))
            }
            setScene(job, render)
            BackgroundImage.handToExport(context, job, render.background, aspect.width, aspect.height)
            setTrack(job, render)
            setMark(job, render)
            render.lyrics?.let { VideoExportNative.videoExportSetLyrics(job, it.timesMs, render.range?.startMs ?: 0L) }
            coroutineScope {
                // Ends with the run: native lets the drawing go however the render ends.
                render.lyrics?.let { launch(Dispatchers.IO) { drawLyrics(job, it, aspect) } }
                runPolled(
                    cancelJob = { VideoExportNative.videoExportCancel(job) },
                    isCancelled = isCancelled,
                    onPoll = { onProgress(VideoExportNative.videoExportProgress(job), true) },
                ) { VideoExportNative.videoExportRun(job) }
            }
            return keptOrThrow(job, aspect, isCancelled)
        } finally {
            VideoExportNative.videoExportDestroy(job)
            aac?.release()
        }
    }

    /** The renderer's inputs and the pinned look, on the scene the render draws. */
    private fun setScene(
        job: Long,
        render: Render,
    ) {
        VideoExportNative.videoExportSetScene(
            job,
            assets,
            render.sceneFactory.sceneId,
            ProSnapshot.gate(context).allows(ProFeature.AUTO_DIRECTOR),
        )
        val play = render.sceneFactory.play
        check(VideoExportNative.videoExportSetPlay(job, play.takePath, play.newSeed)) { "the recording's take cannot be read" }
        val look = render.look
        VideoExportNative.videoExportSetLook(
            job,
            look.params.frame(),
            look.lfos,
            look.adsrs,
            look.soundTuning?.toFloatArray(),
            look.reactions,
            look.reducedMotion,
            look.transitionId,
            look.transitionMs,
        )
    }

    // What MediaExtractor and the AIFF reader were each handed for a content URI: the declared span, or the whole
    // descriptor when none is declared. Detached: native owns the descriptor and closes it.
    private fun setTrack(
        job: Long,
        render: Render,
    ) {
        val afd =
            requireNotNull(context.contentResolver.openAssetFileDescriptor(render.audioUri, "r")) { "the track cannot be opened" }
        val length = afd.declaredLength
        val offset = if (length == AssetFileDescriptor.UNKNOWN_LENGTH) 0L else afd.startOffset
        VideoExportNative.videoExportSetTrack(job, afd.parcelFileDescriptor.detachFd(), offset, length, render.range?.startMs ?: 0L)
    }

    /** The wordmark's tile, when these frames carry one; a free render never ships unmarked. */
    private fun setMark(
        job: Long,
        render: Render,
    ) {
        val tile = WatermarkOverlay(render.watermark, context).tile(render.aspect.width, render.aspect.height) ?: return
        check(VideoExportNative.videoExportSetMark(job, tile.pixels, tile.width, tile.height, tile.placement, tile.corner)) {
            "watermark pass failed: out of memory"
        }
    }

    /** Draws the lyric lines the running job asks for. */
    private fun drawLyrics(
        job: Long,
        lyrics: Lyrics,
        aspect: ExportAspect,
    ) = LyricsArt(aspect.width, aspect.height).answer(
        lyrics.lines,
        next = { VideoExportNative.videoExportNextLyric(job) },
        put = { line, rgba, width, height -> VideoExportNative.videoExportPutLyric(job, line, rgba, width, height) },
    )

    /** What the finished job says: kept, cancelled, or a failure thrown in the shell's words. */
    private fun keptOrThrow(
        job: Long,
        aspect: ExportAspect,
        isCancelled: () -> Boolean,
    ): Boolean {
        val state = VideoExportNative.videoExportState(job)
        // A cancel that lands after the last frame still discards the file, as the button promised.
        if (state == VideoExportNative.VIDEO_EXPORT_RENDERED) return !isCancelled()
        if (state == VideoExportNative.VIDEO_EXPORT_CANCELLED) return false
        val detail = VideoExportNative.videoExportDetail(job).orEmpty()
        val failure = VideoExportNative.videoExportFailure(job)
        RingLog.note(TAG, "video export failed ($failure): $detail")
        val message =
            when (failure) {
                VideoExportNative.VIDEO_FAILURE_ENCODER_REJECTED ->
                    context.getString(R.string.export_error_loop_encoder_rejected, aspect.width, aspect.height)
                VideoExportNative.VIDEO_FAILURE_NO_OUTPUT,
                VideoExportNative.VIDEO_FAILURE_STALLED,
                VideoExportNative.VIDEO_FAILURE_EMPTY_BUFFER,
                -> context.getString(R.string.export_error_encoder)
                else -> detail.ifEmpty { context.getString(R.string.export_error_no_message) }
            }
        error(message)
    }
}

private const val TAG = "VideoExporter"
