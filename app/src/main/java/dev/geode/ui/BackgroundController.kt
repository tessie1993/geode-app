package dev.geode.ui

import android.app.Application
import android.net.Uri
import dev.geode.RingLog
import dev.geode.data.BackgroundPixels
import dev.geode.data.BackgroundPrefs
import dev.geode.data.BackgroundPrefsStore
import dev.geode.data.MediaStoreSource
import dev.geode.data.WriteCoalescer
import dev.geode.engine.bridge.VizNative
import dev.geode.viz.BackgroundImage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What the live renderer (or an export) should push into `NativeViz.setUnderlay` right now. */
data class BackgroundPushState(
    val pixels: BackgroundPixels?,
    val blend: Int,
    val amount: Float,
)

/** A picture's decode and blur take long enough that saves queued behind them would miss the teardown flush. */
@OptIn(ExperimentalCoroutinesApi::class)
private val decodeLane: CoroutineDispatcher = Dispatchers.IO.limitedParallelism(1)

/** A child of this scope, cancelled with it, that does not take the scope's own lane. */
internal fun CoroutineScope.launchDecode(block: suspend CoroutineScope.() -> Unit): Job = launch(decodeLane, block = block)

/**
 * Owns the background image: picking it, persisting the choice, and decoding it (blurred,
 * dimmed, centre-cropped) to whatever pixel size the live surface or an export is currently
 * rendering at.
 *
 * No [Host] here: unlike most controllers this one never calls back into [PlayerSession] — it
 * only reads/writes its own [BackgroundPrefsStore] and publishes [prefs]/[push] for the UI and
 * [dev.geode.ui.EnginePlumbing] to read, so a back-reference would have nothing to carry.
 */
internal class BackgroundController(
    private val application: Application,
    private val storeScope: CoroutineScope,
    private val store: BackgroundPrefsStore,
    private val mediaStore: MediaStoreSource,
) {
    private val _prefs = MutableStateFlow(store.load())
    val prefs: StateFlow<BackgroundPrefs> = _prefs

    private val _push =
        MutableStateFlow(BackgroundPushState(null, VizNative.underlayBlendOf(_prefs.value.blend), _prefs.value.amount))
    val push: StateFlow<BackgroundPushState> = _push

    // A slider drag reports every point; the prefs file is written once it pauses (see WriteCoalescer).
    private val saver = WriteCoalescer(storeScope, SAVE_QUIET_MS, SAVE_MAX_WAIT_MS, Dispatchers.IO) { store.save(_prefs.value) }

    // Read/written on scope (Main.immediate) only.
    private var renderWidth = 0
    private var renderHeight = 0
    private var decodeGeneration = 0
    private var redecodeJob: Job? = null

    /** Checks the persisted image is still readable; clears and notes it (no crash) if not. */
    fun start() {
        val uri = _prefs.value.uri ?: return
        storeScope.launch {
            if (!mediaStore.isReadable(Uri.parse(uri))) {
                RingLog.note(TAG, "persisted background image is no longer readable, clearing")
                withContext(Dispatchers.Main.immediate) { clear() }
            }
        }
    }

    /** A slider's last move goes to disk now rather than after its quiet period. */
    fun flush() = saver.flush()

    fun pick(uri: Uri) {
        storeScope.launch { mediaStore.keepReadAccess(listOf(uri)) }
        // Android keeps one grant per uri: giving back the old one when it is the same image drops the new one too.
        if (_prefs.value.uri != uri.toString()) releasePermission(_prefs.value.uri)
        setPrefs(_prefs.value.copy(uri = uri.toString()))
        saver.flush()
    }

    fun clear() {
        releasePermission(_prefs.value.uri)
        setPrefs(_prefs.value.copy(uri = null))
        saver.flush()
    }

    fun setBlend(blend: Int) = setPrefs(_prefs.value.copy(blend = VizNative.underlayBlendName(blend)), redecode = false)

    fun setAmount(amount: Float) = setPrefs(_prefs.value.copy(amount = VizNative.underlayClampAmount(amount)), redecode = false)

    // Debounced: CrystalSlider reports every point of a drag, and a full decode (bitmap decode,
    // crop, scale, blur) is too heavy to redo for each of them - see redecode()'s debounceMs.
    fun setBlurRadius(radius: Int) =
        setPrefs(_prefs.value.copy(blurRadius = VizNative.underlayClampBlur(radius)), debounceMs = SLIDER_DEBOUNCE_MS)

    fun setDim(dim: Float) = setPrefs(_prefs.value.copy(dim = VizNative.underlayClampDim(dim)), debounceMs = SLIDER_DEBOUNCE_MS)

    /** The GL surface's (or an offscreen target's) current pixel size; redecodes on a real change. */
    fun setRenderSize(
        width: Int,
        height: Int,
    ) {
        if (width <= 0 || height <= 0) return
        if (width == renderWidth && height == renderHeight) return
        renderWidth = width
        renderHeight = height
        redecode(0L)
    }

    /**
     * Decodes [gone] again for a stage that never got it: an earlier one took its pixels. The stage asks on every look
     * until it has them, so an ask while a decode runs, or for a picture replaced since, starts nothing.
     */
    fun rebake(gone: BackgroundPixels) {
        if (_push.value.pixels !== gone || redecodeJob?.isActive == true) return
        redecode(0L, gone)
    }

    /** Releases the read grant [pick] took, if any - a permission never released is a permission leak. */
    private fun releasePermission(uri: String?) {
        if (uri == null) return
        storeScope.launch { mediaStore.releaseReadAccess(Uri.parse(uri)) }
    }

    private fun setPrefs(
        next: BackgroundPrefs,
        redecode: Boolean = true,
        debounceMs: Long = 0L,
    ) {
        _prefs.value = next
        saver.request()
        if (redecode) {
            redecode(debounceMs)
        } else {
            // Blend/amount are not baked into the decoded pixels (see BackgroundImage), so a
            // change to either only needs a re-push, never a re-decode.
            _push.value = _push.value.copy(blend = VizNative.underlayBlendOf(next.blend), amount = next.amount)
        }
    }

    /** [gone] when the same picture is decoded again, and it goes on being that picture. */
    private fun redecode(
        debounceMs: Long,
        gone: BackgroundPixels? = null,
    ) {
        redecodeJob?.cancel()
        val p = _prefs.value
        val uri = p.uri
        val generation = ++decodeGeneration
        if (uri == null || renderWidth <= 0 || renderHeight <= 0) {
            _push.value = BackgroundPushState(null, VizNative.underlayBlendOf(p.blend), p.amount)
            return
        }
        redecodeJob =
            storeScope.launchDecode {
                // A slider still mid-drag cancels this delay (redecodeJob?.cancel() above) before
                // it ever reaches the decode itself, so a fast drag never queues more than one.
                if (debounceMs > 0) delay(debounceMs)
                val attempt =
                    runCatching {
                        BackgroundImage.decode(application, Uri.parse(uri), renderWidth, renderHeight, p.blurRadius, p.dim)
                    }
                (attempt.exceptionOrNull() as? CancellationException)?.let { throw it }
                val decoded = attempt.getOrNull()
                val outOfMemory = attempt.exceptionOrNull() is OutOfMemoryError
                withContext(Dispatchers.Main.immediate) {
                    // A newer pick/resize/pref change already started its own decode; this one is stale.
                    if (generation != decodeGeneration) return@withContext
                    redecodeJob = null // before the push: a stage may ask for the picture again at once
                    // Blend and amount can change without a redecode, so read them now, not from [p].
                    val now = _prefs.value
                    val blend = VizNative.underlayBlendOf(now.blend)
                    when {
                        decoded != null -> {
                            val picture = if (gone != null) decoded.asBakeOf(gone) else decoded
                            _push.value = BackgroundPushState(picture, blend, now.amount)
                        }
                        // A picture that decoded before may only be out of reach for a moment.
                        outOfMemory || gone != null -> {
                            RingLog.note(TAG, "background image did not decode this time, keeping the choice")
                            _push.value = BackgroundPushState(null, blend, now.amount)
                        }
                        else -> {
                            RingLog.note(TAG, "background image failed to decode, clearing")
                            clear()
                        }
                    }
                }
            }
    }

    private companion object {
        const val TAG = "BackgroundController"

        /** Long enough to swallow a slider drag's whole stream of onValueChange calls as one decode. */
        const val SLIDER_DEBOUNCE_MS = 200L
        const val SAVE_QUIET_MS = 300L
        const val SAVE_MAX_WAIT_MS = 1_000L
    }
}
