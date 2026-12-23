@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collapse
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.expand
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.model.PresetEntry
import dev.geode.model.PresetSections
import dev.geode.model.PresetStyleGroup
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.performStoneHaptic

/** Which presets are lit or marked, and what a tap and the menu do, for every piece of the page. */
internal class PresetPicks(
    /** The one on the stage. */
    val applied: String?,
    /** Those in the visual playlist. */
    val queued: Set<String>,
    val onTap: (String) -> Unit,
    val onMenu: (String) -> Unit,
)

/** The parts of the page round its presets, which depend on the filter. */
internal class PresetSectionTexts(
    /** Over the presets of the style on screen. */
    val forStyle: String,
    /** Said in their place when there are none; null where the page is not about that style. */
    val noneForStyle: String?,
    /** Whether the user's own presets need a heading, which they do beside other sections. */
    val mineHeading: Boolean,
)

/**
 * The sections of one filter, one lazy grid: the names made for the style on screen, the user's own presets as
 * pictures, then a picture for each other style. A style opens in place, its names under the row its tile is in
 * ([openStyle]); when they would land below the fold the tile's row scrolls to the top.
 */
@Composable
internal fun PresetSectionsGrid(
    sections: PresetSections,
    texts: PresetSectionTexts,
    openStyle: String?,
    onOpenStyle: (String?) -> Unit,
    picks: PresetPicks,
    modifier: Modifier = Modifier,
    grid: LazyGridState = rememberLazyGridState(),
) {
    var opened by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(opened) {
        val id = opened ?: return@LaunchedEffect
        // One frame for the names to be laid out, if they are on screen at all.
        withFrameNanos { }
        grid.showOpenNames(id)
        opened = null
    }
    BoxWithConstraints(modifier.fillMaxSize()) {
        // Fixed, not adaptive: the open style's names go in after its row, so the row's length has to be known.
        // A large font takes wider tiles, or a name beside its button would break inside a word.
        val tile = if (LocalDensity.current.fontScale > LARGE_FONT) TILE_MIN * LARGE_FONT else TILE_MIN
        val columns = ((maxWidth - ScreenMargin * 2 + TILE_GAP) / (tile + TILE_GAP)).toInt().coerceAtLeast(1)
        val headed = sections.forStyle.isNotEmpty() || texts.noneForStyle != null
        LazyVerticalGrid(
            columns = GridCells.Fixed(columns),
            state = grid,
            // The bottom clears the docked mini player's progress line under the page.
            contentPadding =
                PaddingValues(
                    start = ScreenMargin,
                    top = if (headed) 0.dp else GeodeSpacing.S,
                    end = ScreenMargin,
                    bottom = GeodeSpacing.L,
                ),
            verticalArrangement = Arrangement.spacedBy(TILE_GAP),
            horizontalArrangement = Arrangement.spacedBy(TILE_GAP),
            modifier = Modifier.fillMaxSize(),
        ) {
            styleNames(sections.forStyle, texts, picks)
            if (sections.mine.isNotEmpty()) {
                if (texts.mineHeading) wide("heading:mine", "heading") { SectionHeading(stringResource(R.string.presets_filter_mine)) }
                items(sections.mine, key = { "mine:${it.name}" }, contentType = { "preset" }) { PresetTile(it, picks) }
            }
            if (sections.styles.isNotEmpty()) {
                wide("heading:styles", "heading") { SectionHeading(stringResource(R.string.presets_other_styles)) }
                styleTiles(sections.styles, columns, openStyle, picks) { id ->
                    onOpenStyle(id)
                    opened = id
                }
            }
        }
    }
}

/** Scrolls the row of style [id]'s tile to the top unless its names already show whole. */
private suspend fun LazyGridState.showOpenNames(id: String) {
    val shown = layoutInfo.visibleItemsInfo
    val names = shown.firstOrNull { it.key == OPEN_NAMES }
    if (names != null && names.offset.y + names.size.height <= layoutInfo.viewportEndOffset) return
    shown.firstOrNull { it.key == styleKey(id) }?.let { animateScrollToItem(it.index) }
}

private fun LazyGridScope.wide(
    key: String,
    type: String,
    content: @Composable () -> Unit,
) = item(key = key, span = { GridItemSpan(maxLineSpan) }, contentType = type) { content() }

private fun LazyGridScope.styleNames(
    entries: List<PresetEntry>,
    texts: PresetSectionTexts,
    picks: PresetPicks,
) {
    if (entries.isNotEmpty()) {
        wide("heading:style", "heading") { SectionHeading(texts.forStyle) }
        // Keyed by the style, so its fold is its own.
        wide("names:${entries.first().sceneId}", "names") { PresetNames(entries, picks, folds = true) }
    } else if (texts.noneForStyle != null) {
        wide("none", "note") {
            Text(
                texts.noneForStyle,
                Modifier.padding(vertical = GeodeSpacing.M),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

private fun LazyGridScope.styleTiles(
    styles: List<PresetStyleGroup>,
    columns: Int,
    openStyle: String?,
    picks: PresetPicks,
    onOpen: (String?) -> Unit,
) {
    val at = styles.indexOfFirst { it.sceneId == openStyle }
    val rowEnd = if (at < 0) styles.size else minOf((at / columns + 1) * columns, styles.size)
    val tiles = { some: List<PresetStyleGroup> ->
        items(some, key = { styleKey(it.sceneId) }, contentType = { "style" }) { group ->
            val open = group.sceneId == openStyle
            PresetStyleTile(group, open, onToggle = { onOpen(group.sceneId.takeUnless { open }) })
        }
    }
    tiles(styles.subList(0, rowEnd))
    if (at >= 0) {
        wide(OPEN_NAMES, "names") { PresetNames(styles[at].presets, picks, folds = false) }
        tiles(styles.subList(rowEnd, styles.size))
    }
}

@Composable
private fun SectionHeading(text: String) {
    Text(
        text,
        Modifier.padding(top = GeodeSpacing.L, bottom = GeodeSpacing.S).semantics { heading() },
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.onBackground,
    )
}

/**
 * A style's presets by name, wrapping. A long list [folds] behind "3 more", so the user's own presets under it are
 * not pushed off the page; it is unfolded while the preset on the stage would be in the fold.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PresetNames(
    entries: List<PresetEntry>,
    picks: PresetPicks,
    folds: Boolean,
) {
    val hidesApplied = folds && entries.size > NAMES_MAX && entries.indexOfFirst { it.name == picks.applied } >= NAMES_FOLDED
    var unfolded by rememberSaveable { mutableStateOf(hidesApplied) }
    LaunchedEffect(hidesApplied) { if (hidesApplied) unfolded = true }
    val shown = if (!folds || unfolded || entries.size <= NAMES_MAX) entries else entries.take(NAMES_FOLDED)
    FlowRow(
        Modifier.fillMaxWidth().padding(vertical = GeodeSpacing.XS),
        horizontalArrangement = Arrangement.spacedBy(NAME_GAP),
        verticalArrangement = Arrangement.spacedBy(NAME_GAP),
    ) {
        shown.forEach { PresetNameCell(it, picks) }
        if (shown.size < entries.size) {
            val hidden = entries.size - shown.size
            Box(
                Modifier
                    .clickable(role = Role.Button) { unfolded = true }
                    .heightIn(min = GeodeSpacing.TouchTarget)
                    .padding(horizontal = NAME_PAD),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    pluralStringResource(R.plurals.presets_more, hidden, hidden),
                    style = MaterialTheme.typography.labelLarge,
                    color = accentTextColor(),
                )
            }
        }
    }
}

/**
 * One preset by its name alone, for where its style is already said: filled in the text colour while it is on the
 * stage, as a chosen cell is everywhere, with a ♛ when its style is Pro and a mark when it is in the visual playlist.
 */
@Composable
internal fun PresetNameCell(
    entry: PresetEntry,
    picks: PresetPicks,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val applied = entry.name == picks.applied
    val ink = if (applied) cs.background else cs.onBackground
    Row(
        modifier
            .background(if (applied) cs.onBackground else cs.surfaceContainer)
            .presetControl(entry.name, picks)
            .heightIn(min = GeodeSpacing.TouchTarget)
            .padding(horizontal = NAME_PAD, vertical = GeodeSpacing.XS),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            remember(entry.name) { presetLabel(entry.name) },
            Modifier.weight(1f, fill = false),
            ink,
            style = MaterialTheme.typography.labelLarge,
        )
        // The app's one ♛ (shared with Styles and Customize), so Pro reads the same on every page.
        if (entry.locked) ProCrown()
        if (entry.name in picks.queued) QueuedMark(ink, Modifier.padding(start = GeodeSpacing.XS))
    }
}

/** One of the user's own presets: its style's picture, its name and style, and a button for what else it offers. */
@Composable
internal fun PresetTile(
    entry: PresetEntry,
    picks: PresetPicks,
    modifier: Modifier = Modifier,
) {
    PictureTile(
        TileFace(
            styleId = entry.sceneId,
            title = remember(entry.name) { presetLabel(entry.name) },
            detail = remember(entry.sceneId) { sceneDisplayLabel(entry.sceneId) },
            chosen = entry.name == picks.applied,
            locked = entry.locked,
        ),
        modifier.presetControl(entry.name, picks),
    ) {
        if (entry.name in picks.queued) QueuedMark(Color.White, Modifier.padding(bottom = 15.dp))
        LineIconButton(LineIcon.MORE, stringResource(R.string.presets_actions), { picks.onMenu(entry.name) }, tint = Color.White)
    }
}

/** Another style and how many presets it has; it opens in place. */
@Composable
private fun PresetStyleTile(
    group: PresetStyleGroup,
    open: Boolean,
    onToggle: () -> Unit,
) {
    val count = group.presets.size
    PictureTile(
        TileFace(
            styleId = group.sceneId,
            title = remember(group.sceneId) { sceneDisplayLabel(group.sceneId) },
            detail = pluralStringResource(R.plurals.presets_count, count, count),
            locked = group.locked,
        ),
        Modifier.clickable(role = Role.Button, onClick = onToggle).semantics {
            if (open) {
                collapse {
                    onToggle()
                    true
                }
            } else {
                expand {
                    onToggle()
                    true
                }
            }
        },
    ) {
        LineIconArt(
            LineIcon.DOWN,
            null,
            Modifier.padding(end = 10.dp, bottom = GeodeSpacing.S).size(20.dp).graphicsLayer { rotationZ = if (open) 180f else 0f },
            tint = Color.White,
        )
    }
}

/** A tap applies, a hold or TalkBack's "Preset actions" opens the sheet, and the marks are read as its state. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun Modifier.presetControl(
    name: String,
    picks: PresetPicks,
): Modifier {
    val view = LocalView.current
    val actionsLabel = stringResource(R.string.presets_actions)
    val applied = stringResource(R.string.presets_state_applied).takeIf { name == picks.applied }
    val queued = stringResource(R.string.presets_state_in_playlist).takeIf { name in picks.queued }
    val state = listOfNotNull(applied, queued).joinToString()
    return combinedClickable(
        role = Role.Button,
        onClick = { picks.onTap(name) },
        onClickLabel = stringResource(R.string.presets_apply),
        onLongClick = {
            view.performStoneHaptic(StoneHapticCue.CONFIRM)
            picks.onMenu(name)
        },
        onLongClickLabel = actionsLabel,
    ).semantics {
        if (state.isNotEmpty()) stateDescription = state
        customActions =
            listOf(
                CustomAccessibilityAction(actionsLabel) {
                    picks.onMenu(name)
                    true
                },
            )
    }
}

/** In the visual playlist; the control's state says it in words. */
@Composable
private fun QueuedMark(
    tint: Color,
    modifier: Modifier = Modifier,
) = LineIconArt(LineIcon.QUEUE, null, modifier.size(18.dp), tint = tint)

private fun styleKey(id: String) = "style:$id"

private const val LARGE_FONT = 1.5f
private const val OPEN_NAMES = "names:open"

/** A list longer than this folds down to [NAMES_FOLDED]: a fold that hides one name would only cost a tap. */
private const val NAMES_MAX = 10
private const val NAMES_FOLDED = 9
private val NAME_GAP = 6.dp
private val NAME_PAD = 15.dp
