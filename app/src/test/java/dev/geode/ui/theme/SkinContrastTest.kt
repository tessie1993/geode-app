package dev.geode.ui.theme

import androidx.compose.material3.ColorScheme
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import dev.geode.model.AppTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Every theme's words and lines on the grounds it lays them on, for a visual of any colour and the accent intensity at
 * both its ends. A theme is only a coat of paint: nothing in it may be harder to read than in another.
 */
class SkinContrastTest {
    @Test
    fun everyThemeIsItsOwn() {
        AppTheme.entries.forEach { assertEquals(it, Skin.of(it).theme) }
    }

    @Test
    fun wordsReadOnEveryGroundOfEveryTheme() =
        everyScheme { name, cs ->
            cs.steps().forEach { ground ->
                check("$name text", cs.onSurface, ground, GeodeContrast.BODY_MIN)
                check("$name quiet text", cs.onSurfaceVariant, ground, GeodeContrast.BODY_MIN)
            }
            check("$name accent", cs.primary, cs.surfaceContainerHigh, GeodeContrast.BODY_MIN)
            check("$name word on the accent", cs.onPrimary, cs.primary, GeodeContrast.BODY_MIN)
        }

    @Test
    fun theSongStillToComeShowsOnTheTray() =
        AppTheme.entries.forEach { theme ->
            VISUALS.forEach { visual ->
                val cs = geodeColorScheme(accentSource = Skin.of(theme).accent ?: visual, skin = Skin.of(theme))
                check("$theme line", Skin.of(theme).grounds(cs.primary).unplayed, cs.surfaceContainerLow, GeodeContrast.LARGE_MIN)
            }
        }

    @Test
    fun theDialsMarkReadsOnItsFace() =
        AppTheme.entries.forEach { theme ->
            VISUALS.forEach { visual ->
                val cs = geodeColorScheme(accentSource = Skin.of(theme).accent ?: visual, skin = Skin.of(theme))
                val ink = Skin.of(theme).finish.dialInk(Palette(cs, null), main = false)
                // Hi-Fi's dials are brushed metal in the accent; every other theme's are a step above the tray.
                val face = if (theme == AppTheme.HIFI) cs.primary else cs.surfaceContainerHigh
                check("$theme dial", ink, face, GeodeContrast.LARGE_MIN)
            }
        }

    @Test
    fun theFloatingGlassOfAThemeHoldsItsOwnAccentOverAWhiteFrame() =
        AppTheme.entries.mapNotNull { Skin.of(it).takeIf { skin -> skin.accent != null } }.forEach { skin ->
            val glass = GeodeColors.Canvas.copy(alpha = skin.glassFloor).compositeOver(Color.White)
            check("${skin.theme} accent on glass", checkNotNull(skin.accent), glass, GeodeContrast.BODY_MIN)
        }

    private fun everyScheme(body: (String, ColorScheme) -> Unit) =
        AppTheme.entries.forEach { theme ->
            val skin = Skin.of(theme)
            (if (skin.accent == null) VISUALS else listOf(skin.accent)).forEach { source ->
                listOf(0.5f, 1f, 1.5f).forEach { intensity ->
                    body(
                        "$theme from $source at $intensity",
                        geodeColorScheme(accentIntensity = intensity, accentSource = source, skin = skin),
                    )
                }
            }
        }

    private fun ColorScheme.steps() =
        listOf(background, surface, surfaceContainerLowest, surfaceContainerLow, surfaceContainer, surfaceContainerHigh)

    private fun check(
        what: String,
        ink: Color,
        ground: Color,
        least: Float,
    ) {
        val ratio = contrastRatio(ink, ground)
        assertTrue("$what reads $ratio:1", ratio >= least)
    }

    private companion object {
        /** A visual of every hue, one with hardly any, and black and white. */
        val VISUALS =
            (0 until 360 step 20).map { Color.hsl(it.toFloat(), 0.9f, 0.6f) } + listOf(Color(0xFF5C5A58), Color.Black, Color.White)
    }
}
