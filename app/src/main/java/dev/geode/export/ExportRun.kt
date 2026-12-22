package dev.geode.export

import android.content.res.Resources
import dev.geode.R
import dev.geode.engine.bridge.ExportNative
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.DelicateCoroutinesApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

object ExportRun {
    val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    data class State(
        val running: Boolean = false,
        val progress: Float? = null,
        val label: String = "",
        val secondsRemaining: Long? = null,
    )

    /** The native estimate of the time left (core/output/RenderEta), made by the first sample of the process. */
    private val eta = lazy { ExportNative.renderEtaCreate() }

    private val _state = MutableStateFlow(State())
    val state: StateFlow<State> = _state

    val running: Boolean get() = _state.value.running

    @Volatile
    var cancelRequested: Boolean = false
        private set

    /**
     * The coroutine running the render now, kept here rather than in the controller that started
     * it. The controller belongs to the UI's session and is rebuilt when the Activity is; the render
     * is not. A Cancel pressed on the rebuilt UI used to set a flag on the new controller that the
     * old render's `isCancelled` lambda never read, so the button did nothing. Held process-wide,
     * any caller can stop the one render there is.
     */
    @Volatile
    private var job: Job? = null

    /**
     * Starts [block] as the render on [scope] and remembers it for [requestCancel]. Call after
     * [begin]; the block's own `finally` should call [finish]. ATOMIC: a render cancelled before it was
     * dispatched still starts, so that `finally` runs and [running] cannot stay true for good.
     */
    @OptIn(DelicateCoroutinesApi::class)
    fun launch(block: suspend CoroutineScope.() -> Unit): Job = scope.launch(start = CoroutineStart.ATOMIC, block = block).also { job = it }

    /**
     * Stops the render, whoever asks: the Cancel button (whichever controller drew it), or
     * [ExportService] when the platform times the foreground service out.
     *
     * Two levers, because neither reaches everything alone. The flag is what the encoders' frame
     * loops poll: they run blocking GL and MediaCodec work with no suspension point, so a
     * cancelled job would carry on to the last frame, and the flag is also what sends them down
     * their own cleanup (the pending MediaStore row or SAF document deleted, scratch loops
     * discarded). Cancelling the job then ends whatever is suspended (the loudness read, the step
     * from loop render to extend, the gap between batch tracks) and makes the run end as
     * cancelled: the callers' `catch` blocks see a [kotlinx.coroutines.CancellationException],
     * reset their UI state and rethrow, and their `finally` still calls [finish], which is what
     * stops [ExportService].
     */
    fun requestCancel() {
        cancelRequested = true
        job?.cancel()
    }

    fun begin(label: String) {
        resetEta()
        cancelRequested = false
        _state.value = State(running = true, progress = null, label = label)
    }

    /**
     * [steady] is false for the quick lead-in phase (the audio transcode): it moves the
     * bar but says nothing about how fast the render will go, so the estimate skips it.
     */
    fun publish(
        progress: Float,
        steady: Boolean = true,
        atMs: Long = android.os.SystemClock.elapsedRealtime(),
    ) {
        val current = _state.value
        if (!current.running) return
        val clamped = progress.coerceIn(0f, 1f)
        val seconds = ExportNative.renderEtaSample(eta.value, clamped, atMs, steady)
        _state.value =
            current.copy(progress = clamped, secondsRemaining = seconds.takeIf { it != ExportNative.RENDER_ETA_UNKNOWN })
    }

    /** The time left in the user's words; which phrase and its count are native's (core/output/RenderEta). */
    fun describeEta(
        res: Resources,
        secondsRemaining: Long,
    ): String {
        val count = ExportNative.renderEtaPhraseCount(secondsRemaining)
        return when (ExportNative.renderEtaPhrase(secondsRemaining)) {
            ExportNative.ETA_ALMOST_DONE -> res.getString(R.string.export_eta_almost_done)
            ExportNative.ETA_ABOUT_A_MINUTE -> res.getString(R.string.export_eta_one_minute)
            ExportNative.ETA_MINUTES -> res.getQuantityString(R.plurals.export_eta_minutes, count, count)
            else -> res.getQuantityString(R.plurals.export_eta_hours, count, count)
        }
    }

    private fun resetEta() {
        if (eta.isInitialized()) ExportNative.renderEtaReset(eta.value)
    }

    fun finish() {
        job = null
        resetEta()
        _state.value = State()
    }
}
