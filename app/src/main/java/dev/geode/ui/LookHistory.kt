package dev.geode.ui

import android.os.SystemClock
import dev.geode.engine.bridge.PanelNative
import dev.geode.model.SceneParams
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Looks' Undo as every writer of the look reaches it: a preset load and a pinch on the visual. Native holds the entries,
 * process-wide (core/viz/panel/ParamHistory); this records into it and mirrors whether there is one to take back.
 */
internal class LookHistory(
    private val recordLook: (before: FloatArray, palette: String, style: String, nowMs: Long, discrete: Boolean) -> Int,
    private val now: () -> Long,
) {
    private val _canUndo = MutableStateFlow(false)
    val canUndo: StateFlow<Boolean> = _canUndo

    fun record(
        before: SceneParams,
        style: String,
        discrete: Boolean,
    ) = show(recordLook(before.frame(), before.customPaletteId, style, now(), discrete))

    /** The look before the last change on [style], or null when there is none. */
    fun undo(
        current: SceneParams,
        style: String,
    ): SceneParams? {
        val out = FloatArray(SceneParams.FIELDS)
        val palette = PanelNative.paramHistoryStep(false, current.frame(), current.customPaletteId, style, out)
        // A step that puts nothing up may still have dropped another style's entries.
        show(PanelNative.paramHistoryState())
        return palette?.let { SceneParams.read(out, it) }
    }

    private fun show(bits: Int) {
        _canUndo.value = bits and PanelNative.PARAM_HISTORY_UNDO != 0
    }

    companion object {
        val process: LookHistory by lazy {
            LookHistory({ before, palette, style, nowMs, discrete ->
                PanelNative.paramHistoryRecord(before, palette, style, nowMs, discrete)
            }, { SystemClock.elapsedRealtime() })
        }
    }
}
