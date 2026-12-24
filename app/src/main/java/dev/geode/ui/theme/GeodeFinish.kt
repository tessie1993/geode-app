package dev.geode.ui.theme

import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.addOutline
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.unit.dp

/** A geode: matte basalt, and where it is cut open the crystal inside, which has the colour of the visual. */
internal object GeodeFinish : Finish {
    override fun CacheDrawScope.tray(
        palette: Palette,
        outline: Outline,
        corner: Float,
    ): Drawing {
        val cs = palette.cs
        val face = Brush.verticalGradient(0f to cs.surfaceContainer, 0.4f to cs.surfaceContainerLow, 1f to cs.surface)
        val seam = SEAM.toPx()
        val whole = Path().apply { addOutline(outline) }
        val under = Path().apply { addPath(whole, Offset(0f, seam)) }
        val crystal = seamFacets(GemTones(palette.accent), corner + seam)
        val cut =
            painted(Rect(0f, 0f, size.width, corner + seam)) {
                clipPath(under, ClipOp.Difference) { drawGem(crystal, 0.6.dp.toPx()) }
            }
        val lip = Stroke(1.dp.toPx())
        val glow = topGlow(palette.accent, 0.20f)
        return {
            drawOutline(outline, face)
            palette.grain?.let { drawOutline(outline, it) }
            drawOutline(outline, glow)
            cut()
            drawPath(under, Color.Black.copy(alpha = 0.6f), style = lip)
        }
    }

    /** The crystal along the cut: a bright ridge of uneven points, and the darker flats under it down to the stone. */
    private fun CacheDrawScope.seamFacets(
        tones: GemTones,
        depth: Float,
    ): List<Facet> {
        val facets = mutableListOf<Facet>()
        val unit = 1.dp.toPx()
        var x = -8 * unit
        var i = 0
        while (x < size.width + 8 * unit) {
            val wide = SEAM_WIDTHS[i % SEAM_WIDTHS.size] * unit
            val lean = SEAM_LEANS[i % SEAM_LEANS.size] * unit
            val next = SEAM_LEANS[(i + 1) % SEAM_LEANS.size] * unit
            val light = SEAM_LIGHTS[i % SEAM_LIGHTS.size]
            val ridge = RIDGE * unit
            val tip = Offset(x + wide / 2f + lean, ridge * (1.1f + light * 0.7f))
            val here = Offset(x + lean / 2f, ridge)
            val there = Offset(x + wide + next / 2f, ridge)
            facets += Facet(path(Offset(x, 0f), Offset(x + wide, 0f), there, here), tones.at(light * 0.45f + 0.5f))
            facets += Facet(path(here, there, tip), tones.at(light))
            facets += Facet(path(here, tip, Offset(tip.x, depth), Offset(here.x, depth)), tones.at(light * 0.5f + 0.06f))
            facets += Facet(path(tip, there, Offset(there.x, depth), Offset(tip.x, depth)), tones.at(light * 0.4f + 0.02f))
            x += wide
            i++
        }
        return facets
    }

    override fun CacheDrawScope.key(
        palette: Palette,
        outline: Outline,
        lit: Boolean,
    ): Drawing {
        val cs = palette.cs
        val top = Color.White.copy(alpha = 0.06f).compositeOver(cs.surfaceContainerHigh)
        val face = Brush.verticalGradient(listOf(top, cs.surfaceContainerLow))
        val stone =
            if (lit) {
                raised(outline, face, palette.accent, palette.accent.copy(alpha = 0.35f), palette.grain, 1.5.dp)
            } else {
                raised(outline, face, Color.White.copy(alpha = 0.24f), Color.Black.copy(alpha = 0.5f), palette.grain)
            }
        val glow = topGlow(palette.accent, 0.30f)
        return {
            stone()
            if (lit) drawOutline(outline, glow)
        }
    }

    override fun CacheDrawScope.bar(
        palette: Palette,
        outline: Outline,
    ): Drawing {
        val tones = GemTones(palette.accent)
        val face = Brush.verticalGradient(0f to tones.at(0.87f), 0.5f to tones.at(0.76f), 1f to tones.at(0.69f))
        val cut = raised(outline, face, Color.White.copy(alpha = 0.8f), tones.at(0.4f))
        val w = size.width
        val h = size.height
        val flats =
            listOf(
                path(Offset(0f, 0f), Offset(w * 0.16f, 0f), Offset(w * 0.09f, h), Offset(0f, h)),
                path(Offset(w * 0.55f, 0f), Offset(w * 0.68f, 0f), Offset(w * 0.8f, h), Offset(w * 0.62f, h)),
                path(Offset(w * 0.93f, 0f), Offset(w, 0f), Offset(w, h), Offset(w * 0.88f, h)),
            )
        return {
            cut()
            flats.forEach { drawPath(it, Color.White.copy(alpha = 0.16f)) }
        }
    }

    override fun CacheDrawScope.tab(
        palette: Palette,
        atTop: Boolean,
    ): Drawing {
        val glow = tabGlow(palette.accent, atTop, 0.20f)
        val tones = GemTones(palette.accent)
        val shard =
            Brush.horizontalGradient(
                0f to Color.Transparent,
                0.3f to tones.at(0.7f),
                0.5f to tones.at(0.92f),
                0.7f to tones.at(0.6f),
                1f to Color.Transparent,
            )
        val line = tabLine(atTop, size.width * 0.8f, 3.dp.toPx(), shard)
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
        val cs = palette.cs
        if (main) {
            val glow = halo(palette.accent)
            val tones = GemTones(palette.accent)
            val stone = roundGem(tones, at, r * 0.95f)
            val shine =
                Brush.radialGradient(
                    0f to Color.White.copy(alpha = 0.55f),
                    1f to Color.Transparent,
                    center = at + Offset(-r * 0.4f, -r * 0.55f),
                    radius = r * 0.55f,
                )
            val setting = Stroke(r * 0.05f)
            return {
                glow()
                shadow()
                drawGem(stone, 0.8.dp.toPx())
                drawCircle(shine, r * 0.93f, at)
                drawCircle(tones.at(0.14f), r * 0.965f, at, style = setting)
            }
        }
        val face = Brush.verticalGradient(listOf(cs.surfaceContainerHighest, cs.surfaceContainerLow))
        val rim = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.34f), Color.Black.copy(alpha = 0.6f)))
        val line = Stroke(1.5.dp.toPx())
        return {
            shadow()
            drawCircle(face, r, at)
            palette.grain?.let { drawCircle(it, r, at) }
            drawCircle(rim, r - line.width / 2f, at, style = line)
        }
    }

    override fun dialInk(
        palette: Palette,
        main: Boolean,
    ): Color = if (main) GemTones(palette.accent).ink else palette.accent

    override fun DrawScope.handle(
        palette: Palette,
        at: Offset,
        radius: Float,
    ) {
        val reach = radius * 2.4f
        drawCircle(
            Brush.radialGradient(
                0.3f to palette.accent.copy(alpha = 0.5f),
                1f to palette.accent.copy(alpha = 0f),
                center = at,
                radius = reach,
            ),
            reach,
            at,
        )
        drawGem(tallGem(GemTones(palette.accent), at, radius), 0.6.dp.toPx())
    }

    override fun DrawScope.knob(
        palette: Palette,
        radius: Float,
        degrees: Float,
        focused: Boolean,
    ) {
        val cs = palette.cs
        knobFace(radius, domed(radius, 0f to cs.surfaceBright, 1f to cs.surfaceContainerLow))
        palette.grain?.let { drawCircle(it, radius) }
        drawCircle(
            domed(radius, 0f to Color.White.copy(alpha = 0.3f), 1f to Color.Black.copy(alpha = 0.6f)),
            radius,
            style = Stroke(1.5.dp.toPx()),
        )
        drawCircle(
            domed(radius * 0.74f, 0f to Color.Black.copy(alpha = 0.35f), 1f to Color.White.copy(alpha = 0.10f)),
            radius * 0.74f,
            style = Stroke(1.dp.toPx()),
        )
        val tones = GemTones(palette.accent)
        // A shard set into the stone, one side of it in the light.
        val tip = around(degrees, radius * 0.92f)
        val foot = around(degrees, radius * 0.34f)
        val half = (tip - foot) * 0.22f
        val side = Offset(-half.y, half.x)
        val waist = foot + (tip - foot) * 0.6f
        drawPath(path(foot, waist + side, tip), tones.at(if (focused) 0.92f else 0.78f))
        drawPath(path(foot, waist - side, tip), tones.at(0.55f))
    }

    private val SEAM = 7.dp
    private const val RIDGE = 2.4f
    private val SEAM_WIDTHS = floatArrayOf(11f, 6f, 15f, 8f, 5f, 12f, 9f, 17f, 7f)
    private val SEAM_LEANS = floatArrayOf(2f, -3f, 3.5f, -1.5f, 2.5f, -4f, 1.5f)
    private val SEAM_LIGHTS = floatArrayOf(0.62f, 0.86f, 0.48f, 0.72f, 0.93f, 0.55f, 0.78f, 0.42f, 0.68f, 0.88f, 0.52f)
}
