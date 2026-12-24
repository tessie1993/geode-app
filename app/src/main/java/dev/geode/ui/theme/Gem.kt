package dev.geode.ui.theme

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** A crystal's shades, from one accent: its hue at any lightness, never so pale that it stops being a colour. */
internal class GemTones(
    accent: Color,
) {
    private val own = Hsl.of(accent)
    private val depth = (own.saturation * 0.8f).coerceIn(MIN_DEPTH, MAX_DEPTH)

    fun at(light: Float): Color = Hsl(own.hue, depth, light).withLightness(light.coerceIn(0.08f, 0.95f))

    /** What is cut into the crystal's face: dark enough to read on its table. */
    val ink: Color = at(INK)

    private companion object {
        const val MIN_DEPTH = 0.18f
        const val MAX_DEPTH = 0.72f
        const val INK = 0.08f
    }
}

/** One flat of a cut stone. */
internal class Facet(
    val path: Path,
    val colour: Color,
)

/**
 * A round cut stone seen from above, [radius] wide at [at]: a table in the middle, eight kites and the small flats round
 * them. Each flat is as light as it faces the light, and a little off from its neighbour, which is what sparkles.
 */
internal fun roundGem(
    tones: GemTones,
    at: Offset,
    radius: Float,
): List<Facet> {
    fun point(
        step: Float,
        share: Float,
    ): Offset {
        val angle = (step + 0.5f) * PI / SIDES * 2
        return at + Offset(cos(angle).toFloat(), sin(angle).toFloat()) * (radius * share)
    }

    fun facing(step: Float): Float {
        val angle = (step + 0.5f) * PI / SIDES * 2
        return (cos(angle) * LIGHT_X + sin(angle) * LIGHT_Y).toFloat()
    }

    fun flat(
        light: Float,
        a: Offset,
        b: Offset,
        c: Offset,
        d: Offset? = null,
    ) = Facet(path(a, b, c, d), tones.at(light))

    return (0 until SIDES).flatMap { i ->
        val k = i.toFloat()
        val spark = SPARKLE[i]
        val here = point(k, TABLE)
        val next = point(k + 1f, TABLE)
        val star = point(k + 0.5f, STAR)
        val before = point(k - 0.5f, STAR)
        val rim = point(k, 1f)
        val between = point(k + 0.5f, 1f)
        val after = point(k + 1f, 1f)
        listOf(
            // The table's inner reflections: opposite to the light, and never too dark for the icon on them.
            flat(0.80f - 0.05f * facing(k + 0.5f) + spark * 0.06f, at, here, next),
            flat(0.62f + 0.18f * facing(k + 0.5f) - spark * 0.08f, here, next, star),
            flat(0.47f + 0.25f * facing(k) + spark * 0.10f, here, before, rim, star),
            flat(0.33f + 0.25f * facing(k + 0.25f) + spark * 0.07f, star, rim, between),
            flat(0.27f + 0.25f * facing(k + 0.75f) - spark * 0.07f, star, between, after),
        )
    }
}

/** A tall cut stone, the seek line's handle: [radius] to each side and half as much again up and down. */
internal fun tallGem(
    tones: GemTones,
    at: Offset,
    radius: Float,
): List<Facet> {
    fun p(
        x: Float,
        y: Float,
    ) = at + Offset(x * radius, y * radius)
    val top = p(0f, -1.55f)
    val foot = p(0f, 1.55f)
    return listOf(
        Facet(path(top, p(-0.85f, -0.75f), p(-0.3f, -0.55f)), tones.at(0.80f)),
        Facet(path(top, p(-0.3f, -0.55f), p(0.35f, -0.55f)), tones.at(0.90f)),
        Facet(path(top, p(0.35f, -0.55f), p(0.85f, -0.75f)), tones.at(0.62f)),
        Facet(path(p(-0.85f, -0.75f), p(-0.3f, -0.55f), p(-0.3f, 0.55f), p(-0.85f, 0.75f)), tones.at(0.58f)),
        Facet(path(p(-0.3f, -0.55f), p(0.35f, -0.55f), p(0.35f, 0.55f), p(-0.3f, 0.55f)), tones.at(0.72f)),
        Facet(path(p(0.35f, -0.55f), p(0.85f, -0.75f), p(0.85f, 0.75f), p(0.35f, 0.55f)), tones.at(0.40f)),
        Facet(path(foot, p(-0.85f, 0.75f), p(-0.3f, 0.55f)), tones.at(0.42f)),
        Facet(path(foot, p(-0.3f, 0.55f), p(0.35f, 0.55f)), tones.at(0.52f)),
        Facet(path(foot, p(0.35f, 0.55f), p(0.85f, 0.75f)), tones.at(0.28f)),
    )
}

/** The stone, with the fine bright line a polished edge has. */
internal fun DrawScope.drawGem(
    facets: List<Facet>,
    edge: Float,
) {
    val line = Stroke(edge)
    facets.forEach { drawPath(it.path, it.colour) }
    facets.forEach { drawPath(it.path, GEM_EDGE, style = line) }
}

/** The three or four sided shape between these corners. */
internal fun path(
    a: Offset,
    b: Offset,
    c: Offset,
    d: Offset? = null,
): Path =
    Path().apply {
        moveTo(a.x, a.y)
        lineTo(b.x, b.y)
        lineTo(c.x, c.y)
        if (d != null) lineTo(d.x, d.y)
        close()
    }

private const val SIDES = 8
private const val TABLE = 0.56f
private const val STAR = 0.76f
private const val LIGHT_X = -0.45
private const val LIGHT_Y = -0.89
private val SPARKLE = floatArrayOf(0.4f, -0.8f, 0.9f, -0.3f, 0.7f, -1f, 0.2f, -0.5f)
private val GEM_EDGE = Color.White.copy(alpha = 0.22f)
