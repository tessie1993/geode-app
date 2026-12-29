package dev.geode.ui

import android.os.SystemClock
import dev.geode.engine.bridge.ParamsNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Looks' Undo as every writer of the look reaches it: a style, a preset, a pinch on the visual and a turned knob. Native
 * holds the entries, process-wide (core/viz/panel/ParamHistory); this records into it and mirrors whether there is one to
 * take back.
 *
 * Native keeps an entry's style as the text it was given and hands it back as it was, so the knobs of the look go with it,
 * on the lines under the style's id.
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
        knobs: String = "",
        discrete: Boolean,
    ) = show(recordLook(before.frame(), if (knobs.isEmpty()) style else "$style\n$knobs", now(), discrete))

    /** The look before the last change, or null when there is none. */
    fun undo(): Look? {
        val params = FloatArray(SceneParams.FIELDS)
        val kept = takeBack(params)
        show(state())
        return kept?.let { Look(it.substringBefore('\n'), SceneParams.read(params), it.substringAfter('\n', "")) }
    }

    class Look(
        val style: String,
        val params: SceneParams,
        /** The knobs of every style, as they were ([dev.geode.data.VizUiState.styleKnobs]). */
        val knobs: String,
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
