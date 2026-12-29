package dev.geode.stage

import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.MessageQueue
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.util.Log
import android.view.Surface
import dev.geode.data.BackgroundPixels
import dev.geode.data.LookSnapshot
import dev.geode.data.LookUnderlay
import dev.geode.data.PerformanceSettings
import dev.geode.data.RenderPlay
import dev.geode.engine.bridge.DirectorNative
import dev.geode.engine.bridge.StageNative
import dev.geode.export.SceneFactory
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.lang.ref.Cleaner
import java.lang.ref.WeakReference
import java.nio.ByteBuffer
import kotlin.concurrent.thread

/**
 * One native stage (`core/stage`): a surface's render thread, EGL context, vsync and renderer, behind one
 * handle. This hands values across and reads events back; every rule (pacing, when it draws, what a look
 * change restarts) is native.
 *
 * Native never calls up. The stage hands the main looper a descriptor that is readable while frame events wait, so
 * the main thread wakes for an event, never for a vsync that has none. Every callback therefore runs on the main thread.
 */
class Stage(
    context: Context,
    val kind: Int,
    capFps: Float,
) {
    private val appContext = context.applicationContext

    // Kept referenced for as long as the native AAssetManager resolved from it may be used.
    private val assets = appContext.assets
    private val main = Handler(Looper.getMainLooper())

    // The Cleaner's copy of the handle: a stage nobody closed still ends its thread and renderer once this
    // object is unreachable.
    private val owned =
        Owned(
            StageNative.stageCreate(
                assets,
                appContext.cacheDir.absolutePath,
                kind,
                capFps,
            ),
        )

    @Volatile
    private var handle = owned.handle

    /** What this stage draws; native passes on only the parts that differ from the look set last. */
    @Volatile
    var look: LookSnapshot = LookSnapshot()
        set(value) {
            if (value == field) return
            field = value
            pushLook(value)
        }

    /** The background picture [look] has but this stage never got, since an earlier stage took its pixels; null when none is owed. */
    @Volatile
    var missingPicture: BackgroundPixels? = null
        private set

    /** Settings › Performance's quality; the frame rate goes through [setLiveFps]. */
    @Volatile
    var performance: PerformanceSettings = PerformanceSettings.HIGH
        set(value) {
            field = value
            // The render scale is the window buffer's size, which the StageView showing this stage fixes.
            StageNative.stageSetQuality(handle, value.marchScale, value.postFx)
        }

    /** The surface's own fps cap. */
    @Volatile
    var capFps: Float = capFps
        set(value) {
            field = value
            StageNative.stageSetCap(handle, value)
        }

    /** Settings › Performance's stored rate; native resolves it against the display's [refreshRates]. */
    fun setLiveFps(
        storedFps: Int,
        refreshRates: FloatArray,
    ) = StageNative.stageSetLiveFps(handle, storedFps, refreshRates)

    val frameBudgetNs: Long get() = StageNative.stageFrameBudgetNs(handle)

    var onShaderError: (String?) -> Unit = {}

    /** The auto-director chose a new look at a new section or a drop; the app's Auto changes style on it. */
    var onDirectorStyleMoment: () -> Unit = {}

    /** Lets the UI re-crop the background image to the surface's new pixel size; one set while a surface is up hears its size at once. */
    var onSurfaceSizeChanged: (width: Int, height: Int) -> Unit = { _, _ -> }
        set(value) {
            field = value
            if (windowed) value(surfaceWidth, surfaceHeight)
        }

    /** The surface owner drawing this stage now: a late callback from one an Activity recreation replaced changes nothing. */
    internal var view = WeakReference<StageSurfaceOwner>(null)

    /** The direct GameActivity host replays any native window callback that arrived before this Stage was attached. */
    internal fun bindGameActivityHost() {
        if (kind == StageNative.STAGE_KIND_VIEW) StageNative.stageBindGameActivity(handle)
    }

    /** Releases the host's weak ownership without closing this retained Stage. */
    internal fun unbindGameActivityHost() {
        if (kind == StageNative.STAGE_KIND_VIEW) StageNative.stageUnbindGameActivity(handle)
    }

    /** The ring handle the stage hears from now on (0: none); native holds it while a frame may read it. */
    fun hear(ring: Long) {
        val h = handle
        if (h == 0L || ring == heard) return
        StageNative.stageSetSound(h, ring)
        heard = ring
    }

    /** This stage is the one a cast carries: the app's stage view sets it. */
    var castSource = false
        set(on) {
            field = on
            StageNative.stageSetCastSource(handle, on)
        }

    /** The surface in pixels, 0 before the first one: the size Record's clock is made for. */
    @Volatile
    var surfaceWidth = 0
        private set

    @Volatile
    var surfaceHeight = 0
        private set

    private val liquid = MutableStateFlow(0)

    /** What Liquid mode ran last (`liquid::Mode`: 0 off, 1 full); changes only. */
    val liquidMode: StateFlow<Int> = liquid.asStateFlow()

    // The ring handed to native last.
    private var heard = 0L
    private val redraws = RedrawAnswers()
    private var sentUnderlay: LookUnderlay? = null
    private var underlaySent = false
    private var stillThen: ((Bitmap) -> Unit)? = null
    private var windowed = false
    private var stillReading = false
    private var stillAsked = 0
    private var stillReadyFor = -1
    private var posted = false
    private var pollUntilMs = 0L
    private var eventFd: ParcelFileDescriptor? = null
    private val eventTick = Runnable { eventPoll() }

    init {
        CLEANER.register(this, owned)
        pushLook(look)
        listenForEvents()
        performance = PerformanceSettings.HIGH
    }

    /** Ends the stage for good: its thread frees the renderer, and every later call does nothing. */
    fun close() {
        val h = handle
        handle = 0L
        main.removeCallbacks(eventTick)
        eventFd?.let {
            main.looper.queue.removeOnFileDescriptorEventListener(it.fileDescriptor)
            it.close()
        }
        eventFd = null
        stillThen = null
        redraws.answerAll()
        owned.handle = 0L
        if (h == 0L) return
        StageNative.stageSetSound(h, 0L)
        heard = 0L
        StageNative.stageDestroy(h)
    }

    fun availableSceneIds(): List<String> = StageNative.stageSceneIds(handle).split('\n').filter { it.isNotEmpty() }

    fun customShaderFor(sceneId: String): String? = DirectorNative.shaderOverride(sceneId)

    fun submitFluidInjectionShaders(
        force: String?,
        dye: String?,
    ) = StageNative.stageSetFluidInjection(handle, force, dye)

    fun warmTransition(id: String) = StageNative.stageWarmTransition(handle, id)

    /** Plays a response once on this stage's picture (the Song events picker's preview). */
    fun previewResponse(values: FloatArray) = StageNative.stageResponsePreview(handle, values)

    /** The Song event rows' lights and the cost budget as the last frame left them. */
    fun responderStatus(): FloatArray = StageNative.stageResponderStatus(handle)

    /** The pointers that are down right now, in y-up NDC; `n = 0` says every finger has lifted. */
    fun submitTouchPoints(
        xy: FloatArray,
        n: Int,
    ) = StageNative.stageSetTouch(handle, xy, n)

    fun setTouchSmear(
        on: Boolean,
        strength: Float,
    ) = StageNative.stageSetTouchSmear(handle, on, strength)

    fun beginParamMorph(seconds: Float) = StageNative.stageBeginParamMorph(handle, seconds)

    /** The glass sheet's blur region; see [StageView.setUiBlurRegion]. */
    fun setUiBlurRegion(
        left: Float,
        top: Float,
        right: Float,
        bottom: Float,
        strength: Float,
        cornerPx: Float,
    ) = StageNative.stageSetUiBlurRegion(handle, left, top, right, bottom, strength, cornerPx)

    /** Tap along: true on the tap that completes a streak on the beat this stage heard. */
    fun tapAlong(uptimeNs: Long): Boolean = StageNative.stageTapAlong(handle, uptimeNs)

    /** The next finished visual (no app UI), handed to [then] on the main thread. */
    fun requestStill(then: (Bitmap) -> Unit) {
        stillThen = then
        stillAsked++
        StageNative.stageStillRequest(handle)
        poll()
    }

    /** The surface from `surfaceCreated`, or null from `surfaceDestroyed`; returns at once, the stage applies it between frames. */
    fun setWindow(
        surface: Surface?,
        width: Int,
        height: Int,
    ) {
        StageNative.stageSetWindow(handle, surface, width, height)
        windowed = surface != null
        if (surface != null) sized(width, height)
        poll()
    }

    fun setSize(
        width: Int,
        height: Int,
    ) {
        StageNative.stageSetSize(handle, width, height)
        sized(width, height)
        poll()
    }

    /** The size of the surface native owns, as its holder reports it; the window itself never passes through here. */
    internal fun surfaceSized(
        width: Int,
        height: Int,
    ) {
        if (windowed && width == surfaceWidth && height == surfaceHeight) return
        windowed = true
        sized(width, height)
    }

    internal fun surfaceGone() {
        windowed = false
        surfaceWidth = 0
        surfaceHeight = 0
        redraws.answerAll()
    }

    /** What the app's view sees of itself, as `StageNative.STAGE_VIEW_*` bits. */
    fun setView(flags: Int) {
        StageNative.stageSetView(handle, flags)
        poll()
    }

    fun pause() = StageNative.stagePause(handle)

    fun resume() {
        StageNative.stageResume(handle)
        poll()
    }

    /**
     * `surfaceRedrawNeededAsync`: one frame now, even while the vsync is stopped. Returns at once; [drawn] runs exactly
     * once on the main thread, when the frame is on screen, when none will come, or after [REDRAW_LIMIT_MS]. Main thread.
     */
    fun redraw(drawn: Runnable) {
        val sequence = StageNative.stageRedraw(handle)
        if (sequence == 0L) {
            drawn.run()
            return
        }
        redraws.ask(sequence, drawn)
        main.postDelayed({ redrawOverdue(sequence) }, REDRAW_LIMIT_MS)
        poll()
    }

    fun gyroListens(wanted: Boolean): Boolean = StageNative.stageGyroListens(handle, wanted)

    fun gyroPush(
        x: Float,
        y: Float,
        z: Float,
        w: Float,
        displayRotation: Int,
    ) = StageNative.stageGyroPush(handle, x, y, z, w, displayRotation)

    /** Opens Record's tee; when it cannot open, native stops [recorder] as failed. False when this stage is gone. */
    fun recordStart(
        recorder: Long,
        session: Long,
        mark: RecordMark,
    ): Boolean = StageNative.stageRecordStart(handle, recorder, session, mark.tile, mark.width, mark.height, mark.placement, mark.corner)

    fun recordStop() = StageNative.stageRecordStop(handle)

    /** True when no tee is open or waiting to open, by a stage still ending after [close] too: the recorder and session may be freed. */
    val recordClosed: Boolean get() = StageNative.stageRecordClosed(handle)

    fun exportSceneFactory(
        sceneId: String,
        play: RenderPlay = RenderPlay(),
    ): SceneFactory {
        val id = sceneId
        val chosen = play
        return object : SceneFactory {
            override val sceneId: String = id
            override val play: RenderPlay = chosen
        }
    }

    private fun sized(
        width: Int,
        height: Int,
    ) {
        surfaceWidth = width
        surfaceHeight = height
        onSurfaceSizeChanged(width, height)
    }

    @Synchronized
    private fun pushLook(l: LookSnapshot) {
        StageNative.stageSetLook(
            handle,
            l.sceneId,
            l.params.frame(),
            l.lfos,
            l.adsrs,
            l.soundTuning?.toFloatArray(),
            l.reactions,
            l.reducedMotion,
            l.transitionId,
            l.transitionMs,
        )
        // The picture is megabytes, so it crosses only when it is another one; a drag of its blend or amount is a new
        // object over the same picture and sends those two values alone.
        val u = l.underlay
        val sent = sentUnderlay
        if (underlaySent && u === sent) {
            missingPicture = null
            return
        }
        if (u != null && sent != null && u.samePicture(sent)) {
            StageNative.stageSetUnderlayMix(handle, u.blend, u.amount)
        } else {
            val pixels = u?.pixels
            if (u != null && pixels == null) {
                // Not sent as a cleared picture: what is up stays until this one is decoded again.
                missingPicture = u.picture
                return
            }
            StageNative.stageSetUnderlay(handle, pixels, u?.width ?: 0, u?.height ?: 0, u?.blend ?: 0, u?.amount ?: 0f)
            // Native copied them and uploads its copy again after a new surface. A stage closed by now took nothing.
            if (handle != 0L) u?.picture?.taken()
        }
        missingPicture = null
        sentUnderlay = u
        underlaySent = true
    }

    /** Without the event descriptor, keeps the event poll going for a while: what a single frame of a stopped stage says is still read. */
    private fun poll() {
        if (eventFd != null) return
        if (Looper.myLooper() != main.looper) {
            main.post { poll() }
            return
        }
        pollUntilMs = SystemClock.uptimeMillis() + POLL_LINGER_MS
        if (posted || handle == 0L) return
        posted = true
        eventPoll()
    }

    /** Native's event descriptor on the main looper: [takeEvents] runs when a frame left events, and not otherwise. */
    private fun listenForEvents() {
        val fd = StageNative.stageEventFd(handle)
        if (fd < 0) return
        val pfd = ParcelFileDescriptor.adoptFd(fd)
        eventFd = pfd
        main.looper.queue.addOnFileDescriptorEventListener(
            pfd.fileDescriptor,
            MessageQueue.OnFileDescriptorEventListener.EVENT_INPUT,
        ) { _, _ ->
            takeEvents()
            MessageQueue.OnFileDescriptorEventListener.EVENT_INPUT
        }
    }

    /** The events of a stage with no descriptor; goes on while the stage draws or just did. */
    private fun eventPoll() {
        val h = handle
        if (h == 0L) return
        posted = false
        takeEvents()
        val draws = StageNative.stageState(h) and StageNative.STAGE_STATE_VSYNC != 0
        if (draws || SystemClock.uptimeMillis() < pollUntilMs) {
            posted = true
            main.postDelayed(eventTick, EVENT_POLL_MS)
        }
    }

    private fun takeEvents() {
        val h = handle
        if (h == 0L) return
        val events = StageNative.stageTakeEvents(h)
        if (events and StageNative.FRAME_REDRAWN != 0) redraws.answerThrough(StageNative.stageRedrawnSequence(h))
        if (events and StageNative.FRAME_LIQUID_CHANGED != 0) liquid.value = StageNative.stageLiquidMode(h)
        if (events and StageNative.FRAME_ERROR_CHANGED != 0) onShaderError(StageNative.stageError(h)?.ifEmpty { null })
        if (events and StageNative.FRAME_DIRECTOR_MOMENT != 0 && StageNative.stageTakeDirectorMoments(h) > 0) onDirectorStyleMoment()
        if (events and StageNative.FRAME_STILL_READY != 0) deliverStill(h)
    }

    /** A wedged frame must not hold the system's window back for good. */
    private fun redrawOverdue(sequence: Long) {
        if (redraws.answerThrough(sequence) > 0) Log.w(TAG, "a redraw was answered before its frame")
    }

    /** The still to whoever asked; one that cannot be read is asked for again. */
    private fun deliverStill(h: Long) {
        if (stillThen == null) return
        if (stillReading) {
            stillReadyFor = stillAsked
            return
        }
        stillReading = true
        stillReadyFor = -1
        val asked = stillAsked
        thread(name = "GeodeStill", isDaemon = true) {
            val still = readStill(h)
            main.post {
                stillReading = false
                val then = stillThen
                if (handle != h || then == null) return@post
                if (asked != stillAsked) {
                    // Asked for again mid-read: this frame is the older request's; a frame readied for the latest ask is read now.
                    if (stillReadyFor == stillAsked) deliverStill(h)
                    return@post
                }
                if (still == null) {
                    StageNative.stageStillRequest(h)
                    return@post
                }
                stillThen = null
                then(still)
            }
        }
    }

    private fun readStill(h: Long): Bitmap? {
        val size = IntArray(2)
        if (!StageNative.stageStillSize(h, size)) return null
        val pixels = ByteBuffer.allocateDirect(size[0] * size[1] * 4)
        if (!StageNative.stageStillRead(h, pixels)) return null
        return Bitmap.createBitmap(size[0], size[1], Bitmap.Config.ARGB_8888).apply { copyPixelsFromBuffer(pixels) }
    }

    /** Holds no reference to its [Stage], or the Cleaner could never run it. */
    private class Owned(
        @Volatile var handle: Long,
    ) : Runnable {
        override fun run() {
            val h = handle
            handle = 0L
            if (h != 0L) StageNative.stageDestroy(h)
        }
    }

    private companion object {
        const val TAG = "GeodeStage"

        /** The longest a redraw's answer waits for its frame. */
        const val REDRAW_LIMIT_MS = 1_000L

        /** Long enough for a stopped stage's one frame (a redraw, a still) to finish and be read. */
        const val POLL_LINGER_MS = 5_000L

        /** How often a stage with no event descriptor is asked for its events while it draws. */
        const val EVENT_POLL_MS = 50L

        /** One daemon thread for every stage in the process. */
        val CLEANER: Cleaner = Cleaner.create()
    }
}
