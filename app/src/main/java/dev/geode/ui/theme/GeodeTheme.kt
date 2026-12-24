package dev.geode.ui.theme

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import dev.geode.R
import dev.geode.model.AppTheme
import dev.geode.ui.ColorDerive

/**
 * The colour scheme, built from [GeodeColors].
 *
 * [accentSource] is the current visual's main colour; the primary colours are derived from it
 * through [VisualAccent] (its hue, lifted until it reads on black), and the grounds, raised surfaces
 * and quiet text take a trace of colour from it too ([GroundTint]), so the whole screen belongs to
 * the visual. Null keeps the theme's own #9CC7FF family. [accentIntensity] scales the accent's
 * saturation (the Look setting); [fontColorOverride] is the user's chosen text colour, applied only
 * where it stays readable on the canvas. [skin] is the theme: its grounds, and its accent where it has one of its
 * own, which neither [accentSource] nor [accentIntensity] changes.
 */
internal fun geodeColorScheme(
    accentIntensity: Float = 1f,
    fontColorOverride: Color? = null,
    accentSource: Color? = null,
    skin: Skin = Skin.of(AppTheme.GEODE),
): ColorScheme {
    fun Color.intensity(): Color = Color(ColorDerive.scaleSaturation(toArgbInt(), accentIntensity))
    // Intensity first, then the rule, so a fully saturated Look setting cannot push the accent
    // back under the contrast floor.
    // A theme's own colour is used as it is: chosen to read on its grounds, and its floating glass is darker for it.
    val accent = skin.accent ?: accentSource?.let { VisualAccent.from(it.intensity()) }
    val ground = skin.grounds(accent ?: GeodeColors.Primary)
    val base =
        darkColorScheme(
            primary = accent ?: GeodeColors.Primary.intensity(),
            onPrimary = accent?.let(VisualAccent::onAccent) ?: GeodeColors.OnPrimary,
            primaryContainer = accent?.let(VisualAccent::container) ?: GeodeColors.PrimaryContainer,
            onPrimaryContainer = accent?.let(VisualAccent::onContainer) ?: GeodeColors.OnPrimaryContainer,
            secondary = GeodeColors.Secondary,
            onSecondary = GeodeColors.OnSecondary,
            // A step over the raised ground: the second button lies on a tray that is that colour itself.
            secondaryContainer = Color.White.copy(alpha = BUTTON_LIFT).compositeOver(ground.raisedHigh),
            onSecondaryContainer = GeodeColors.OnSecondaryContainer,
            tertiary = GeodeColors.Tertiary.intensity(),
            onTertiary = GeodeColors.OnTertiary,
            background = ground.ground,
            onBackground = GeodeColors.OnCanvas,
            surface = ground.ground,
            onSurface = GeodeColors.OnSurface,
            surfaceVariant = ground.raised,
            onSurfaceVariant = ground.quietText,
            surfaceContainerLowest = ground.deep,
            surfaceContainerLow = ground.raisedLow,
            surfaceContainer = ground.raised,
            surfaceContainerHigh = ground.raised,
            surfaceContainerHighest = ground.raisedHigh,
            surfaceBright = ground.raisedHigh,
            surfaceDim = ground.deep,
            outline = GeodeColors.Outline,
            outlineVariant = ground.line,
            error = GeodeColors.Error,
            onError = GeodeColors.OnError,
            errorContainer = GeodeColors.ErrorContainer,
            onErrorContainer = GeodeColors.OnErrorContainer,
            scrim = GeodeColors.Scrim,
        )
    val font = fontColorOverride?.takeIf { isReadableOnCanvas(it) } ?: return base
    return base.copy(
        onBackground = font,
        onSurface = font,
        onSurfaceVariant = secondaryTextFor(font),
        onPrimaryContainer = font,
        onSecondaryContainer = font,
    )
}

/**
 * Secondary text dims the user's font colour, but a font colour that only just passes on its own
 * would fail once dimmed (a 4.7:1 grey at 78% is 3.2:1), so the dimming backs off until the blended
 * colour still meets the body-text minimum, down to no dimming at all.
 */
internal fun secondaryTextFor(font: Color): Color {
    var alpha = SECONDARY_TEXT_ALPHA
    while (alpha < 1f) {
        val dimmed = font.copy(alpha = alpha)
        val blended = dimmed.compositeOver(GeodeColors.LightestGround)
        if (contrastRatio(blended, GeodeColors.LightestGround) >= GeodeContrast.BODY_MIN) return dimmed
        alpha += 0.04f
    }
    return font
}

private const val SECONDARY_TEXT_ALPHA = 0.78f
private const val BUTTON_LIFT = 0.09f

/** Whether [color] meets the body-text contrast minimum on every ground a screen draws. */
fun isReadableOnCanvas(color: Color): Boolean = contrastRatio(color, GeodeColors.LightestGround) >= GeodeContrast.BODY_MIN

/** The app's one typeface, bundled so it reads the same on every phone; a letter it lacks falls back to the system's. */
internal val AppFont =
    FontFamily(
        Font(R.font.barlow_semi_condensed_regular, FontWeight.Normal),
        Font(R.font.barlow_semi_condensed_medium, FontWeight.Medium),
        Font(R.font.barlow_semi_condensed_semibold, FontWeight.SemiBold),
        Font(R.font.barlow_semi_condensed_bold, FontWeight.Bold),
    )

/** Figures of one width, for times and values that change in place. */
internal const val TABULAR_FIGURES = "tnum"

/**
 * The type scale on [AppFont], the big titles in the theme's own [headings], scaled by the user's text-size setting. It is a condensed face, so each
 * step is set a little larger than Material's: big bold headings, and small text no smaller than 13 sp.
 *
 * Every sp of a style is scaled (size, line height, letter spacing), as Android's own font scale
 * does, so the setting acts as the app's font scale. Scaling the type rather than `LocalDensity` is
 * what lets it reach every Dialog and Popup: their windows take a fresh density from the context,
 * but they inherit the theme.
 */
fun geodeTypography(
    textScale: Float = 1f,
    headings: FontFamily = AppFont,
): Typography {
    fun style(
        size: Float,
        line: Float,
        weight: FontWeight,
        tracking: Float = 0f,
        family: FontFamily = AppFont,
    ) = TextStyle(
        fontFamily = family,
        fontWeight = weight,
        fontSize = size.sp.scaledBy(textScale),
        lineHeight = line.sp.scaledBy(textScale),
        letterSpacing = tracking.sp.scaledBy(textScale),
    )
    return Typography(
        displayLarge = style(56f, 60f, FontWeight.Bold, -0.8f, headings),
        displayMedium = style(48f, 52f, FontWeight.Bold, -0.7f, headings),
        displaySmall = style(42f, 44f, FontWeight.Bold, -0.6f, headings),
        headlineLarge = style(34f, 40f, FontWeight.Bold, -0.3f, headings),
        headlineMedium = style(28f, 34f, FontWeight.Bold, -0.2f, headings),
        headlineSmall = style(24f, 30f, FontWeight.Bold, family = headings),
        titleLarge = style(20f, 26f, FontWeight.SemiBold),
        titleMedium = style(18f, 24f, FontWeight.SemiBold),
        titleSmall = style(17f, 22f, FontWeight.SemiBold),
        bodyLarge = style(17f, 24f, FontWeight.Normal),
        bodyMedium = style(16f, 22f, FontWeight.Normal),
        bodySmall = style(15f, 20f, FontWeight.Normal),
        labelLarge = style(16f, 20f, FontWeight.Medium),
        labelMedium = style(14f, 18f, FontWeight.Medium),
        labelSmall = style(13f, 16f, FontWeight.Medium),
    )
}

private fun TextUnit.scaledBy(factor: Float): TextUnit = if (isSp) this * factor else this

/**
 * The user's text size as the theme applied it (1 outside the theme), for the few rules that
 * read `LocalDensity.fontScale`: the app's font scale is that times this.
 */
val LocalTextScale = compositionLocalOf { 1f }

/** The current visual's main colour, for a setting's preview to make an accent from as the app does. */
val LocalAccentSource = compositionLocalOf<Color?> { null }

/**
 * [color]'s contrast against the worst the glass can put behind it ([GeodeGlass.WorstBackdrop]:
 * the floor alpha over a white frame, raised fill on top). Text drawn on floating glass needs
 * [GeodeContrast.BODY_MIN] here, icons and control edges [GeodeContrast.LARGE_MIN]; black alone is
 * the best case, not the one that fails.
 */
internal fun contrastOnGlass(color: Color): Float = contrastRatio(color, GeodeGlass.WorstBackdrop)

/** WCAG 2.1's contrast ratio of two opaque colours ([GeodeContrast] has the formula). */
internal fun contrastRatio(
    a: Color,
    b: Color,
): Float {
    val la = a.luminance()
    val lb = b.luminance()
    return (maxOf(la, lb) + 0.05f) / (minOf(la, lb) + 0.05f)
}

private fun Color.toArgbInt(): Int =
    ((alpha * 255f + 0.5f).toInt() shl 24) or
        ((red * 255f + 0.5f).toInt() shl 16) or
        ((green * 255f + 0.5f).toInt() shl 8) or
        (blue * 255f + 0.5f).toInt()
