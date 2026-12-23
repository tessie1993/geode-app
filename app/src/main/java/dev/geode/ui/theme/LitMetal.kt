package dev.geode.ui.theme

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.DrawResult
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * What the app is made of: dark panels lit from above, metal rings, and the accent as the only light in the room.
 *
 * Every surface has one light source, straight over the screen, so a panel is a little brighter at its top edge and a
 * ring shines where the light meets it. What is chosen glows in the accent, which is the visual's own colour, so the
 * controls look lit by the picture. All of it is gradients made once for a size and a colour ([drawWithCache]): no
 * blur, no extra layer, and nothing that runs on every frame.
 */
@Composable
fun Modifier.litPanel(
    shape: Shape,
    lit: Boolean = false,
): Modifier {
    val cs = MaterialTheme.colorScheme
    return clip(shape).drawWithCache { panel(cs, shape, lit) }
}

private fun CacheDrawScope.panel(
    cs: ColorScheme,
    shape: Shape,
    lit: Boolean,
): DrawResult {
    val outline = shape.createOutline(size, layoutDirection, this)
    val top = TOP_LIGHT.compositeOver(cs.surfaceContainer)
    val face = Brush.verticalGradient(listOf(top, cs.surfaceContainerLow))
    val edge =
        if (lit) {
            Brush.verticalGradient(listOf(cs.primary, cs.primary.copy(alpha = LIT_EDGE_FOOT)))
        } else {
            Brush.verticalGradient(listOf(EDGE_TOP, EDGE_FOOT))
        }
    val glow = if (lit) topGlow(cs.primary, PANEL_GLOW) else null
    // The stroke is centred on the outline and the clip keeps its inner half, so it is drawn twice as wide.
    val line = Stroke((if (lit) LIT_LINE else LINE).toPx() * 2f)
    return onDrawBehind {
        drawOutline(outline, face)
        glow?.let { drawOutline(outline, it) }
        drawOutline(outline, edge, style = line)
    }
}

/** The page's one main action: a bar of the accent itself, brighter where the light falls on it. */
@Composable
fun Modifier.litBar(
    shape: Shape,
    enabled: Boolean = true,
): Modifier {
    val accent = MaterialTheme.colorScheme.primary
    return clip(shape).drawWithCache {
        val outline = shape.createOutline(size, layoutDirection, this)
        // Only ever lighter than the accent, so the ink kept readable on the accent stays readable here.
        val sheen = Color.White.copy(alpha = BAR_SHEEN).compositeOver(accent)
        val face = Brush.verticalGradient(0f to sheen, 0.55f to accent, 1f to accent)
        val edge = Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.7f), Color.White.copy(alpha = 0.1f)))
        val line = Stroke(LINE.toPx() * 2f)
        val alpha = if (enabled) 1f else GeodeGlass.DISABLED_CONTENT
        onDrawBehind {
            drawOutline(outline, face, alpha = alpha)
            drawOutline(outline, edge, alpha = alpha, style = line)
        }
    }
}

/** The open tab: a line of light along its top [edge], falling off into the bar under it. Draws nothing while not [on]. */
@Composable
fun Modifier.litTab(
    on: Boolean,
    edge: LitEdge = LitEdge.TOP,
): Modifier {
    if (!on) return this
    val accent = MaterialTheme.colorScheme.primary
    return drawWithCache {
        val beam = Brush.horizontalGradient(0f to Color.Transparent, 0.22f to accent, 0.78f to accent, 1f to Color.Transparent)
        val thick = TAB_LINE.toPx()
        val atTop = edge == LitEdge.TOP
        val glow =
            Brush.radialGradient(
                0f to accent.copy(alpha = TAB_GLOW),
                1f to accent.copy(alpha = 0f),
                center = Offset(size.width / 2f, if (atTop) 0f else size.height),
                radius = size.width * 0.5f,
            )
        onDrawBehind {
            drawRect(glow)
            drawRect(beam, Offset(0f, if (atTop) 0f else size.height - thick), Size(size.width, thick))
        }
    }
}

/** Which side of a tab its line of light runs along: the side away from the page it opens. */
enum class LitEdge { TOP, BOTTOM }

/**
 * A round control: a polished ring round a dark dished face, as on a good amplifier. With [glow] the accent shines out
 * from behind it, which is kept for the one control a screen is about. The glow reaches past the bounds, so leave a
 * quarter of its size free around it.
 */
@Composable
fun Modifier.metalDial(
    ring: Dp = 3.dp,
    glow: Boolean = false,
): Modifier {
    val cs = MaterialTheme.colorScheme
    return drawWithCache {
        val radius = size.minDimension / 2f
        val middle = Offset(size.width / 2f, size.height / 2f)
        val thick = ring.toPx()
        val polish = Brush.sweepGradient(RING_LIGHT, middle)
        val face =
            Brush.radialGradient(
                0f to cs.surfaceContainerLowest,
                0.72f to cs.surfaceContainerLow,
                1f to cs.surfaceContainerHighest,
                center = middle.copy(y = middle.y + radius * 0.25f),
                radius = radius * 1.1f,
            )
        val rim = Brush.verticalGradient(listOf(cs.primary.copy(alpha = 0.7f), cs.primary.copy(alpha = 0.12f)))
        val halo =
            Brush.radialGradient(
                0.62f to cs.primary.copy(alpha = HALO),
                0.78f to cs.primary.copy(alpha = HALO * 0.3f),
                1f to cs.primary.copy(alpha = 0f),
                center = middle,
                radius = radius * REACH,
            )
        onDrawBehind {
            if (glow) drawCircle(halo, radius * REACH, middle)
            drawCircle(Color.Black, radius, middle)
            drawCircle(polish, radius - thick / 2f, middle, style = Stroke(thick))
            // The dark step between the ring and the face is what makes the ring stand up.
            val inner = radius - thick - STEP.toPx()
            drawCircle(face, inner, middle)
            if (glow) drawCircle(rim, inner - RIM.toPx() / 2f, middle, style = Stroke(RIM.toPx()))
        }
    }
}

/** The accent falling on a surface from its top edge. */
private fun CacheDrawScope.topGlow(
    accent: Color,
    strength: Float,
): Brush =
    Brush.radialGradient(
        0f to accent.copy(alpha = strength),
        1f to accent.copy(alpha = 0f),
        center = Offset(size.width / 2f, 0f),
        radius = maxOf(size.width * 0.6f, size.height),
    )

/** The light on a turned metal ring, clockwise from the right: bright where it faces the light, dark a quarter away. */
private val RING_LIGHT =
    listOf(
        Color(0xFF6E7078),
        Color(0xFF3A3B42),
        Color(0xFF8C8E97),
        Color(0xFFD9DADF),
        Color(0xFF6E7078),
        Color(0xFF9A9CA5),
        Color(0xFFFFFFFF),
        Color(0xFFB9BBC3),
        Color(0xFF6E7078),
    )

private val TOP_LIGHT = Color.White.copy(alpha = 0.045f)
private val EDGE_TOP = Color.White.copy(alpha = 0.20f)
private val EDGE_FOOT = Color.White.copy(alpha = 0.05f)
private const val LIT_EDGE_FOOT = 0.28f
private const val PANEL_GLOW = 0.26f
private const val TAB_GLOW = 0.26f
private const val BAR_SHEEN = 0.42f
private const val HALO = 0.5f
private const val REACH = 1.5f
private val LINE = 1.dp
private val LIT_LINE = 1.5.dp
private val TAB_LINE = 2.dp
private val STEP = 1.5.dp
private val RIM = 1.5.dp
