package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.data.GeneralSettings
import dev.geode.model.AppTheme
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LitEdge
import dev.geode.ui.theme.LocalAccentSource
import dev.geode.ui.theme.LocalGrain
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.Skin
import dev.geode.ui.theme.geodeColorScheme
import dev.geode.ui.theme.geodeTypography
import dev.geode.ui.theme.litPanel
import dev.geode.ui.theme.litTab
import dev.geode.ui.theme.palette
import dev.geode.ui.theme.rememberGrain
import dev.geode.ui.theme.roundDial
import dev.geode.ui.theme.tray

/**
 * The app's themes, all in sight at once, each as a small Player in its own materials and the colour it would have
 * with these settings ([accentSourceFor]), so its picture is what picking it gives.
 */
@Composable
internal fun ThemePicker(
    settings: GeneralSettings,
    onPick: (AppTheme) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S)) {
        Text(stringResource(R.string.look_theme), style = MaterialTheme.typography.labelMedium)
        BoxWithConstraints(Modifier.selectableGroup()) {
            val columns = if (maxWidth >= ONE_ROW_WIDTH) AppTheme.entries.size else COLUMNS
            Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.M)) {
                AppTheme.entries.chunked(columns).forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.M)) {
                        row.forEach { theme ->
                            val accent = accentSourceFor(settings.copy(theme = theme), LocalAccentSource.current)
                            ThemeCard(theme, theme == settings.theme, accent, { onPick(theme) }, Modifier.weight(1f))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ThemeCard(
    theme: AppTheme,
    selected: Boolean,
    accent: Color?,
    onSelect: () -> Unit,
    modifier: Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val shape = MaterialTheme.shapes.medium
    Column(
        modifier.selectable(selected = selected, role = Role.RadioButton, onClick = onSelect),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(GeodeSpacing.XS),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .border(if (selected) 2.dp else 1.dp, if (selected) cs.primary else cs.outlineVariant, shape)
                .padding(PICTURE_FRAME)
                .clip(shape),
        ) { ThemePicture(Skin.of(theme), accent) }
        Text(
            stringResource(theme.labelRes()),
            Modifier.padding(bottom = GeodeSpacing.XS),
            style = MaterialTheme.typography.labelMedium,
            fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
            color = if (selected) accentTextColor() else cs.onSurface,
            textAlign = TextAlign.Center,
        )
    }
}

/** The Player in [skin], laid out at its real sizes and drawn small. */
@Composable
private fun ThemePicture(
    skin: Skin,
    accent: Color?,
) {
    val density = LocalDensity.current.density
    CompositionLocalProvider(
        LocalSkin provides skin,
        LocalGrain provides rememberGrain(skin),
        LocalDensity provides Density(density * SMALL, 1f),
    ) {
        MaterialTheme(
            colorScheme = remember(skin, accent) { geodeColorScheme(accentSource = accent, skin = skin) },
            shapes = skin.shapes,
            typography = remember(skin) { geodeTypography(headings = skin.headings) },
        ) {
            val cs = MaterialTheme.colorScheme
            Box(
                Modifier
                    .fillMaxWidth()
                    .aspectRatio(PICTURE_SHAPE)
                    .drawBehind {
                        drawRect(lerp(cs.primary, Color.Black, 0.86f))
                        // A stand-in for the visual, in the colour it has.
                        val at = Offset(size.width / 2f, size.height * 0.24f)
                        val wide = size.width * 0.62f
                        drawCircle(
                            Brush.radialGradient(
                                0f to cs.primary,
                                0.3f to cs.primary.copy(alpha = 0.55f),
                                1f to Color.Transparent,
                                center = at,
                                radius = wide,
                            ),
                            wide,
                            at,
                        )
                    }.clearAndSetSemantics { },
                contentAlignment = Alignment.BottomCenter,
            ) { SmallTray() }
        }
    }
}

@Composable
private fun SmallTray() {
    val ink = MaterialTheme.colorScheme.onSurface
    val quiet = MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        Modifier.fillMaxWidth().tray().padding(horizontal = 18.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            repeat(TABS) { i ->
                Box(Modifier.width(58.dp).height(34.dp).litTab(on = i == 0, LitEdge.BOTTOM), Alignment.Center) {
                    Bar(if (i == 0) ink else quiet, 42)
                }
            }
        }
        SmallSeekLine()
        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SmallDial(LineIcon.PREVIOUS, 46, main = false)
            SmallDial(LineIcon.PAUSE, 70, main = true)
            SmallDial(LineIcon.NEXT, 46, main = false)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            repeat(KEYS) { i ->
                Box(
                    Modifier.weight(1f).height(40.dp).litPanel(MaterialTheme.shapes.medium, lit = i == 0),
                    Alignment.Center,
                ) { Bar(ink, 44) }
            }
        }
    }
}

/** A word, too small to read. */
@Composable
private fun Bar(
    colour: Color,
    wide: Int,
) = Box(Modifier.size(wide.dp, 6.dp).background(colour.copy(alpha = 0.8f), MaterialTheme.shapes.extraSmall))

@Composable
private fun SmallSeekLine() {
    val palette = palette()
    val finish = LocalSkin.current.finish
    val unplayed = LocalSkin.current.grounds(palette.accent).unplayed
    Canvas(Modifier.fillMaxWidth().height(22.dp)) {
        val thick = 5.dp.toPx()
        val top = center.y - thick / 2f
        val at = size.width * PLAYED
        drawRoundRect(unplayed, Offset(0f, top), Size(size.width, thick), CornerRadius(thick / 2f))
        drawRoundRect(finish.played(palette), Offset(0f, top), Size(at, thick), CornerRadius(thick / 2f))
        with(finish) { handle(palette, Offset(at, center.y), 9.dp.toPx()) }
    }
}

@Composable
private fun SmallDial(
    icon: LineIcon,
    wide: Int,
    main: Boolean,
) {
    Box(Modifier.size(wide.dp).roundDial(main), Alignment.Center) {
        LineIconArt(icon, null, Modifier.size((wide * GLYPH).dp), tint = LocalSkin.current.finish.dialInk(palette(), main))
    }
}

internal fun AppTheme.labelRes(): Int =
    when (this) {
        AppTheme.GEODE -> R.string.theme_geode
        AppTheme.HIFI -> R.string.theme_hifi
        AppTheme.GLASS -> R.string.theme_glass
        AppTheme.VIVID -> R.string.theme_vivid
        AppTheme.LUMINOUS_BLACK -> R.string.theme_luminous_black
        AppTheme.CALM -> R.string.theme_calm
    }

private val ONE_ROW_WIDTH = 480.dp
private val PICTURE_FRAME = 4.dp
private const val COLUMNS = 3
private const val TABS = 3
private const val KEYS = 2
private const val SMALL = 0.44f
private const val GLYPH = 0.46f
private const val PLAYED = 0.4f
private const val PICTURE_SHAPE = 0.6f
