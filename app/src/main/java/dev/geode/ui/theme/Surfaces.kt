package dev.geode.ui.theme

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.toOffset
import kotlin.math.ceil
import kotlin.math.floor

/*
 * The surfaces every screen is made of, drawn by the theme in use ([Skin.finish]). A screen names the piece it wants,
 * never a colour or a texture, so all of them follow the theme.
 */

/** The tray the controls lie on, under the picture. It has the theme's own corners. */
@Composable
internal fun Modifier.tray(): Modifier {
    val skin = LocalSkin.current
    return clip(skin.trayShape).surface { finish, palette ->
        with(finish) { tray(palette, skin.trayShape.createOutline(size, layoutDirection, this@surface), skin.trayCorner.toPx()) }
    }
}

/** A key, a chip or a small raised panel; [lit] is the chosen one. */
@Composable
internal fun Modifier.litPanel(
    shape: Shape,
    lit: Boolean = false,
): Modifier =
    clip(shape).surface { finish, palette ->
        with(finish) { key(palette, shape.createOutline(size, layoutDirection, this@surface), lit) }
    }

/** The page's one main action. */
@Composable
internal fun Modifier.litBar(
    shape: Shape,
    enabled: Boolean = true,
): Modifier {
    val shown = if (enabled) this else dimmed()
    return shown.clip(shape).surface { finish, palette ->
        with(finish) { bar(palette, shape.createOutline(size, layoutDirection, this@surface)) }
    }
}

/** The open tab's mark along its [edge]. Draws nothing while not [on]. */
@Composable
internal fun Modifier.litTab(
    on: Boolean,
    edge: LitEdge = LitEdge.TOP,
): Modifier = if (on) surface { finish, palette -> with(finish) { tab(palette, edge == LitEdge.TOP) } } else this

/** Which side of a tab its mark runs along: the side away from the page it opens. */
internal enum class LitEdge { TOP, BOTTOM }

/**
 * A round button. [main] is kept for the one control a screen is about: it may shine past its bounds, so leave a
 * quarter of its size free around it. Not [enabled], the whole of it is dimmed, that shine included.
 */
@Composable
internal fun Modifier.roundDial(
    main: Boolean = false,
    enabled: Boolean = true,
): Modifier =
    surface { finish, palette ->
        val reach = Rect(Offset.Zero, size).inflate(size.maxDimension * SHINE)
        painted(reach, if (enabled) 1f else GeodeGlass.DISABLED_CONTENT, with(finish) { dial(palette, main) })
    }

/**
 * [piece] painted once into a picture of [area] and laid down whole from then on, as faint as [alpha]. For a piece made of
 * many shapes: the graphics chip would cut each of them anew every time anything on the screen moves.
 */
internal fun CacheDrawScope.painted(
    area: Rect,
    alpha: Float = 1f,
    piece: Drawing,
): Drawing {
    // Whole pixels, so the picture lies on the screen's own and stays sharp.
    val place = area.roundOut()
    if (size.isEmpty() || place.isEmpty) return {}
    val picture = ImageBitmap(place.width, place.height)
    val canvas = Canvas(picture).apply { translate(-place.left.toFloat(), -place.top.toFloat()) }
    CanvasDrawScope().draw(this, layoutDirection, canvas, size, piece)
    val corner = place.topLeft.toOffset()
    return { drawImage(picture, corner, alpha) }
}

private fun Rect.roundOut() = IntRect(floor(left).toInt(), floor(top).toInt(), ceil(right).toInt(), ceil(bottom).toInt())

/** How far past its bounds a dial may shine, as a share of its size. */
private const val SHINE = 0.3f

/** The theme's grain over the ground of a whole screen. */
@Composable
internal fun Modifier.grain(): Modifier {
    val grain = LocalGrain.current ?: return this
    return drawBehind { sheet(grain) }
}

private fun Modifier.dimmed(): Modifier = graphicsLayer { alpha = GeodeGlass.DISABLED_CONTENT }

/** Draws a piece behind the content, made again only for a new size, theme or scheme. */
@Composable
private fun Modifier.surface(make: CacheDrawScope.(Finish, Palette) -> Drawing): Modifier {
    val finish = LocalSkin.current.finish
    val palette = palette()
    return drawWithCache { onDrawBehind(make(finish, palette)) }
}
