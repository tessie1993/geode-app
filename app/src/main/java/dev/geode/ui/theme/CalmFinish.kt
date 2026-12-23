package dev.geode.ui.theme

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.unit.dp

/** Matte charcoal, wide corners and one warm colour: soft shadows, and nothing that glows. */
internal object CalmFinish : Finish {
    override fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing {
        val face = Brush.verticalGradient(listOf(palette.cs.surfaceContainer, palette.cs.surfaceContainerLow))
        return { drawOutline(outline, face) }
    }

    override fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing {
        val cs = palette.cs
        val face = if (lit) palette.accent.copy(alpha = 0.13f) else Color.Transparent
        val soft =
            raised(
                outline,
                SolidColor(if (lit) cs.surfaceContainerHigh else cs.surfaceContainerHighest),
                Color.White.copy(alpha = 0.07f),
                Color.Transparent,
            )
        return {
            soft()
            drawOutline(outline, face)
        }
    }

    override fun CacheDrawScope.bar(
        palette: Palette,
        outline: Outline,
    ): Drawing = { drawOutline(outline, palette.accent) }

    override fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing = tabLine(atTop, 20.dp.toPx(), 3.dp.toPx(), SolidColor(palette.accent))

    override fun CacheDrawScope.dial(
        palette: Palette,
        main: Boolean,
    ): Drawing {
        val shadow = roundShadow(0.35f)
        val face = if (main) palette.accent else palette.cs.surfaceContainerHighest
        val at = middle
        val r = reach
        return {
            shadow()
            drawCircle(face, r, at)
        }
    }

    override fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = if (main) palette.cs.background else palette.cs.onSurface

    override fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    ) = drawCircle(palette.accent, radius * 0.9f, at)

    override fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    ) {
        val cs = palette.cs
        knobFace(radius, domed(radius, 0f to cs.surfaceBright, 1f to cs.surfaceContainerHigh))
        drawLine(
            if (focused) Color.White else palette.accent,
            around(degrees, radius * 0.55f),
            around(degrees, radius * 0.82f),
            4.dp.toPx(),
            StrokeCap.Round,
        )
    }
}
