package dev.geode.ui

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.data.AccentChoice
import dev.geode.data.GeneralSettings
import dev.geode.ui.theme.GeodeGlass
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.Skin
import dev.geode.ui.theme.VisualAccent
import dev.geode.ui.theme.edgeFade

private const val RGB_MASK = 0xFFFFFF

/**
 * The user's own accent, shown while the accent does not follow the visual: the ready-made ones,
 * then Custom, which opens the palette maker's [ColourPicker] under the row. A swatch shows the
 * accent as the theme will draw it ([VisualAccent] lightens a colour too dark to read).
 */
@Composable
internal fun AccentColourRow(
    argb: Int?,
    onPick: (Int?) -> Unit,
) {
    val listed = AccentChoice.CHOICES.any { it.argb == argb }
    var customOpen by rememberSaveable { mutableStateOf(false) }
    val custom = customOpen || !listed
    // The colour under the finger. Only the picker and the Custom swatch follow it: the setting changes
    // on release, since a new accent redraws the whole app. It stays after the release, because the
    // setting comes back a moment later and the picker would jump to the older value.
    var dragged by remember { mutableStateOf<Int?>(null) }
    val own = dragged ?: argb.takeIf { !listed }
    val scroll = rememberLazyListState()
    Column(Modifier.animateContentSize(LocalGeodeMotion.current.defaultSpatialSpec())) {
        Text(stringResource(R.string.look_accent_colour), style = MaterialTheme.typography.labelMedium)
        LazyRow(
            Modifier.padding(top = 6.dp).edgeFade(scroll, horizontal = true).selectableGroup(),
            state = scroll,
            horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
        ) {
            items(AccentChoice.CHOICES) { choice ->
                ColourSwatch(
                    label = stringResource(choice.labelRes),
                    colour = VisualAccent.from(choice.argb?.let { Color(it) }),
                    selected = !custom && choice.argb == argb,
                    onSelect = {
                        customOpen = false
                        dragged = null
                        onPick(choice.argb)
                    },
                )
            }
            item {
                ColourSwatch(
                    label = stringResource(R.string.accent_custom),
                    // Every hue until there is a colour of the user's own to show.
                    colour = own?.let { VisualAccent.from(Color(it)) },
                    selected = custom,
                    onSelect = { customOpen = true },
                )
            }
        }
        if (customOpen) {
            Box(Modifier.padding(top = GeodeSpacing.S)) {
                ColourPicker(
                    rgb = (dragged ?: argb ?: VisualAccent.Fallback.toArgb()) and RGB_MASK,
                    onChange = { dragged = packedColour(it).toArgb() },
                    onDone = { dragged?.let(onPick) },
                )
            }
        }
        SettingsHint(stringResource(R.string.look_accent_colour_hint), Modifier.padding(top = GeodeSpacing.XS))
    }
}

/** One colour to pick, its name under it. A null [colour] draws every hue; one not [usable] shows but can't be picked. */
@Composable
internal fun ColourSwatch(
    label: String,
    colour: Color?,
    selected: Boolean,
    onSelect: () -> Unit,
    usable: Boolean = true,
) {
    val cs = MaterialTheme.colorScheme
    val shape = MaterialTheme.shapes.medium
    val fill = if (colour != null) SolidColor(colour) else Brush.sweepGradient(HUES)
    Column(
        Modifier
            .minimumInteractiveComponentSize()
            .graphicsLayer { alpha = if (usable) 1f else GeodeGlass.DISABLED_CONTENT }
            .selectable(selected = selected, enabled = usable, role = Role.RadioButton, onClick = onSelect)
            .padding(2.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(
            Modifier
                .size(SWATCH_SIZE)
                .clip(shape)
                .background(fill)
                .border(if (selected) 2.dp else 1.dp, if (selected) cs.onSurface else cs.outline, shape),
            contentAlignment = Alignment.Center,
        ) {
            if (selected) {
                CrystalGem(if (colour == null || colour.luminance() > 0.55f) Color.Black else Color.White, size = 8.dp)
            }
        }
        Text(
            label,
            style = MaterialTheme.typography.labelSmall,
            color = if (selected) accentTextColor() else cs.onSurfaceVariant,
            // One line under a small swatch: at a large font scale the name ends in … instead of being cut (#558).
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

private val SWATCH_SIZE = 36.dp

/** Red round to red, as a hue wheel. */
private val HUES = listOf(Color.Red, Color.Yellow, Color.Green, Color.Cyan, Color.Blue, Color.Magenta, Color.Red)

/**
 * The colour the accent is made from: the theme's own where it has one, else the visual's while the accent follows it,
 * else the user's. Null is light blue.
 */
internal fun accentSourceFor(
    general: GeneralSettings,
    visual: Color?,
): Color? =
    Skin.of(general.theme).accent
        ?: if (general.accentFollowsVisual) visual else general.accentColorArgb?.let { Color(it) }
