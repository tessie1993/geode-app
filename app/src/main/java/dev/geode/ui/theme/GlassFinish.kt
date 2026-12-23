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
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.unit.dp

/** Smoked glass the visual shines through: clear lenses for buttons, a bead for a handle. */
internal object GlassFinish : Finish {
    /**
     * The top of the tray lets the picture through at [SMOKE], where text still reads over a white frame, and it is
     * solid well before its foot: the picture may end anywhere under it.
     */
    override fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing {
        val ground = palette.cs.surface
        val smoke = Brush.verticalGradient(0f to ground.copy(alpha = SMOKE), 0.55f to ground, 1f to ground)
        val tint = topGlow(palette.accent, 0.12f)
        val edge =
            Brush.verticalGradient(
                0f to WHITE.copy(alpha = 0.62f),
                0.08f to WHITE.copy(alpha = 0.16f),
                1f to WHITE.copy(alpha = 0.03f),
            )
        val sheen = Brush.verticalGradient(listOf(WHITE.copy(alpha = 0.05f), Color.Transparent), endY = 64.dp.toPx())
        val line = Stroke(2.5.dp.toPx())
        return {
            drawOutline(outline, smoke)
            drawOutline(outline, tint)
            drawOutline(outline, sheen)
            drawOutline(outline, edge, style = line)
        }
    }

    override fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing {
        val face = Brush.verticalGradient(listOf(WHITE.copy(alpha = if (lit) 0.09f else 0.08f), WHITE.copy(alpha = 0.03f)))
        val pane = raised(outline, face, WHITE.copy(alpha = if (lit) 0.75f else 0.38f), WHITE.copy(alpha = 0.08f))
        val glow = topGlow(palette.accent, 0.22f)
        return {
            if (lit) drawOutline(outline, glow)
            pane()
        }
    }

    override fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing {
        val glow = tabGlow(palette.accent, atTop, 0.24f)
        val line =
            tabLine(atTop, size.width * 0.78f, 2.dp.toPx(), Brush.horizontalGradient(listOf(Color.Transparent, WHITE, Color.Transparent)))
        return {
            glow()
            line()
        }
    }

    override fun CacheDrawScope.dial(
        palette: Palette,
        main: Boolean,
    ): Drawing {
        val shadow = roundShadow(0.4f)
        val glow = halo(palette.accent, 0.28f)
        val at = middle
        val r = reach
        // Clear in the middle, light gathering at the foot, as in a lens.
        val body =
            Brush.radialGradient(
                0f to WHITE.copy(alpha = 0.06f),
                0.7f to WHITE.copy(alpha = 0.10f),
                1f to WHITE.copy(alpha = 0.30f),
                center = at,
                radius = r,
            )
        val pool =
            Brush.radialGradient(
                0f to palette.accent.copy(alpha = 0.55f),
                1f to Color.Transparent,
                center =
                    at + Offset(0f, r * 0.85f),
                radius = r,
            )
        val rim = Brush.verticalGradient(0f to WHITE.copy(alpha = 0.95f), 0.5f to WHITE.copy(alpha = 0.25f), 1f to WHITE.copy(alpha = 0.6f))
        val shine =
            Brush.verticalGradient(
                listOf(WHITE.copy(alpha = 0.42f), WHITE.copy(alpha = 0.02f)),
                startY = at.y - r * 0.92f,
                endY =
                    at.y - r * 0.1f,
            )
        val line = Stroke(1.4.dp.toPx())
        return {
            if (main) glow()
            shadow()
            drawCircle(body, r, at)
            drawCircle(pool, r, at)
            drawOval(shine, at + Offset(-r * 0.7f, -r * 0.92f), Size(r * 1.4f, r * 0.8f))
            drawCircle(rim, r - line.width / 2f, at, style = line)
        }
    }

    override fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = WHITE

    override fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    ) = bead(palette.accent, at, radius)

    private fun DrawScope.bead(
        accent: Color,
        at: Offset,
        r: Float,
    ) {
        drawCircle(
            Brush.radialGradient(0.4f to accent.copy(alpha = 0.45f), 1f to Color.Transparent, center = at, radius = r * 2f),
            r * 2f,
            at,
        )
        drawCircle(Color(0xFF20262C), r, at)
        drawCircle(
            Brush.radialGradient(
                0f to WHITE.copy(alpha = 0.9f),
                1f to accent.copy(alpha = 0.15f),
                center =
                    at + Offset(0f, r * 0.75f),
                radius = r * 1.2f,
            ),
            r,
            at,
        )
        drawOval(
            Brush.verticalGradient(listOf(WHITE, WHITE.copy(alpha = 0.1f)), startY = at.y - r, endY = at.y),
            at + Offset(-r * 0.6f, -r * 0.88f),
            Size(r * 1.2f, r * 0.75f),
        )
        drawCircle(WHITE.copy(alpha = 0.8f), r, at, style = Stroke(1.dp.toPx()))
    }

    override fun played(palette: Palette): Brush = Brush.horizontalGradient(listOf(palette.accent, WHITE))

    override fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    ) {
        knobFace(radius, domed(radius, 0f to WHITE.copy(alpha = 0.30f), 0.5f to WHITE.copy(alpha = 0.08f), 1f to WHITE.copy(alpha = 0.20f)))
        drawCircle(
            Brush.radialGradient(
                0f to palette.accent.copy(alpha = 0.45f),
                1f to Color.Transparent,
                center = center + Offset(0f, radius),
                radius =
                    radius * 1.1f,
            ),
            radius,
        )
        drawCircle(
            domed(radius, 0f to WHITE.copy(alpha = 0.9f), 0.6f to WHITE.copy(alpha = 0.2f), 1f to WHITE.copy(alpha = 0.5f)),
            radius,
            style = Stroke(1.3.dp.toPx()),
        )
        scale(0.72f) { drawCircle(domed(radius, 0f to WHITE.copy(alpha = 0.05f), 1f to WHITE.copy(alpha = 0.18f)), radius) }
        drawLine(
            if (focused) palette.accent else WHITE,
            around(degrees, radius * 0.4f),
            around(degrees, radius * 0.86f),
            3.dp.toPx(),
            StrokeCap.Round,
        )
    }

    private val WHITE = Color.White

    /** How much of the visual the glass holds back at its top: the names there read even over a white frame. */
    private const val SMOKE = 0.86f
}
