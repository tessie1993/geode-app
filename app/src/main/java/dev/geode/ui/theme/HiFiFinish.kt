package dev.geode.ui.theme

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.CornerRadius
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

/** A good amplifier: black leather, brushed champagne metal, knurled knobs. */
internal object HiFiFinish : Finish {
    override fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(listOf(cs.surfaceContainerLow, cs.surface))
        val tall = BAR.toPx()
        val metal = Brush.verticalGradient(0f to PALE, 0.18f to GOLD, 0.7f to BRONZE, 1f to SHADE, startY = 0f, endY = tall)
        val brushed =
            Brush.horizontalGradient(
                0f to Color.Black.copy(alpha = 0.35f),
                0.22f to Color.White.copy(alpha = 0.30f),
                0.45f to Color.Black.copy(alpha = 0.10f),
                0.7f to Color.White.copy(alpha = 0.22f),
                1f to Color.Black.copy(alpha = 0.40f),
            )
        val drop = Brush.verticalGradient(listOf(Color.Black.copy(alpha = 0.7f), Color.Transparent), startY = tall, endY = tall * 2.6f)
        return {
            drawOutline(outline, face)
            palette.grain?.let { drawOutline(outline, it) }
            drawRect(drop, Offset(0f, tall), Size(size.width, tall * 1.6f))
            drawRect(metal, Offset.Zero, Size(size.width, tall))
            drawRect(brushed, Offset.Zero, Size(size.width, tall))
        }
    }

    override fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(listOf(cs.surfaceContainer, cs.surfaceContainerLowest))
        val glow = topGlow(palette.accent, 0.24f)
        val plate =
            if (lit) {
                raised(outline, face, PALE, BRONZE, palette.grain, 1.5.dp)
            } else {
                raised(outline, face, GOLD.copy(alpha = 0.42f), SHADE.copy(alpha = 0.5f), palette.grain)
            }
        return {
            plate()
            if (lit) drawOutline(outline, glow)
        }
    }

    override fun CacheDrawScope.bar(
        palette: Palette,
        outline: Outline,
    ): Drawing {
        val face = Brush.verticalGradient(0f to PALE, 0.35f to palette.accent, 1f to GOLD)
        val plate = raised(outline, face, Color.White.copy(alpha = 0.8f), BRONZE)
        val brushed =
            Brush.horizontalGradient(
                0f to Color.Transparent,
                0.3f to Color.White.copy(alpha = 0.28f),
                0.55f to Color.Transparent,
                0.85f to Color.White.copy(alpha = 0.18f),
                1f to Color.Transparent,
            )
        return {
            plate()
            drawOutline(outline, brushed)
        }
    }

    override fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing {
        val glow = tabGlow(palette.accent, atTop, 0.22f)
        val line = tabLine(atTop, size.width * 0.5f, 2.dp.toPx(), Brush.horizontalGradient(listOf(BRONZE, PALE, BRONZE)))
        return {
            glow()
            line()
        }
    }

    override fun CacheDrawScope.dial(
        palette: Palette,
        main: Boolean,
    ): Drawing {
        val shadow = roundShadow(0.75f)
        val at = middle
        val r = reach
        val turned = Brush.sweepGradient(TURNED, at)
        val rim = Brush.verticalGradient(listOf(PALE, SHADE))
        val step = Brush.verticalGradient(listOf(SHADE, PALE))
        val outer = Stroke(1.5.dp.toPx())
        val inner = Stroke(1.2.dp.toPx())
        val face = if (main) 0.80f else 0.78f
        return {
            shadow()
            drawCircle(turned, r, at)
            drawCircle(rim, r - outer.width / 2f, at, style = outer)
            drawCircle(SHADE.copy(alpha = 0.55f), r * (face + 0.04f), at, style = Stroke(r * 0.05f))
            drawCircle(turned, r * face, at)
            drawCircle(step, r * face, at, style = inner)
            // The skips are of older metal, so Play is the brightest thing on the desk.
            if (!main) drawCircle(TARNISH, r, at)
        }
    }

    override fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = ENGRAVED

    /** A little barrel of metal, grooved for the finger. */
    override fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    ) {
        val box = Size(radius * 1.35f, radius * 2.7f)
        val corner = Offset(at.x - box.width / 2f, at.y - box.height / 2f)
        val round = CornerRadius(radius * 0.25f)
        drawRoundRect(Color.Black.copy(alpha = 0.5f), corner + Offset(0f, radius * 0.25f), box, round)
        drawRoundRect(
            Brush.horizontalGradient(0f to SHADE, 0.3f to PALE, 0.55f to GOLD, 1f to SHADE, startX = corner.x, endX = corner.x + box.width),
            corner,
            box,
            round,
        )
        val groove = 1.dp.toPx()
        for (i in -1..1) {
            val y = at.y + i * radius * 0.42f
            drawLine(ENGRAVED.copy(alpha = 0.6f), Offset(corner.x + groove, y), Offset(corner.x + box.width - groove, y), groove)
        }
    }

    override fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    ) {
        knobFace(radius, Brush.sweepGradient(TURNED, center))
        // The knurled edge.
        val thin = 1.dp.toPx()
        for (i in 0 until KNURLS) {
            val turn = i * 360f / KNURLS
            drawLine(ENGRAVED.copy(alpha = 0.55f), around(turn, radius * 0.86f), around(turn, radius), thin)
        }
        val face = radius * 0.8f
        drawCircle(Brush.sweepGradient(TURNED, center), face)
        drawCircle(domed(face, 0f to PALE, 1f to SHADE), face, style = Stroke(1.2.dp.toPx()))
        drawLine(
            if (focused) Color.White else ENGRAVED,
            around(degrees, face * 0.45f),
            around(degrees, face * 0.94f),
            3.dp.toPx(),
            StrokeCap.Round,
        )
    }

    private val BAR = 7.dp
    private const val KNURLS = 48
    private val PALE = Color(0xFFFBEBC8)
    private val GOLD = Color(0xFFD2B077)
    private val BRONZE = Color(0xFF9A7A48)
    private val SHADE = Color(0xFF4A3820)
    private val TARNISH = Color.Black.copy(alpha = 0.34f)
    private val ENGRAVED = Color(0xFF1F160B)

    /** Light on a face turned on a lathe, clockwise from the right: two bright fans and the metal between them. */
    private val TURNED =
        listOf(
            Color(0xFFB08F5A),
            Color(0xFFCFAE77),
            Color(0xFFF4DFB4),
            Color(0xFFCBA970),
            Color(0xFFA98853),
            Color(0xFFD0AF78),
            Color(0xFFFBEBC8),
            Color(0xFFCDAB73),
            Color(0xFFB08F5A),
        )
}
