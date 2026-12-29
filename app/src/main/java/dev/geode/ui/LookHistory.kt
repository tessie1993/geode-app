package dev.geode.ui

import android.os.SystemClock
import dev.geode.engine.bridge.ParamsNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Looks' Undo as every writer of the look reaches it: a style, a preset and a pinch on the visual. Native holds the entries,
 * process-wide (core/viz/panel/ParamHistory); this records into it and mirrors whether there is one to take back.
 */
internal class LookHistory(
    private val recordLook: (before: FloatArray, style: String, nowMs: Long, discrete: Boolean) -> Int,
    private val takeBack: (into: FloatArray) -> String?,
    private val state: () -> Int,
    private val now: () -> Long,
) {
    private val _canUndo = MutableStateFlow(false)
    val canUndo: StateFlow<Boolean> = _canUndo

    fun record(
        before: SceneParams,
        style: String,
        discrete: Boolean,
    ) = show(recordLook(before.frame(), style, now(), discrete))

    /** The look before the last change, or null when there is none. */
    fun undo(): Look? {
        val params = FloatArray(SceneParams.FIELDS)
        val style = takeBack(params)
        show(state())
        return style?.let { Look(it, SceneParams.read(params)) }
    }

    class Look(
        val style: String,
        val params: SceneParams,
    )

    private fun show(bits: Int) {
        _canUndo.value = bits and ParamsNative.PARAM_HISTORY_UNDO != 0
    }

    companion object {
        val process: LookHistory by lazy {
            LookHistory(
                ParamsNative::paramHistoryRecord,
                ParamsNative::paramHistoryStep,
                ParamsNative::paramHistoryState,
                SystemClock::elapsedRealtime,
            )
        }
    }
}
