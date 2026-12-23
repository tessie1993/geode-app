package dev.geode.ui.theme

import androidx.annotation.DrawableRes
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.model.AppTheme

/**
 * One theme of the app: its grounds, its accent and what its surfaces are made of ([finish]). Every screen is laid out
 * the same in all of them; a theme only changes how a thing looks, never where it is or what it does.
 *
 * [accent] is the theme's own colour; null is a theme that takes the visual's ([VisualAccent]). [grounds] makes the dark
 * steps the screens stand on from the accent. [headings] is the face of the big titles.
 */
internal class Skin(
    val theme: AppTheme,
    val finish: Finish,
    val accent: Color? = null,
    val grounds: (accent: Color) -> GroundTint,
    val trayCorner: Dp,
    val headings: FontFamily = AppFont,
    val shapes: Shapes = Shapes(),
    @param:DrawableRes val grain: Int? = null,
    /** The live visual shows through the tray, dimmed. */
    val seeThrough: Boolean = false,
) {
    /** The lightest the glass that floats over the visual may be with this accent on it ([floatingGlass]). */
    val glassFloor: Float = if (accent == null) GeodeGlass.MATTE_FILL_MIN else OWN_COLOUR_GLASS

    val trayShape: Shape = RoundedCornerShape(topStart = trayCorner, topEnd = trayCorner)

    companion object {
        /** A theme's own accent is not lifted to read on the thinnest glass, so its glass is held darker. */
        private const val OWN_COLOUR_GLASS = 0.86f

        private val Geode =
            Skin(
                theme = AppTheme.GEODE,
                finish = GeodeFinish,
                grounds = { GroundTint.near(it, strength = 0.14f) },
                trayCorner = 24.dp,
                grain = R.drawable.grain_stone,
            )
        private val HiFi =
            Skin(
                theme = AppTheme.HIFI,
                finish = HiFiFinish,
                accent = Color(0xFFEBC98A),
                grounds = { GroundTint.of(hue = 34f, strength = 0.22f) },
                trayCorner = 0.dp,
                headings = FontFamily.Serif,
                shapes = corners(4, 6, 8, 10, 14),
                grain = R.drawable.grain_leather,
            )
        private val Glass =
            Skin(
                theme = AppTheme.GLASS,
                finish = GlassFinish,
                grounds = { GroundTint.near(it, strength = 0.7f) },
                trayCorner = 28.dp,
                shapes = corners(8, 12, 16, 20, 28),
                seeThrough = true,
            )
        private val Vivid =
            Skin(
                theme = AppTheme.VIVID,
                finish = VividFinish,
                accent = Color(0xFFF48BE6),
                grounds = { GroundTint.of(hue = 234f, strength = 0.85f) },
                trayCorner = 26.dp,
                shapes = corners(8, 12, 16, 20, 28),
            )
        private val Luminous =
            Skin(
                theme = AppTheme.LUMINOUS_BLACK,
                finish = LuminousFinish,
                accent = Color(0xFF5DDFFF),
                grounds = { GroundTint.of(hue = 210f, strength = 0.3f, black = true) },
                trayCorner = 22.dp,
            )
        private val Calm =
            Skin(
                theme = AppTheme.CALM,
                finish = CalmFinish,
                accent = Color(0xFFFF8A78),
                grounds = { GroundTint.of(hue = 225f, strength = 0.12f) },
                trayCorner = 32.dp,
                shapes = corners(10, 16, 20, 26, 32),
            )

        fun of(theme: AppTheme): Skin =
            when (theme) {
                AppTheme.GEODE -> Geode
                AppTheme.HIFI -> HiFi
                AppTheme.GLASS -> Glass
                AppTheme.VIVID -> Vivid
                AppTheme.LUMINOUS_BLACK -> Luminous
                AppTheme.CALM -> Calm
            }

        private fun corners(
            extraSmall: Int,
            small: Int,
            medium: Int,
            large: Int,
            extraLarge: Int,
        ) = Shapes(
            extraSmall = RoundedCornerShape(extraSmall.dp),
            small = RoundedCornerShape(small.dp),
            medium = RoundedCornerShape(medium.dp),
            large = RoundedCornerShape(large.dp),
            extraLarge = RoundedCornerShape(extraLarge.dp),
        )
    }
}

internal val LocalSkin = staticCompositionLocalOf { Skin.of(AppTheme.GEODE) }

/** The [Skin]'s grain as a brush that repeats over any ground; null for a theme with smooth surfaces. */
internal val LocalGrain = staticCompositionLocalOf<Brush?> { null }

/** Decoded once for the theme. The tile is light and shade alone, so one lies on every ground. */
@Composable
internal fun rememberGrain(skin: Skin): Brush? {
    val tile = skin.grain?.let { ImageBitmap.imageResource(it) } ?: return null
    return remember(tile) { ShaderBrush(ImageShader(tile, TileMode.Repeated, TileMode.Repeated)) }
}

/** What a [Finish] draws with: the scheme in use and the grain. */
internal class Palette(
    val cs: ColorScheme,
    val grain: Brush?,
) {
    val accent: Color get() = cs.primary
}

@Composable
@ReadOnlyComposable
internal fun palette(): Palette = Palette(MaterialTheme.colorScheme, LocalGrain.current)
