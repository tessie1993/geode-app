package dev.geode.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.unit.dp

/**
 * The design tokens every theme of the app shares ([Skin] holds what differs).
 *
 * Every colour, spacing step, radius and duration the UI draws with comes from here, so the look
 * can be changed in one place and this file (with [GeodeTheme]) can move into a
 * `:core:designsystem` module without dragging screens along. Nothing in here touches `android.*`.
 *
 * The visual is the artwork: dark grounds with a trace of colour ([GroundTint]), one accent, the visual's
 * ([VisualAccent]) or the theme's own, surfaces the theme draws ([Finish]), and a condensed face for dense rows.
 * Controls that float over the live visual are black glass ([GeodeGlass]). Dark only, by decision: no light
 * variant and no dynamic colour.
 */
object GeodeColors {
    /**
     * A macro knob's second arc: who turns it besides the user's hand, Serum's way. Hues apart from each other and
     * from the blue fallback accent, each readable on black at the knob's stroke.
     */
    val ModWave = Color(0xFF6FE3C6)
    val ModEnvelope = Color(0xFFFFB86B)
    val ModBoth = Color(0xFFF08CF5)

    val Canvas = Color(0xFF000000)

    /** The lightest ground a screen draws text on (a raised row on its greenest tint, [GroundTint]): what text is checked against. */
    val LightestGround = Color(0xFF173036)

    /** The accent when the visual gives none ([VisualAccent.Fallback]). */
    val Primary = Color(0xFF9CC7FF)
    val OnPrimary = Color(0xFF00213F)
    val PrimaryContainer = Color(0xFF1B2B40)
    val OnPrimaryContainer = Color(0xFFD3E4FF)

    val Secondary = Color(0xFFC3C7D2)
    val OnSecondary = Color(0xFF1B1D22)
    val OnSecondaryContainer = Color(0xFFE1E4EE)

    val Tertiary = Color(0xFFD9C2F0)
    val OnTertiary = Color(0xFF2A1840)

    val OnCanvas = Color(0xFFF3F1EA)
    val OnSurface = Color(0xFFF3F1EA)

    /**
     * Switch borders, unchecked thumbs, text-field and segmented-button edges. Not text, but these
     * controls are drawn on the glass, so it clears WCAG's 3:1 non-text minimum on
     * [GeodeGlass.WorstBackdrop] (about 3.1:1), not only on black (8.2:1) and on the Switch track
     * (5.9:1). The old #74767F read 1.8:1 on the worst-case glass.
     */
    val Outline = Color(0xFFA0A2AC)

    val Error = Color(0xFFFFB4AB)
    val OnError = Color(0xFF690005)
    val ErrorContainer = Color(0xFF93000A)
    val OnErrorContainer = Color(0xFFFFDAD6)

    val Scrim = Color(0xFF000000)

    /** The shadow under floating glass: black, so it reads as depth over a bright visual. */
    val Shadow = Color(0xFF000000)
}

/**
 * The dark grounds of a screen, tinted from the accent so they belong to the visual.
 *
 * Warm accents sit on their opposite, a cool dark (gold on night blue, orange on deep teal), which is
 * what makes them glow; cool accents sit on their own hue. Either way the ground stays between teal
 * and violet: a dark brown or olive reads as dirty, not as colour. Saturation is low and the
 * lightnesses are fixed, so every accent gives the same steps and the same contrast.
 */
internal class GroundTint private constructor(
    private val hue: Float,
    private val strength: Float,
    /** Every step but the lightest is darker: an unlit pixel of an OLED screen is the ground. */
    private val black: Boolean = false,
) {
    /** Behind the tab bar: a step below the ground. */
    val deep = tone(0.55f, if (black) 0f else 0.05f)

    /** The screen itself. */
    val ground = tone(0.45f, if (black) 0f else 0.08f)
    val raisedLow = tone(0.42f, if (black) 0.045f else 0.11f)

    /** Rows, chips and the mini player. */
    val raised = tone(0.40f, if (black) 0.09f else 0.15f)
    val raisedHigh = tone(0.34f, if (black) 0.15f else 0.21f)
    val line = tone(0.34f, if (black) 0.20f else 0.25f)

    /** Secondary text: light enough for 4.5:1 on the worst glass too ([GeodeGlass.WorstBackdrop]). */
    val quietText = tone(0.26f, 0.81f)

    /** The part of a song's line still to come, against [ground] and [raised]. */
    val unplayed = tone(0.22f, 0.53f)

    private fun tone(
        saturation: Float,
        lightness: Float,
    ): Color = Color.hsl(hue, saturation * strength, lightness)

    companion object {
        private const val COOLEST = 190f
        private const val WARMEST = 285f

        /** Straight across from gold is a flat steel blue; a little further round it is indigo. */
        private const val LEAN = 9f
        private const val FULL_SATURATION = 0.6f

        /** A quiet accent (a grey visual) keeps at least this much of the tint. */
        private const val MIN_STRENGTH = 0.35f

        fun from(accent: Color): GroundTint = near(accent, 1f)

        /** The grounds that belong to [accent], holding back its colour to [strength] of it. */
        fun near(
            accent: Color,
            strength: Float,
        ): GroundTint {
            val hsl = Hsl.of(accent)
            val own = hsl.hue.mod(360f)
            val hue = if (own in COOLEST..WARMEST) own else ((own + 180f + LEAN).mod(360f)).coerceIn(COOLEST, WARMEST)
            return GroundTint(hue, (hsl.saturation / FULL_SATURATION).coerceIn(MIN_STRENGTH, 1f) * strength)
        }

        /** The grounds of a theme with a colour of its own, whatever the visual is. */
        fun of(
            hue: Float,
            strength: Float,
            black: Boolean = false,
        ): GroundTint = GroundTint(hue, strength, black)
    }
}

/**
 * The glass. The few surfaces that float over the live visual (the Macros drawer, the tour's cards) are matte black at [MATTE_FILL] over the live visual, lifted by a soft shadow
 * ([GeodeElevation.Floating]) instead of an edge: draw them with `Modifier.floatingGlass`.
 *
 * WHY the alphas are what they are: text on the glass has to stay readable over any frame the
 * visual draws, and the worst frame is pure white. Black at alpha α over white leaves a grey of
 * 1 − α (Android blends in sRGB), and nothing
 * under it darkens that white. So the floor is set by contrast against that grey,
 * [WorstBackdrop], with a raised fill ([FILL_RAISED]) on top, because a chosen row lightens it
 * further. Material 3 › Typography › Color & contrast: "Small text should achieve a contrast ratio
 * of 4.5:1" and "Large text should achieve a contrast ratio of 3:1"
 * (m3.material.io/styles/typography/applying-type), WCAG 2.1's 1.4.3 and, for icons and control
 * edges, 1.4.11 ([GeodeContrast]). Measured on that grey (issue #559):
 *
 * | Glass α                       | OnSurface | OnSurfaceVariant | Outline | accent at 7:1 on black |
 * |-------------------------------|-----------|------------------|---------|------------------------|
 * | 0.35, the old floor           | 2.0:1     | 1.0:1 (#A6A8B2)  | 1.9:1   | 1.2:1                  |
 * | 0.62, the old tab bar         | 5.0:1     | 2.6:1 (#A6A8B2)  | 1.4:1   | 2.1:1                  |
 * | 0.72 + raised 0.05, the floor | 6.4:1     | 4.7:1 (#C4C6D0)  | 3.1:1   | lifted to 4.5:1        |
 *
 * What sets no fill of its own draws at the floor.
 */
object GeodeGlass {
    /**
     * The range a glass's fill is held to. The floor is the lowest alpha
     * at which every text role on [WorstBackdrop] still clears 4.5:1 (secondary text and the
     * fallback accent are the tight ones, about 4.6:1); the old 0.35 left body text at 2:1 over a
     * white frame. The ceiling keeps a trace of the visual through it.
     */
    const val MATTE_FILL_MIN = 0.72f
    const val MATTE_FILL_MAX = 0.92f

    /** The default glass is the floor: the lowest alpha that passes contrast ([MATTE_FILL_MIN]). */
    const val MATTE_FILL = MATTE_FILL_MIN

    /**
     * A raised control on glass (a chip, the chosen row): white at this alpha over the matte. It
     * lightens what lies under the text, so it counts in [WorstBackdrop]; at the old 0.10 secondary
     * text on a chosen row could not reach 4.5:1 without crowding OnSurface.
     */
    const val FILL_RAISED = 0.05f

    /** Disabled content: exempt from the contrast minimums (WCAG 1.4.3; M3 says the same). */
    const val DISABLED_CONTENT = 0.38f

    /**
     * The lightest thing text on the glass can sit on: the glass at [MATTE_FILL_MIN] over a pure
     * white frame, with [FILL_RAISED] on top, a grey of about #515151 (relative luminance 0.081).
     * Every text colour drawn on glass is held to the minimums against this ([contrastOnGlass]),
     * and the accent rule lifts the visual's colour until it reads here too ([VisualAccent]).
     */
    val WorstBackdrop: Color =
        Color.White
            .copy(alpha = FILL_RAISED)
            .compositeOver(GeodeColors.Canvas.copy(alpha = MATTE_FILL_MIN).compositeOver(Color.White))

    /** The hairline round an outlined or tonal button (`CrystalButton`): white at this alpha. */
    const val EDGE = 0.12f
}

/** Shadow depth of the floating glass. Soft and real: an ambient and a key shadow, no glow. */
object GeodeElevation {
    val Floating = 12.dp

    /** A pop-up over the sheet (a menu, a dialog). */
    val Overlay = 16.dp

    /** Shadow strength: alpha of [GeodeColors.Shadow] for the ambient and key (spot) shadows. */
    const val AMBIENT_ALPHA = 0.45f
    const val SPOT_ALPHA = 0.65f
}

object GeodeSpacing {
    val XXS = 2.dp
    val XS = 4.dp
    val S = 8.dp
    val M = 12.dp
    val L = 16.dp
    val XL = 24.dp
    val XXL = 32.dp

    /** How far floating glass sits in from the screen edges (and the system bars). */
    val EdgeInset = 12.dp

    /** The edge inset on compact heights or narrow widths, where 4 dp each side matters. */
    val EdgeInsetCompact = 8.dp

    /** Minimum touch target, from the Android accessibility guidance. */
    val TouchTarget = 48.dp
}

/**
 * Corner radii, Material 3's shape scale. Floating glass uses [Floating] (M3's extra-large, about
 * 28 dp) whatever the Look setting's corner style; controls inside it follow the M3 shapes that
 * setting picks.
 */
object GeodeRadius {
    val Small = 8.dp
    val Medium = 12.dp
    val Large = 16.dp
    val ExtraLarge = 28.dp

    /** The sheet, mini player, quick settings and pop-ups. */
    val Floating = ExtraLarge
}

/**
 * Motion values. Most animation goes through `MaterialTheme.motionScheme` ([geodeMotionScheme]);
 * the spring constants are M3 Expressive's tokens, kept here so the press feedback and any
 * hand-built animation use the same numbers.
 */
object GeodeMotion {
    /** Press feedback: its duration in milliseconds and how far a pressed control shrinks. */
    const val PRESS = 90
    const val PRESS_SCALE = 0.97f

    /** Spatial springs (position, size, scale): a little overshoot, then settle. */
    const val SPATIAL_DAMPING = 0.8f
    const val SPATIAL_FAST_DAMPING = 0.6f
    const val SPATIAL_FAST = 800f
    const val SPATIAL_DEFAULT = 380f

    /** Effects springs (alpha, colour): critically damped, no bounce. */
    const val EFFECTS_FAST = 3800f
    const val EFFECTS_DEFAULT = 1600f
    const val EFFECTS_SLOW = 800f
}

/**
 * Minimum contrast ratios, from WCAG 2.1 AA, which Material 3 › Typography › Color & contrast
 * adopts: "Small text should achieve a contrast ratio of 4.5:1", large text 3:1.
 *
 * A ratio is (L1 + 0.05) / (L2 + 0.05), L1 the lighter colour's relative luminance and L2 the
 * darker's. Relative luminance is 0.2126 R + 0.7152 G + 0.0722 B on linear channels, each sRGB
 * channel c (0..1) linearised as c / 12.92 at or below 0.04045, else ((c + 0.055) / 1.055)^2.4
 * (WCAG 2.1, "relative luminance", w3.org/TR/WCAG21/#dfn-relative-luminance). Compose's
 * `Color.luminance()` is that formula, so [contrastRatio] is too.
 */
object GeodeContrast {
    /** Small text (under 18 sp, or 14 sp bold): WCAG 1.4.3. */
    const val BODY_MIN = 4.5f

    /** Large text, icons and control edges: WCAG 1.4.3's large-text and 1.4.11's non-text minimum. */
    const val LARGE_MIN = 3f
}
