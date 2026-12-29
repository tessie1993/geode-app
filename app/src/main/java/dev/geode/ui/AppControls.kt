package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.geode.R
import dev.geode.ui.theme.GeodeGlass
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LitEdge
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.litBar
import dev.geode.ui.theme.litPanel
import dev.geode.ui.theme.litTab
import dev.geode.ui.theme.performStoneHaptic

/** The smallest a screen's name is set. */
private val HEADING_LEAST = 18.sp

/** The app's edge margin: headings, tabs and rows all start here. */
internal val ScreenMargin = 20.dp

/** The dark of anything that sits straight on the live visual: near black, a little blue. */
internal val OverVisualDark = Color(0xFF060812)

/** The fill of a round button on the visual: its white icon reads over any frame. */
internal val OverVisualFill = OverVisualDark.copy(alpha = 0.55f)

/** The shade at a visual's foot, dark enough from where its text starts that white reads over a white frame. */
internal val FootShade =
    Brush.verticalGradient(
        0f to OverVisualDark.copy(alpha = 0f),
        0.4f to OverVisualDark.copy(alpha = 0.62f),
        1f to OverVisualDark.copy(alpha = 0.86f),
    )

/** Every screen's top: its name, big, and up to three actions. [onBack], said as [backLabel], is for a page opened from another. */
@Composable
internal fun ScreenHeading(
    title: String,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    backLabel: String = stringResource(R.string.back_to_previous),
    actions: @Composable RowScope.() -> Unit = {},
) {
    Row(
        modifier
            .fillMaxWidth()
            .padding(start = if (onBack == null) ScreenMargin else 6.dp, end = 6.dp)
            .heightIn(min = HEADING_HEIGHT),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) LineIconButton(LineIcon.LEFT, backLabel, onBack)
        Text(
            title,
            Modifier.weight(1f).semantics { heading() },
            style = MaterialTheme.typography.headlineLarge,
            color = MaterialTheme.colorScheme.onBackground,
            // Beside the visual on a phone on its side the page is narrow: a long name is set smaller before it is cut.
            autoSize = TextAutoSize.StepBased(minFontSize = HEADING_LEAST, maxFontSize = MaterialTheme.typography.headlineLarge.fontSize),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        actions()
    }
}

/** An icon with a 48 dp target. */
@Composable
internal fun LineIconButton(
    icon: LineIcon,
    description: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    tint: Color = Color.Unspecified,
    iconSize: Dp = 24.dp,
    enabled: Boolean = true,
    filled: Boolean = false,
) {
    val view = LocalView.current
    IconButton(
        onClick = {
            view.performStoneHaptic(StoneHapticCue.TAP)
            onClick()
        },
        modifier = modifier,
        enabled = enabled,
    ) {
        val ink = if (tint == Color.Unspecified) LocalContentColor.current else tint
        LineIconArt(
            icon,
            description,
            Modifier.size(iconSize),
            tint = if (enabled) ink else ink.copy(alpha = GeodeGlass.DISABLED_CONTENT),
            filled = filled,
        )
    }
}

/** A round dark button straight on the visual ([OverVisualFill]). */
@Composable
internal fun OverVisualButton(
    icon: LineIcon,
    description: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    LineIconButton(
        icon,
        description,
        onClick,
        modifier.background(OverVisualFill, CircleShape),
        tint = Color.White,
        enabled = enabled,
    )
}

/** A screen's ⋮. Each of [lines] closes the menu by running its action through the `pick` it is handed. */
@Composable
internal fun ScreenMenu(lines: @Composable (pick: (() -> Unit) -> Unit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        LineIconButton(LineIcon.MORE, stringResource(R.string.action_more), { open = true })
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            lines { action ->
                open = false
                action()
            }
        }
    }
}

/** The pages of a screen, by name, the open one lit in the accent. */
@Composable
internal fun UnderlineTabs(
    titles: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val view = LocalView.current
    Row(
        modifier
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = ScreenMargin - TAB_PAD)
            .selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(TAB_GAP),
    ) {
        titles.forEachIndexed { i, title ->
            val on = i == selected
            val touch = remember { MutableInteractionSource() }
            // Where a remote or a keyboard stands: the lit mark is only the tab that is open.
            val focused by touch.collectIsFocusedAsState()
            Box(
                Modifier
                    .then(if (focused) Modifier.border(TAB_FOCUS, MaterialTheme.colorScheme.primary, TabFocusShape) else Modifier)
                    .selectable(
                        selected = on,
                        interactionSource = touch,
                        indication = null,
                        role = Role.Tab,
                    ) {
                        view.performStoneHaptic(StoneHapticCue.TAP)
                        onSelect(i)
                    }.heightIn(min = GeodeSpacing.TouchTarget)
                    .litTab(on, LitEdge.BOTTOM)
                    // Letters grown past the target keep clear of the mark under them.
                    .padding(horizontal = TAB_PAD, vertical = TAB_FOOT),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                    color = if (on) accentTextColor() else MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * One row of choices as small keys that scrolls sideways edge to edge: the chosen one is lit in the accent. A new
 * choice made elsewhere scrolls itself into view. [margin] is where the first one starts; [cellModifier] marks one
 * choice for the tour.
 */
@Composable
internal fun ChoiceStrip(
    labels: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    margin: Dp = ScreenMargin,
    cellModifier: (Int) -> Modifier = { Modifier },
) {
    val state = rememberLazyListState(initialFirstVisibleItemIndex = (selected - 1).coerceAtLeast(0))
    LaunchedEffect(selected) {
        val shown = state.layoutInfo.visibleItemsInfo
        val fits =
            shown.any { it.index == selected && it.offset >= 0 && it.offset + it.size <= state.layoutInfo.viewportEndOffset }
        if (selected >= 0 && !fits) state.animateScrollToItem((selected - 1).coerceAtLeast(0))
    }
    LazyRow(
        modifier.fillMaxWidth().selectableGroup(),
        state = state,
        contentPadding = PaddingValues(horizontal = margin),
        horizontalArrangement = Arrangement.spacedBy(CELL_GAP),
    ) {
        itemsIndexed(labels) { i, label -> ChoiceCell(label, i == selected, enabled, cellModifier(i)) { onSelect(i) } }
    }
}

/** A setting's name and its few choices as small keys, wrapping under the name when the font is large. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ChoiceRow(
    name: String,
    labels: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    FlowRow(
        modifier.fillMaxWidth().padding(horizontal = ScreenMargin),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(
            name,
            Modifier.align(Alignment.CenterVertically).padding(end = GeodeSpacing.L),
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        FlowRow(
            Modifier.selectableGroup().semantics { contentDescription = name },
            horizontalArrangement = Arrangement.spacedBy(ROW_CELL_GAP),
            verticalArrangement = Arrangement.spacedBy(ROW_CELL_GAP),
        ) {
            val tight = labels.size > ROOMY_CHOICES
            labels.forEachIndexed { i, label -> ChoiceCell(label, i == selected, enabled, tight = tight) { onSelect(i) } }
        }
    }
}

@Composable
private fun ChoiceCell(
    label: String,
    selected: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    tight: Boolean = false,
    onClick: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    val view = LocalView.current
    Box(
        modifier
            .litPanel(MaterialTheme.shapes.small, lit = selected)
            .selectable(selected = selected, enabled = enabled, role = Role.RadioButton) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            }.heightIn(min = GeodeSpacing.TouchTarget)
            .widthIn(min = if (tight) 46.dp else 56.dp)
            .padding(horizontal = if (tight) 6.dp else 15.dp),
        contentAlignment = Alignment.Center,
    ) {
        val ink = if (selected) accentTextColor() else cs.onBackground
        ProText(
            label,
            style = MaterialTheme.typography.labelLarge.copy(color = if (enabled) ink else ink.copy(alpha = GeodeGlass.DISABLED_CONTENT)),
        )
    }
}

/** A setting whose choices are too long to sit beside its name: the name, then its choices as one strip that scrolls. */
@Composable
internal fun ChoiceBand(
    name: String,
    labels: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(GeodeSpacing.XS)) {
        Text(
            name,
            Modifier.padding(horizontal = ScreenMargin),
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        ChoiceStrip(labels, selected, onSelect)
    }
}

/** A page's one main action: full width, a bar of the accent with the light on it. */
@Composable
internal fun BigButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    Button(
        onClick,
        modifier.fillMaxWidth().heightIn(min = 60.dp).litBar(MaterialTheme.shapes.medium, enabled),
        enabled = enabled,
        shape = MaterialTheme.shapes.medium,
        // The bar is drawn under the button; the ink is the ground's own, which the accent is already kept readable on.
        colors =
            ButtonDefaults.buttonColors(
                containerColor = Color.Transparent,
                contentColor = MaterialTheme.colorScheme.background,
                disabledContainerColor = Color.Transparent,
                // [litBar] dims the whole button, words and all: Material's own faint ink under that is no ink.
                disabledContentColor = MaterialTheme.colorScheme.background,
            ),
    ) {
        ProText(label, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold))
    }
}

/** A page's main action where it stands in a row, or under a few words: [BigButton]'s bar at a button's own size. */
@Composable
internal fun LitButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    Button(
        onClick,
        modifier.heightIn(min = GeodeSpacing.TouchTarget).litBar(MaterialTheme.shapes.medium, enabled),
        enabled = enabled,
        shape = MaterialTheme.shapes.medium,
        colors =
            ButtonDefaults.buttonColors(
                containerColor = Color.Transparent,
                contentColor = MaterialTheme.colorScheme.background,
                disabledContainerColor = Color.Transparent,
                disabledContentColor = MaterialTheme.colorScheme.background,
            ),
        contentPadding = PaddingValues(horizontal = GeodeSpacing.L, vertical = GeodeSpacing.S),
    ) { Text(label) }
}

/** A small raised button beside a page's main one, or for a small step inside a page. */
@Composable
internal fun PanelButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    Button(
        onClick,
        modifier.heightIn(min = GeodeSpacing.TouchTarget).litPanel(MaterialTheme.shapes.medium),
        enabled = enabled,
        shape = MaterialTheme.shapes.medium,
        colors =
            ButtonDefaults.buttonColors(
                containerColor = Color.Transparent,
                contentColor = MaterialTheme.colorScheme.onBackground,
                disabledContainerColor = Color.Transparent,
            ),
        contentPadding = PaddingValues(horizontal = GeodeSpacing.L, vertical = GeodeSpacing.S),
    ) { Text(label) }
}

/** A row that opens something: a name, its value, and a chevron. */
@Composable
internal fun OpenRow(
    name: String,
    value: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = GeodeSpacing.TouchTarget)
            .padding(start = ScreenMargin, end = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
        Text(value, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
        LineIconArt(LineIcon.RIGHT, null, Modifier.size(20.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

private val HEADING_HEIGHT = 56.dp
private val TAB_PAD = 13.dp
private val TAB_FOOT = 12.dp
private val TAB_GAP = 0.dp
private val TAB_FOCUS = 2.dp
private val TabFocusShape = RoundedCornerShape(8.dp)
private val CELL_GAP = 8.dp

private val ROW_CELL_GAP = 5.dp

/** A row of more choices than this sets them closer, so six still fit beside their name. */
private const val ROOMY_CHOICES = 4
