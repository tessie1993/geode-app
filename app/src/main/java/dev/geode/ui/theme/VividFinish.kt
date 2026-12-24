package dev.geode.ui.theme

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp

/** Midnight, with violet running through magenta into orange on everything that is on. */
internal object VividFinish : Finish {
    override fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(0f to cs.surfaceContainer, 0.35f to cs.surfaceContainerLow, 1f to cs.surface)
        val dusk =
            Brush.radialGradient(
                0f to ORANGE.copy(alpha = 0.10f),
                1f to Color.Transparent,
                center =
                    Offset(
                        size.width,
                        size.height * 0.4f,
                    ),
                radius = size.width * 0.8f,
            )
        val dawn =
            Brush.radialGradient(
                0f to VIOLET.copy(alpha = 0.18f),
                1f to Color.Transparent,
                center = Offset(0f, 0f),
                radius =
                    size.width * 0.8f,
            )
        val edge = Brush.horizontalGradient(listOf(VIOLET.copy(alpha = 0.9f), MAGENTA.copy(alpha = 0.6f), ORANGE.copy(alpha = 0.8f)))
        val fade = Brush.verticalGradient(listOf(Color.Transparent, cs.surface), startY = corner, endY = corner * 4f)
        val line = Stroke(2.5.dp.toPx())
        return {
            drawOutline(outline, face)
            drawOutline(outline, dawn)
            drawOutline(outline, dusk)
            drawOutline(outline, edge, style = line)
            // The bright line is the tray's top edge alone: it dies away down the sides.
            drawRect(fade, Offset(0f, corner), Size(line.width / 2f, size.height))
            drawRect(fade, Offset(size.width - line.width / 2f, corner), Size(line.width / 2f, size.height))
        }
    }

    override fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(listOf(cs.surfaceContainerHigh, cs.surfaceContainerLow))
        if (!lit) return raised(outline, face, Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.05f))
        val wash = Brush.horizontalGradient(RUN.map { it.copy(alpha = 0.25f) })
        val edge = Brush.horizontalGradient(RUN)
        val line = Stroke(3.dp.toPx())
        return {
            drawOutline(outline, face)
            drawOutline(outline, wash)
            drawOutline(outline, edge, style = line)
        }
    }

    /** The gradient lifted towards white, so the dark label on it reads from end to end. */
    override fun CacheDrawScope.bar(
        palette: Palette,
        outline: Outline,
    ): Drawing {
        val bar = raised(outline, Brush.horizontalGradient(BRIGHT), Color.White.copy(alpha = 0.8f), Color.White.copy(alpha = 0.1f))
        val sheen = Brush.verticalGradient(0f to Color.White.copy(alpha = 0.35f), 0.5f to Color.Transparent)
        return {
            bar()
            drawOutline(outline, sheen)
        }
    }

    override fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing {
        val long = minOf(size.width * 0.5f, 44.dp.toPx())
        val from = (size.width - long) / 2f
        val glow = tabGlow(MAGENTA, atTop, 0.22f)
        val line = tabLine(atTop, long, 4.dp.toPx(), Brush.horizontalGradient(RUN, startX = from, endX = from + long))
        return {
            glow()
            line()
        }
    }

    override fun CacheDrawScope.dial(
        palette: Palette,
        main: Boolean,
    ): Drawing {
        val shadow = roundShadow()
        val at = middle
        val r = reach
        val line = Stroke(1.4.dp.toPx())
        if (!main) {
            val cs = palette.cs
            val face = Brush.verticalGradient(listOf(cs.surfaceContainerHighest, cs.surfaceContainerLow))
            val rim = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.32f), Color.White.copy(alpha = 0.04f)))
            return {
                shadow()
                drawCircle(face, r, at)
                drawCircle(rim, r - line.width / 2f, at, style = line)
            }
        }
        val glow = halo(MAGENTA, 0.55f)
        val gem = Brush.linearGradient(RUN, at + Offset(-r * 0.7f, -r * 0.5f), at + Offset(r * 0.7f, r * 0.6f))
        val deep =
            Brush.radialGradient(
                0.6f to Color.Transparent,
                1f to Color(0xFF2A0A4A).copy(alpha = 0.55f),
                center =
                    at - Offset(0f, r * 0.15f),
                radius = r * 1.1f,
            )
        val shine =
            Brush.verticalGradient(
                listOf(Color.White.copy(alpha = 0.55f), Color.Transparent),
                startY = at.y - r * 0.93f,
                endY =
                    at.y - r * 0.05f,
            )
        val rim = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.8f), Color.White.copy(alpha = 0.1f)))
        return {
            glow()
            shadow()
            drawCircle(gem, r, at)
            drawCircle(deep, r, at)
            drawOval(shine, at + Offset(-r * 0.68f, -r * 0.93f), Size(r * 1.36f, r * 0.85f))
            drawCircle(rim, r - line.width / 2f, at, style = line)
        }
    }

    override fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = Color.White

    override fun played(palette: Palette): Brush = Brush.horizontalGradient(RUN)

    override fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    ) {
        drawCircle(
            Brush.radialGradient(0.3f to MAGENTA.copy(alpha = 0.6f), 1f to Color.Transparent, center = at, radius = radius * 2.2f),
            radius * 2.2f,
            at,
        )
        drawCircle(Brush.linearGradient(BRIGHT, at + Offset(-radius, -radius), at + Offset(radius, radius)), radius, at)
        drawOval(
            Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.9f), Color.Transparent), startY = at.y - radius, endY = at.y),
            at + Offset(-radius * 0.6f, -radius * 0.88f),
            Size(radius * 1.2f, radius * 0.8f),
        )
    }

    override fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    ) {
        val cs = palette.cs
        knobFace(radius, domed(radius, 0f to cs.surfaceBright, 1f to cs.surfaceContainerLowest))
        drawCircle(
            domed(radius, 0f to Color.White.copy(alpha = 0.34f), 1f to Color.White.copy(alpha = 0.03f)),
            radius,
            style = Stroke(1.2.dp.toPx()),
        )
        drawLine(
            if (focused) Color.White else ORANGE,
            around(degrees, radius * 0.5f),
            around(degrees, radius * 0.86f),
            3.dp.toPx(),
            StrokeCap.Round,
        )
    }

    private val VIOLET = Color(0xFF7B5CFF)
    private val MAGENTA = Color(0xFFD94BE0)
    private val ORANGE = Color(0xFFFF8A50)
    private val RUN = listOf(VIOLET, MAGENTA, ORANGE)
    private val BRIGHT = listOf(Color(0xFFB9A6FF), Color(0xFFF09BF2), Color(0xFFFFBE94))
}
