package dev.geode.ui

import androidx.compose.runtime.Immutable
import dev.geode.data.LookKnobs
import dev.geode.data.VizUiState
import dev.geode.model.StyleKnob
import dev.geode.util.bestEffort
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import kotlin.math.abs
import kotlin.math.roundToInt

/** Looks › Knobs: the knobs of [styleId] in screen order, those about the sound first. */
@Immutable
data class StyleDials(
    val styleId: String,
    val dials: List<StyleDial>,
) {
    val anyTurned: Boolean get() = dials.any { it.turned }
}

/** One [knob] and the [value] it stands at. */
@Immutable
data class StyleDial(
    val knob: StyleKnob,
    val value: Float,
) {
    /** 0 at the start of the dial, 1 at its end. */
    val fraction: Float get() = share(value)
    val restFraction: Float get() = share(knob.rest)
    val turned: Boolean get() = value != knob.rest
    val percent: Int get() = (fraction * 100f).roundToInt()

    /** The value at [fraction] of the dial. Close to the rest it is the rest itself, so a finger can find it again. */
    fun valueAt(fraction: Float): Float =
        if (abs(fraction - restFraction) < REST_PULL) {
            knob.rest
        } else {
            knob.min + fraction.coerceIn(0f, 1f) * (knob.max - knob.min)
        }

    private fun share(of: Float): Float = if (knob.max > knob.min) ((of - knob.min) / (knob.max - knob.min)).coerceIn(0f, 1f) else 0f
}

/** How near the rest a dial falls into it: under the finger about three dp either side. */
private const val REST_PULL = 0.015f

/**
 * The dials of the style [viz] shows, following it and every turn. The first read of the knobs' files is on [io]; until a
 * style's own are there nothing new comes, so the dials of the style before it stay up for that moment.
 */
@OptIn(ExperimentalCoroutinesApi::class)
internal fun styleDials(
    viz: Flow<VizUiState>,
    knobs: LookKnobs,
    io: CoroutineDispatcher = Dispatchers.IO,
): Flow<StyleDials> =
    viz.map { it.sceneId }.distinctUntilChanged().flatMapLatest { styleId ->
        var eight = emptyList<StyleKnob>()
        withContext(io) { bestEffort("StyleDials", "read the knobs of $styleId") { eight = knobs.of(styleId) } }
        viz
            .filter { it.sceneId == styleId }
            .map { it.styleKnobs }
            .distinctUntilChanged()
            .map { saved -> StyleDials(styleId, knobs.dials(saved, styleId, eight)) }
    }

private fun LookKnobs.dials(
    saved: String,
    styleId: String,
    eight: List<StyleKnob>,
): List<StyleDial> {
    if (eight.isEmpty()) return emptyList()
    val stand = values(saved, styleId)
    return eight.sortedBy { it.about }.map { StyleDial(it, stand[it.id] ?: it.rest) }
}
