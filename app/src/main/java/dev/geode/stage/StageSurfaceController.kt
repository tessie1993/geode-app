package dev.geode.stage

import android.app.Presentation
import android.graphics.Rect
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.Process
import android.view.Display
import android.view.Gravity
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.view.WindowManager
import android.widget.FrameLayout
import androidx.annotation.RequiresApi
import dev.geode.data.DisplayPanel
import dev.geode.data.PerformanceSettings
import dev.geode.engine.bridge.StageNative
import dev.geode.geodeContainer
import java.lang.ref.WeakReference

/**
 * Layout/display/sensor/performance owner for GameActivity's real [SurfaceView].
 *
 * GameActivity's direct native callbacks own `ANativeWindow` create/resize/destroy; this controller only tells the
 * retained Stage what the View can currently show and how large its surface is, answers the system's redraw requests
 * once the Stage has drawn (`surfaceRedrawNeededAsync`, which the native callback has no form of), and moves the same
 * View between the Activity and a [Presentation].
 */
class StageSurfaceController(
    val surfaceView: SurfaceView,
    val activityRoot: FrameLayout,
) : StageSurfaceOwner,
    SensorEventListener {
    private val context = surfaceView.context
    private val holder = surfaceView.holder
    private val sensors = context.getSystemService(SensorManager::class.java)
    private val displays = context.getSystemService(DisplayManager::class.java)
    private val mainHandler = Handler(Looper.getMainLooper())

    // The game rotation vector, not the plain one: no magnetometer, so a speaker cannot swing the view.
    private val tilt = sensors?.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)

    @Volatile
    private var released = false

    @Volatile
    private var attachedStage: Stage? = null

    /** Null until the host has actually stated pause or resume; native's current state is left alone before then. */
    private var paused: Boolean? = null
    private var pendingPerformance: PerformanceSettings? = null
    private var liveRates = FloatArray(0)

    /** A redraw was asked for with no Stage to draw it: the next one attached to this surface does. */
    private var redrawOwed = false

    private var bufferWidth = 0
    private var bufferHeight = 0
    private val blur = FloatArray(BLUR_FIELDS)
    private var blurInWindow = false
    private val sentBlur = FloatArray(BLUR_FIELDS)
    private var blurSent = false
    private val windowLocation = IntArray(2)

    // Activity layout is remembered while the same view is owned by a Presentation.
    private var hostRect: Rect? = null
    private var hostAlpha = 1f
    private var presentation: Presentation? = null

    private var observedTree: ViewTreeObserver? = null
    private var observedDisplayKey: DisplayKey? = null

    @Volatile
    private var tiltOn = false
    private var tiltThread: HandlerThread? = null

    @Volatile
    private var tiltDisplay: Display? = null

    @Volatile
    private var tiltGeneration = 0L

    /** The attached Stage. Compose reads this only after `AppContent` has synchronously attached the retained Stage. */
    val stage: Stage
        get() = checkNotNull(currentStage()) { "StageSurfaceController has no attached Stage" }

    /**
     * The user's keep-screen-on choice. A [Presentation] keeps the screens on whatever it says, since a stopped
     * Activity hides its presentation; back in the Activity the choice as it is by then holds again.
     */
    var keepScreenOn: Boolean = false
        set(on) {
            field = on
            syncKeepScreenOn()
        }

    /** The camera's "Tilt phone to look" setting; native says when the sensor runs. */
    @Volatile
    var gyroWanted: Boolean = false
        set(on) {
            field = on
            if (!released) syncTilt()
        }

    /** The display currently showing [surfaceView], including a Presentation's display. */
    val display: Display?
        get() = surfaceView.display

    /** The surface view's current layout width in pixels. */
    val width: Int
        get() = surfaceView.width

    /** The surface view's current layout height in pixels. */
    val height: Int
        get() = surfaceView.height

    private val attachStateListener =
        object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) {
                if (released) return
                updateObservers()
                syncDisplay()
                restate(attached = true)
            }

            override fun onViewDetachedFromWindow(v: View) {
                // isAttachedToWindow can still be true here, so the detach is stated outright.
                removeObservers()
                if (!released) restate(attached = false)
            }
        }

    private val globalLayoutListener =
        ViewTreeObserver.OnGlobalLayoutListener {
            if (released) return@OnGlobalLayoutListener
            syncDisplay()
            restate()
            sendBlur()
        }

    private val surfaceCallback =
        object : SurfaceHolder.Callback2 {
            override fun surfaceCreated(holder: SurfaceHolder) = Unit

            override fun surfaceChanged(
                holder: SurfaceHolder,
                format: Int,
                width: Int,
                height: Int,
            ) {
                currentStage()?.surfaceSized(width, height)
            }

            // The system asks through the async form; the plain one has no answer to give later.
            override fun surfaceRedrawNeeded(holder: SurfaceHolder) = Unit

            override fun surfaceRedrawNeededAsync(
                holder: SurfaceHolder,
                drawingFinished: Runnable,
            ) {
                val stage = currentStage()
                if (stage == null) {
                    redrawOwed = true
                    drawingFinished.run()
                } else {
                    stage.redraw(drawingFinished)
                }
            }

            override fun surfaceDestroyed(holder: SurfaceHolder) {
                redrawOwed = false
                currentStage()?.surfaceGone()
            }
        }

    private fun windowVisibilityChanged() {
        if (!released) restate(attached = surfaceView.isAttachedToWindow)
    }

    // API 34 has a tree listener. On 33 a zero-size sibling in the same window hears the change instead.
    private val windowVisibilityListener: Any? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            WindowVisibilityApi34.listener(::windowVisibilityChanged)
        } else {
            null
        }
    private val windowVisibilityProbe: View? =
        if (windowVisibilityListener == null) WindowVisibilityProbe(surfaceView, ::windowVisibilityChanged) else null

    private val displayListener =
        object : DisplayManager.DisplayListener {
            override fun onDisplayAdded(displayId: Int) = Unit

            override fun onDisplayRemoved(displayId: Int) {
                if (!released && displayId == observedDisplayKey?.displayId) {
                    syncDisplay()
                    restate()
                }
            }

            override fun onDisplayChanged(displayId: Int) {
                if (!released && displayId == (display?.displayId ?: observedDisplayKey?.displayId)) {
                    syncDisplay()
                    restate()
                }
            }
        }

    init {
        // GameActivity already owns the native window callbacks on this holder; its callback was added first and runs first.
        surfaceView.addOnAttachStateChangeListener(attachStateListener)
        holder.addCallback(surfaceCallback)
        displays?.registerDisplayListener(displayListener, mainHandler)
        updateObservers()
        syncDisplay()
    }

    /** Claims this Stage and replays controller-owned settings that arrived before the claim. */
    fun attach(stage: Stage) {
        if (released) return
        if (attachedStage === stage && stage.view.get() === this) {
            restate()
            syncTilt()
            return
        }
        attachedStage?.let(::detach)
        attachedStage = stage
        stage.view = WeakReference(this)
        stage.bindGameActivityHost()
        blurSent = false
        replaySettings(stage)
        replaySurfaceSize(stage)
        if (redrawOwed) {
            redrawOwed = false
            stage.redraw {}
        }
    }

    /** Detaches only [stage], and only while this controller still owns it. The Stage remains alive. */
    fun detach(stage: Stage) {
        if (released || attachedStage !== stage) return
        val owned = stage.view.get() === this
        attachedStage = null
        stopTilt()
        if (owned) {
            stage.unbindGameActivityHost()
            stage.surfaceGone()
            stage.setView(0)
            stage.view = WeakReference(null)
        }
    }

    /** Detaches and unregisters everything. It deliberately never calls [Stage.close]. */
    fun release() {
        if (released) return
        released = true
        val stage = attachedStage
        val owned = stage != null && stage.view.get() === this
        attachedStage = null
        stopTilt()
        if (owned) {
            stage.unbindGameActivityHost()
            stage.surfaceGone()
            stage.setView(0)
            stage.view = WeakReference(null)
        }
        surfaceView.removeOnAttachStateChangeListener(attachStateListener)
        holder.removeCallback(surfaceCallback)
        removeObservers()
        displays?.unregisterDisplayListener(displayListener)
        presentation = null
    }

    /**
     * Settings › Performance for this surface: quality and the render resolution (the window buffer's size).
     * The frame rate is the stored pick as this surface's display runs it; the surface alone votes it. Before
     * [attach], the values wait for replay.
     */
    fun applyPerformance(settings: PerformanceSettings) {
        if (released) return
        pendingPerformance = settings
        currentStage()?.let { stage ->
            stage.performance = settings
            stage.setLiveFps(settings.fpsCap, refreshRates())
        }
        sizeBuffer()
    }

    /** The refresh rates of this surface's display at its current resolution; empty before it has a display. */
    private fun refreshRates(): FloatArray {
        val current = display ?: return FloatArray(0)
        val mode = current.mode
        return current.supportedModes
            .filter { it.physicalWidth == mode.physicalWidth && it.physicalHeight == mode.physicalHeight }
            .map { it.refreshRate }
            .distinct()
            .sorted()
            .toFloatArray()
    }

    /**
     * Places the Activity-owned surface inside [activityRoot]. Coordinates are Activity-root pixels. While a
     * Presentation owns the view, the values are remembered but do not alter the Presentation surface.
     */
    fun layoutHost(
        rect: Rect,
        alpha: Float,
    ) {
        if (released) return
        hostRect = Rect(rect)
        hostAlpha = alpha.coerceIn(0f, 1f)
        if (presentation != null) return
        applyHostLayout()
        restate()
        sendBlur()
    }

    /** Moves this same surface into [presentation]; the caller still owns show, dismiss and failure recovery. */
    fun moveToPresentation(presentation: Presentation) {
        if (released) return
        this.presentation = presentation
        (surfaceView.parent as? ViewGroup)?.removeView(surfaceView)
        surfaceView.alpha = 1f
        var moved = false
        try {
            presentation.setContentView(
                surfaceView,
                ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                ),
            )
            moved = true
        } finally {
            if (!moved) restoreToActivity()
        }
        syncKeepScreenOn()
        if (!released) {
            syncDisplay()
            restate()
        }
    }

    /** Re-inserts the surface at index 0, behind the Compose sibling, and restores its remembered host layout. */
    fun restoreToActivity() {
        presentation = null
        // Several exit paths call this for one hand-back: a view already home must not lose its surface again.
        if (surfaceView.parent !== activityRoot || activityRoot.indexOfChild(surfaceView) != 0) {
            (surfaceView.parent as? ViewGroup)?.removeView(surfaceView)
            activityRoot.addView(surfaceView, 0, hostLayoutParams())
        }
        applyHostLayout()
        syncKeepScreenOn()
        if (!released) {
            updateObservers()
            syncDisplay()
            restate()
        }
    }

    /** A display, density, orientation or window-size change can alter both the panel and the render buffer. */
    fun onConfigurationChanged() {
        if (released) return
        syncDisplay()
        restate()
    }

    /**
     * Frosted glass for a Compose sheet floating over this visual. The sheet lives in another layer, so a
     * [android.graphics.RenderEffect] blur there never sees the visual's pixels; the visual blurs the region under the
     * sheet itself (`core/viz/UiBlurPass`) and the sheet draws its translucent glass over that.
     *
     * [left], [top], [right], [bottom] are the sheet's bounds over this view's width and height, 0..1 with y
     * down. [strength] 0..1 mixes the blur in (0 = off, no GPU work). [cornerPx] is the sheet's corner radius
     * in this view's pixels. Call when one of them changes; the stage keeps the region.
     */
    fun setUiBlurRegion(
        left: Float,
        top: Float,
        right: Float,
        bottom: Float,
        strength: Float,
        cornerPx: Float,
    ) {
        if (released) return
        blurInWindow = false
        storeBlur(left, top, right, bottom, strength, cornerPx)
    }

    /**
     * [setUiBlurRegion] with the sheet's bounds in window pixels. The fractions are worked out against this view's
     * place and size whenever either changes, so the region follows a rotation, a resize or a first layout.
     */
    fun setUiBlurWindowRect(
        left: Float,
        top: Float,
        right: Float,
        bottom: Float,
        strength: Float,
        cornerPx: Float,
    ) {
        if (released) return
        blurInWindow = true
        storeBlur(left, top, right, bottom, strength, cornerPx)
    }

    private fun storeBlur(
        left: Float,
        top: Float,
        right: Float,
        bottom: Float,
        strength: Float,
        cornerPx: Float,
    ) {
        blur[0] = left
        blur[1] = top
        blur[2] = right
        blur[3] = bottom
        blur[4] = strength
        blur[5] = cornerPx
        sendBlur()
    }

    /** The host's pause and resume (the Activity's), as decided by `StageRunEffect` rather than raw `onPause`. */
    fun onPause() {
        if (released) return
        paused = true
        currentStage()?.pause()
        syncTilt()
    }

    /** The host's pause and resume (the Activity's), as decided by `StageRunEffect` rather than raw `onPause`. */
    fun onResume() {
        if (released) return
        paused = false
        currentStage()?.resume()
        syncTilt()
    }

    override fun onSensorChanged(event: SensorEvent) {
        val generation = tiltGeneration
        if (!tiltOn || generation == 0L) return // one queued as the sensor stopped would start a new session
        val stage = currentStage() ?: return
        val values = event.values
        if (values.size < 4 || generation != tiltGeneration || !tiltOn) return
        stage.gyroPush(values[0], values[1], values[2], values[3], tiltDisplay?.rotation ?: 0)
    }

    override fun onAccuracyChanged(
        sensor: Sensor?,
        accuracy: Int,
    ) = Unit

    private fun currentStage(): Stage? {
        val stage = attachedStage ?: return null
        return if (!released && stage.view.get() === this) stage else null
    }

    private fun replaySettings(stage: Stage) {
        pendingPerformance?.let { settings ->
            stage.performance = settings
            stage.setLiveFps(settings.fpsCap, refreshRates())
        }
        // A retained Stage may still carry the previous controller's blur when none has been set yet.
        sendBlur()
        when (paused) {
            true -> stage.pause()
            false -> stage.resume()
            null -> Unit
        }
        sizeBuffer()
        restate()
        syncTilt()
    }

    /** What the view sees of itself, as is. */
    private fun restate(attached: Boolean = surfaceView.isAttachedToWindow) {
        val flags =
            (if (attached) StageNative.STAGE_VIEW_ATTACHED else 0) or
                (if (surfaceView.windowVisibility == View.VISIBLE) StageNative.STAGE_VIEW_WINDOW_VISIBLE else 0) or
                (if (surfaceView.isShown) StageNative.STAGE_VIEW_SHOWN else 0) or
                (if (surfaceView.alpha > 0f) StageNative.STAGE_VIEW_OPAQUE else 0)
        currentStage()?.setView(flags)
        syncTilt()
    }

    private fun updateObservers() {
        val next = if (surfaceView.isAttachedToWindow) surfaceView.viewTreeObserver else null
        if (observedTree === next) return
        removeObservers()
        observedTree = next
        next?.addOnGlobalLayoutListener(globalLayoutListener)
        if (next == null) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            windowVisibilityListener?.let { WindowVisibilityApi34.add(next, it) }
        } else {
            // Posted: this runs inside the parent's attach dispatch, which must not see its children change.
            surfaceView.post(::placeWindowVisibilityProbe)
        }
    }

    private fun removeObservers() {
        val tree = observedTree ?: return
        if (tree.isAlive) {
            tree.removeOnGlobalLayoutListener(globalLayoutListener)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                windowVisibilityListener?.let { WindowVisibilityApi34.remove(tree, it) }
            }
        }
        observedTree = null
    }

    private fun placeWindowVisibilityProbe() {
        val probe = windowVisibilityProbe ?: return
        if (released || observedTree == null) return
        val parent = surfaceView.parent as? ViewGroup ?: return
        if (probe.parent === parent) return
        (probe.parent as? ViewGroup)?.removeView(probe)
        parent.addView(probe, ViewGroup.LayoutParams(0, 0))
    }

    private fun syncDisplay() {
        if (released) return
        syncDisplayKey()
        tiltDisplay = display
        if (display == null) return
        sizeBuffer()
        // A move to another display (a fold, a second screen) can change which rates show the stored pick.
        val rates = refreshRates()
        if (!rates.contentEquals(liveRates)) {
            liveRates = rates
            pendingPerformance?.let { currentStage()?.setLiveFps(it.fpsCap, rates) }
        }
    }

    /**
     * The render resolution the Android way: tells native the display's panel and modes and this view's size, then
     * fixes the window buffer to the size native published. Full size follows the layout again. Restated on every
     * layout size (rotation, a multi-window resize, a fold, a Presentation move) and setting; the holder keeps it
     * across a surface's recreation. Main thread, as `setFixedSize` asks.
     */
    private fun sizeBuffer() {
        val performance = context.geodeContainer.performance
        performance.view(DisplayPanel.of(display), width, height)
        val published = performance.resolution.value
        if (published.bufferWidth <= 0) return
        if (published.bufferWidth == bufferWidth && published.bufferHeight == bufferHeight) return
        bufferWidth = published.bufferWidth
        bufferHeight = published.bufferHeight
        if (bufferWidth == width && bufferHeight == height) holder.setSizeFromLayout() else holder.setFixedSize(bufferWidth, bufferHeight)
        if (blur[4] > 0f) sendBlur()
    }

    /** The edges are fractions of the view; the corner is in pixels, so it is the buffer's. Only a change is sent. */
    private fun sendBlur() {
        val stage = currentStage() ?: return
        val w = width.toFloat()
        val h = height.toFloat()
        val toBuffer = if (w > 0f && bufferWidth > 0) bufferWidth / w else 1f
        val corner = blur[5] * toBuffer
        if (!blurInWindow) {
            sendBlur(stage, blur[0], blur[1], blur[2], blur[3], blur[4], corner)
        } else if (w > 0f && h > 0f) {
            surfaceView.getLocationInWindow(windowLocation)
            val x = windowLocation[0]
            val y = windowLocation[1]
            sendBlur(stage, (blur[0] - x) / w, (blur[1] - y) / h, (blur[2] - x) / w, (blur[3] - y) / h, blur[4], corner)
        } else {
            sendBlur(stage, 0f, 0f, 0f, 0f, 0f, corner)
        }
    }

    private fun sendBlur(
        stage: Stage,
        left: Float,
        top: Float,
        right: Float,
        bottom: Float,
        strength: Float,
        cornerPx: Float,
    ) {
        val same =
            blurSent &&
                sentBlur[0] == left &&
                sentBlur[1] == top &&
                sentBlur[2] == right &&
                sentBlur[3] == bottom &&
                sentBlur[4] == strength &&
                sentBlur[5] == cornerPx
        if (same) return
        sentBlur[0] = left
        sentBlur[1] = top
        sentBlur[2] = right
        sentBlur[3] = bottom
        sentBlur[4] = strength
        sentBlur[5] = cornerPx
        blurSent = true
        stage.setUiBlurRegion(left, top, right, bottom, strength, cornerPx)
    }

    /** The surface may already be up when a Stage is claimed: its size is stated at once, never its window. */
    private fun replaySurfaceSize(stage: Stage) {
        if (!holder.surface.isValid) return
        val frame = holder.surfaceFrame
        if (frame.width() > 0 && frame.height() > 0) stage.surfaceSized(frame.width(), frame.height())
    }

    private fun syncDisplayKey() {
        val currentDisplay = display
        if (currentDisplay == null) {
            observedDisplayKey = null
            return
        }
        val currentMode = currentDisplay.mode
        observedDisplayKey =
            DisplayKey(
                displayId = currentDisplay.displayId,
                modeId = currentMode.modeId,
                physicalWidth = currentMode.physicalWidth,
                physicalHeight = currentMode.physicalHeight,
                refreshRate = currentMode.refreshRate,
            )
    }

    private fun hostLayoutParams(): FrameLayout.LayoutParams {
        val rect =
            hostRect ?: return FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        // Physical left/top: the rect is in Activity-root pixels, so it must not mirror in RTL.
        return FrameLayout
            .LayoutParams(rect.width().coerceAtLeast(0), rect.height().coerceAtLeast(0), Gravity.TOP or Gravity.LEFT)
            .apply {
                leftMargin = rect.left
                topMargin = rect.top
            }
    }

    private fun applyHostLayout() {
        if (surfaceView.parent !== activityRoot) return
        val next = hostLayoutParams()
        val now = surfaceView.layoutParams as? FrameLayout.LayoutParams
        val same =
            now != null &&
                now.width == next.width &&
                now.height == next.height &&
                now.gravity == next.gravity &&
                now.leftMargin == next.leftMargin &&
                now.topMargin == next.topMargin
        // Called from Compose's layout pass: an unchanged rect must not request another View layout.
        if (!same) surfaceView.layoutParams = next
        if (surfaceView.alpha != hostAlpha) surfaceView.alpha = hostAlpha
    }

    /** The one writer of the flag: the user's choice, or a presentation that is up. */
    private fun syncKeepScreenOn() {
        val shown = presentation
        surfaceView.keepScreenOn = keepScreenOn || shown != null
        shown?.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun syncTilt() {
        val sensor = tilt ?: return
        val stage = currentStage()
        val on = stage != null && stage.gyroListens(gyroWanted)
        tiltDisplay = display
        if (on == tiltOn) return
        // Only a registration the sensor service took counts as on, so a refused one is tried again next sync.
        if (on) {
            val thread = HandlerThread("GeodeTilt", Process.THREAD_PRIORITY_DEFAULT).apply { start() }
            tiltGeneration++
            tiltThread = null
            tiltOn = sensors?.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME, Handler(thread.looper)) == true
            if (tiltOn) {
                tiltThread = thread
            } else {
                thread.quitSafely()
            }
        } else {
            stopTilt()
        }
    }

    private fun stopTilt() {
        tiltOn = false
        tiltGeneration++
        sensors?.unregisterListener(this)
        tiltThread?.quitSafely()
        tiltThread = null
        tiltDisplay = null
    }

    private data class DisplayKey(
        val displayId: Int,
        val modeId: Int,
        val physicalWidth: Int,
        val physicalHeight: Int,
        val refreshRate: Float,
    )

    private companion object {
        /** [setUiBlurRegion]'s left, top, right, bottom, strength and corner. */
        const val BLUR_FIELDS = 6
    }
}

@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
private object WindowVisibilityApi34 {
    fun listener(changed: () -> Unit): Any = ViewTreeObserver.OnWindowVisibilityChangeListener { changed() }

    fun add(
        tree: ViewTreeObserver,
        listener: Any,
    ) = tree.addOnWindowVisibilityChangeListener(listener as ViewTreeObserver.OnWindowVisibilityChangeListener)

    fun remove(
        tree: ViewTreeObserver,
        listener: Any,
    ) = tree.removeOnWindowVisibilityChangeListener(listener as ViewTreeObserver.OnWindowVisibilityChangeListener)
}

private class WindowVisibilityProbe(
    host: View,
    private val changed: () -> Unit,
) : View(host.context) {
    init {
        visibility = GONE
    }

    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        changed()
    }
}
