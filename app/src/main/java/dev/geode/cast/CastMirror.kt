package dev.geode.cast

import android.os.Handler
import android.os.Looper
import dev.geode.engine.bridge.CastNative
import dev.geode.engine.bridge.SoundNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

/**
 * The stage's live look, held for the cast's fallback renderer, which draws only while the stage draws
 * nothing (the app in the background); while the stage draws, the stream carries its own frames
 * (core/viz/frame/CastTee). The fallback follows what the phone's visual last showed (owner, 2026-11-02),
 * a style only previewed in the Styles grid included, which the saved live state deliberately leaves out.
 *
 * The UI feeds it ([follow], from `ui/cast/CastHost`, on every screen); `cast/` can't read the UI's state itself
 * (the layer rule keeps the UI package out of every other package). It follows that flow while the
 * screen is composed, the app in the background included, and keeps the last values once it goes
 * ([unfollow]). Until something has fed it, [look] is null and [CastStream] falls back to the saved live state.
 */
object CastMirror {
    /** A style, its params and the styles' knobs, as the stage draws them. */
    data class Look(
        val sceneId: String,
        val params: SceneParams,
        val styleKnobs: String,
    )

    @Volatile
    var look: Look? = null
        private set

    /** Told after [look] changed, on the thread that follows the UI; the running [CastStream] hands the look on. */
    @Volatile
    internal var onLook: (() -> Unit)? = null

    private val streamingFlow = MutableStateFlow(false)

    /**
     * True while a cast stream runs (TV or browser). The stream carries the stage's own frames (core/viz/frame/CastTee),
     * so the shell keeps the stage drawing while the app is open on another tab ([CastStream]).
     */
    val streaming: StateFlow<Boolean> = streamingFlow.asStateFlow()

    internal fun setStreaming(on: Boolean) {
        streamingFlow.value = on
    }

    /**
     * What the shell last saw of the stage (the `StageNative.STAGE_*` bits, written by `ui/StageRun`); 0 with no Activity.
     * The cast's render thread reads it natively, so it goes there too.
     */
    @Volatile
    var stageFlags: Int = 0
        set(value) {
            field = value
            CastNative.castRenderSetStageFlags(value)
        }

    /** Auto's step on a director moment, on the main thread; null while no Activity holds a session. */
    @Volatile
    var onDirectorMoment: (() -> Unit)? = null

    private val main = Handler(Looper.getMainLooper())

    /**
     * The cast's renderer reached a director moment (its render thread). Auto steps on it only while the
     * stage is not drawing, which is when the stage's own renderer stops counting them: without this a TV
     * cast from the background stayed on one style for the rest of the session. The rule is native
     * (core/viz/StageRun).
     */
    fun directorMoment() {
        val leads = SoundNative.stageRun(stageFlags or SoundNative.STAGE_CASTING) and SoundNative.STAGE_CAST_LEADS_AUTO != 0
        if (leads) main.post { onDirectorMoment?.invoke() }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var following: Job? = null

    /**
     * Follows [source] from now on; called again (a new Activity), it replaces the old source. The
     * job it returns is what [unfollow] takes.
     */
    @Synchronized
    fun follow(source: Flow<Look>): Job {
        following?.cancel()
        return scope
            .launch {
                source.collect {
                    look = it
                    onLook?.invoke()
                }
            }.also { following = it }
    }

    /**
     * Stops following once the UI that fed [follow] goes: the collector held its flows, and through
     * them that screen's state, for the life of the process. [look] keeps the last
     * value. A [job] another [follow] already replaced is left alone, so an old screen going
     * after a new one came never stops the new one.
     */
    @Synchronized
    fun unfollow(job: Job) {
        if (following !== job) return
        job.cancel()
        following = null
    }
}
