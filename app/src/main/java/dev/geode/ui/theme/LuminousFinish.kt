package dev.geode.ui.theme

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp

/** Black lacquer on a black screen: hairlines, and one cold light on what is on. */
internal object LuminousFinish : Finish {
    override fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(0f to cs.surfaceContainer, 0.25f to cs.surfaceContainerLow, 1f to cs.surface)
        val edge = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.42f), Color.White.copy(alpha = 0.04f)), endY = corner * 3f)
        return {
            drawOutline(outline, face)
            drawOutline(outline, edge, style = Stroke(2.dp.toPx()))
        }
    }

    override fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(listOf(cs.surfaceContainer, cs.surfaceContainerLowest))
        if (!lit) return raised(outline, face, Color.White.copy(alpha = 0.26f), Color.White.copy(alpha = 0.06f))
        val glow = topGlow(palette.accent, 0.22f)
        val plate = raised(outline, face, palette.accent, palette.accent.copy(alpha = 0.55f), line = 1.4.dp)
        return {
            plate()
            drawOutline(outline, glow)
        }
    }

    override fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing {
        if (atTop) {
            val glow = tabGlow(palette.accent, true, 0.24f)
            val line =
                tabLine(
                    true,
                    size.width * 0.6f,
                    2.dp.toPx(),
                    Brush.horizontalGradient(listOf(Color.Transparent, palette.accent, Color.Transparent)),
                )
            return {
                glow()
                line()
            }
        }
        val r = 3.dp.toPx()
        val at = Offset(size.width / 2f, size.height - 6.dp.toPx())
        val glow = Brush.radialGradient(0f to palette.accent.copy(alpha = 0.7f), 1f to Color.Transparent, center = at, radius = r * 3.4f)
        return {
            drawCircle(glow, r * 3.4f, at)
            drawCircle(palette.accent, r, at)
        }
    }

    override fun CacheDrawScope.dial(
        palette: Palette,
        main: Boolean,
    ): Drawing {
        val cs = palette.cs
        val at = middle
        val r = reach
        val face = Brush.verticalGradient(listOf(if (main) cs.surfaceContainer else cs.surfaceContainerHighest, cs.surfaceContainerLowest))
        if (!main) {
            val rim = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.3f), Color.White.copy(alpha = 0.05f)))
            val line = Stroke(1.2.dp.toPx())
            return {
                drawCircle(face, r, at)
                drawCircle(rim, r - line.width / 2f, at, style = line)
            }
        }
        val glow = halo(palette.accent, 0.6f)
        val ring = Stroke(2.5.dp.toPx())
        val inner = Brush.radialGradient(0.75f to Color.Transparent, 1f to palette.accent.copy(alpha = 0.34f), center = at, radius = r)
        return {
            glow()
            drawCircle(face, r, at)
            drawCircle(inner, r, at)
            drawCircle(palette.accent, r - ring.width / 2f, at, style = ring)
        }
    }

    override fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = if (main) Color.White else palette.cs.onSurface

    override fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    ) {
        drawCircle(
            Brush.radialGradient(0.25f to palette.accent.copy(alpha = 0.75f), 1f to Color.Transparent, center = at, radius = radius * 2.2f),
            radius * 2.2f,
            at,
        )
        drawCircle(palette.accent, radius * 0.85f, at)
        drawCircle(Color.White.copy(alpha = 0.8f), radius * 0.32f, at)
    }

    override fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    ) {
        val cs = palette.cs
        knobFace(radius, domed(radius, 0f to cs.surfaceBright, 0.5f to cs.surfaceContainerLow, 1f to cs.surfaceContainerLowest))
        drawCircle(
            domed(radius, 0f to Color.White.copy(alpha = 0.4f), 1f to Color.White.copy(alpha = 0.05f)),
            radius,
            style = Stroke(1.dp.toPx()),
        )
        drawLine(
            if (focused) Color.White else palette.accent,
            around(degrees, radius * 0.5f),
            around(degrees, radius * 0.86f),
            2.5.dp.toPx(),
            StrokeCap.Round,
        )
    }
}
