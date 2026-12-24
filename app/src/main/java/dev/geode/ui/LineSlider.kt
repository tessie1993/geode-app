package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.palette

/**
 * Material's slider with the theme's own handle on a thin line, the same two the seek line has. [slim] is the smaller
 * one of a packed row.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LineSlider(
    value: Float,
    onValueChange: (Float) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    valueRange: ClosedFloatingPointRange<Float> = 0f..1f,
    steps: Int = 0,
    slim: Boolean = false,
    onValueChangeFinished: (() -> Unit)? = null,
) {
    val touch = remember { MutableInteractionSource() }
    val focused by touch.collectIsFocusedAsState()
    val pressed by touch.collectIsPressedAsState()
    val dragged by touch.collectIsDraggedAsState()
    val palette = palette()
    val finish = LocalSkin.current.finish
    val unplayed = LocalSkin.current.grounds(palette.accent).unplayed
    val ink = palette.cs.onSurface
    val radius =
        when {
            slim -> SLIM_HANDLE
            pressed || dragged -> HELD
            else -> HANDLE
        }
    val state = remember(steps, valueRange) { SliderState(value = value, steps = steps, trackRange = valueRange) }
    state.value = value
    Slider(
        state = state,
        onValueChange = onValueChange,
        modifier = modifier.alpha(if (enabled) 1f else OFF_ALPHA),
        enabled = enabled,
        onValueChangeFinished = onValueChangeFinished,
        interactionSource = touch,
        thumb = {
            Canvas(Modifier.size(HANDLE_BOX)) {
                with(finish) { handle(palette, center, radius.toPx()) }
                if (focused) drawCircle(palette.accent, FOCUS_RING.toPx(), center, style = Stroke(FOCUS.toPx()))
            }
        },
        track = {
            Canvas(Modifier.fillMaxWidth().height(LINE)) {
                val round = CornerRadius(size.height / 2f)
                val span = (valueRange.endInclusive - valueRange.start).takeIf { it > 0f } ?: 1f
                val share = ((state.value - valueRange.start) / span).coerceIn(0f, 1f)
                drawRoundRect(unplayed, cornerRadius = round)
                drawRoundRect(finish.played(palette), size = Size(size.width * share, size.height), cornerRadius = round)
                if (steps in 1..MOST_TICKS) {
                    for (i in 0..steps + 1) {
                        val at = i / (steps + 1f)
                        drawCircle(
                            if (at <=
                                share
                            ) {
                                Color.Black.copy(alpha = TICK_ALPHA)
                            } else {
                                ink.copy(alpha = TICK_ALPHA)
                            },
                            size.height / 4f,
                            Offset(
                                size.width * at,
                                center.y,
                            ),
                        )
                    }
                }
            }
        },
    )
}

private val LINE = 4.dp
private val HANDLE_BOX = 20.dp
private val HANDLE = 8.dp
private val SLIM_HANDLE = 6.5.dp
private val HELD = 10.dp
private val FOCUS_RING = 14.dp
private val FOCUS = 2.dp
private const val OFF_ALPHA = 0.38f
private const val MOST_TICKS = 24
private const val TICK_ALPHA = 0.6f
