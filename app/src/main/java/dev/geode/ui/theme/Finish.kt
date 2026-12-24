package dev.geode.ui.theme

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.cos
import kotlin.math.sin

/** How to draw one surface, its gradients already made. */
internal typealias Drawing = DrawScope.() -> Unit

/**
 * What a theme's surfaces are made of. The pieces are the same in every theme: the tray the controls lie on, keys, the
 * one bright bar, round dials, the seek handle, knobs and the open tab's mark. One light falls on all of them, from
 * straight above. The members that return a [Drawing] make their gradients once for a size and a colour; nothing here
 * blurs, adds a layer or runs on every frame.
 */
internal interface Finish {
    /** The tray under the picture, in [outline]; its top edge is the theme's signature. */
    fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing

    /** A key or chip; [lit] is the chosen one. */
    fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing

    /** The page's one main action. */
    fun CacheDrawScope.bar(
        palette: Palette,
        outline: Outline,
    ): Drawing {
        val accent = palette.accent
        // Only ever lighter than the accent, so the ink kept readable on the accent stays readable here.
        val sheen = Color.White.copy(alpha = 0.42f).compositeOver(accent)
        val face = Brush.verticalGradient(0f to sheen, 0.55f to accent, 1f to accent)
        return raised(outline, face, Color.White.copy(alpha = 0.7f), Color.White.copy(alpha = 0.1f))
    }

    /** The open tab's mark, along its top or bottom edge. */
    fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing

    /** A round button; [main] is Play, the one the screen is about. It may shine past its bounds. */
    fun CacheDrawScope.dial(
        palette: Palette,
        main: Boolean,
    ): Drawing

    /** The icon's colour on a [dial]. */
    fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = if (main) palette.accent else palette.cs.onSurface

    /** The seek line's handle. */
    fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    )

    /** The played part of a line, and a knob's arc. */
    fun played(palette: Palette): Brush = SolidColor(palette.accent)

    /** A knob's face with its pointer at [degrees], clockwise from the right. */
    fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    )
}

/** The face, the grain over it and a hairline lit from above: every raised surface that is a plain sheet. */
internal fun CacheDrawScope.raised(
    outline: Outline,
    face: Brush,
    top: Color,
    foot: Color,
    grain: Brush? = null,
    line: Dp = 1.dp,
): Drawing {
    val edge = Brush.verticalGradient(listOf(top, foot))
    // Centred on the outline and clipped to it by the caller, so drawn twice as wide.
    val stroke = Stroke(line.toPx() * 2f)
    return {
        drawOutline(outline, face)
        grain?.let { drawOutline(outline, it) }
        drawOutline(outline, edge, style = stroke)
    }
}

/** Holds a light colour's glow back to what a middling one gives, so yellow washes no more text out than violet does. */
private fun Color.evenedOut(): Float = (MIDDLING / luminance()).coerceAtMost(1f)

/** The light that falls on a surface from its own top edge, in [colour]. */
internal fun CacheDrawScope.topGlow(
    colour: Color,
    strength: Float,
): Brush =
    Brush.radialGradient(
        0f to colour.copy(alpha = strength * colour.evenedOut()),
        1f to colour.copy(alpha = 0f),
        center = Offset(size.width / 2f, 0f),
        radius = maxOf(size.width * 0.6f, size.height),
    )

/** The middle and the radius of a dial. */
internal val CacheDrawScope.middle: Offset get() = Offset(size.width / 2f, size.height / 2f)
internal val CacheDrawScope.reach: Float get() = size.minDimension / 2f

/** The soft shadow a round control throws on the tray under it. */
internal fun CacheDrawScope.roundShadow(strength: Float = 0.6f): Drawing {
    val under = middle + Offset(0f, reach * 0.16f)
    val wide = reach * 1.32f
    val shade =
        Brush.radialGradient(
            0.62f to Color.Black.copy(alpha = strength),
            1f to Color.Black.copy(alpha = 0f),
            center = under,
            radius = wide,
        )
    return { drawCircle(shade, wide, under) }
}

/** Light shining out from behind a dial of [radius]. */
internal fun CacheDrawScope.halo(
    colour: Color,
    strength: Float = 0.5f,
): Drawing {
    val wide = reach * 1.5f
    val at = middle
    val light =
        Brush.radialGradient(
            0.62f to colour.copy(alpha = strength),
            0.78f to colour.copy(alpha = strength * 0.3f),
            1f to colour.copy(alpha = 0f),
            center = at,
            radius = wide,
        )
    return { drawCircle(light, wide, at) }
}

/** A line of [length] and [thick] at the middle of a tab's edge. */
internal fun CacheDrawScope.tabLine(
    atTop: Boolean,
    length: Float,
    thick: Float,
    brush: Brush,
): Drawing {
    val left = (size.width - length) / 2f
    val y = if (atTop) thick / 2f else size.height - thick / 2f - TAB_LIFT.toPx()
    return { drawLine(brush, Offset(left, y), Offset(left + length, y), thick, StrokeCap.Round) }
}

/** The accent under a tab's name, for the themes whose open tab glows. */
internal fun CacheDrawScope.tabGlow(
    colour: Color,
    atTop: Boolean,
    strength: Float,
): Drawing {
    val light =
        Brush.radialGradient(
            0f to colour.copy(alpha = strength * colour.evenedOut()),
            1f to colour.copy(alpha = 0f),
            center = Offset(size.width / 2f, if (atTop) 0f else size.height),
            radius = size.width * 0.5f,
        )
    return { drawRect(light) }
}

/** Where a pointer at [degrees] is, [distance] from the middle. */
internal fun DrawScope.around(
    degrees: Float,
    distance: Float,
): Offset {
    val angle = Math.toRadians(degrees.toDouble())
    return center + Offset(cos(angle).toFloat(), sin(angle).toFloat()) * distance
}

/** A knob's shadow, then its round face under [face]. */
internal fun DrawScope.knobFace(
    radius: Float,
    face: Brush,
) {
    val under = center + Offset(0f, radius * 0.16f)
    drawCircle(
        Brush.radialGradient(0.7f to Color.Black.copy(alpha = 0.55f), 1f to Color.Transparent, center = under, radius = radius * 1.25f),
        radius * 1.25f,
        under,
    )
    drawCircle(face, radius)
}

/** Light at the top of a disc of [radius] falling to shade at its foot. */
internal fun DrawScope.domed(
    radius: Float,
    vararg stops: Pair<Float, Color>,
    at: Offset = center,
): Brush = Brush.verticalGradient(*stops, startY = at.y - radius, endY = at.y + radius)

/** The whole surface: nothing but [brush]. */
internal fun DrawScope.sheet(brush: Brush) = drawRect(brush, Offset.Zero, Size(size.width, size.height))

private const val MIDDLING = 0.35f
private val TAB_LIFT = 4.dp
