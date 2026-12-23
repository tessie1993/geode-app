package dev.geode.ui

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.model.GestureTip
import dev.geode.model.TourSpot
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.tour.LocalTourNudge
import dev.geode.ui.tour.tourTarget

/**
 * Customize as a row of categories over the controls of the one picked (owner, 2026-11-12).
 *
 * WHY a strip: the list-then-page drill-down (issue #333) cost a tap and a back for every change of
 * category; one scrolling row makes it one tap. A category is not a back step: back from Customize leaves it.
 *
 * WHY the Basics are open and have no header: they are the few controls a listener reaches for first, and free, so
 * a tab opens on something to move, not on a list of names. Under them the caller's [actions] for the tab, then its
 * other groups, folded: each says what is inside, and what the user opens stays open ([openGroups], kept by the
 * caller in `CustomizeGroupsStore`), several at once. TalkBack can collapse them all from any group's header; for
 * everyone else that is in Looks' menu. The caller's [footer] ends the list.
 *
 * Stateless: the caller owns which category is [selected] and which groups are open, and [sectionContent]
 * draws a section's controls, so the panel and the Compose test share this exact browser.
 */
@Composable
internal fun CustomizeBrowser(
    categories: List<CustomizeCategory>,
    selected: CustomizeCategory,
    onSelect: (CustomizeCategory) -> Unit,
    sectionsOf: (CustomizeCategory) -> List<CustomizeSection>,
    openGroups: Set<String>,
    onToggleGroup: (CustomizeSection) -> Unit,
    onCollapseAll: (CustomizeCategory) -> Unit,
    sectionLocked: (CustomizeSection) -> Boolean,
    modifier: Modifier = Modifier,
    actions: @Composable (CustomizeCategory) -> Unit = {},
    footer: @Composable (CustomizeCategory) -> Unit = {},
    sectionContent: @Composable (CustomizeSection) -> Unit,
) {
    val nudge = LocalTourNudge.current
    val (basics, folds) = remember(selected, sectionsOf) { sectionsOf(selected).partition { it.basics } }
    val anyOpen = folds.any { it.path in openGroups }
    Column(modifier) {
        ChoiceStrip(
            labels = categories.map { it.title },
            selected = categories.indexOf(selected),
            onSelect = { at ->
                val category = categories[at]
                // The knobs are also one swipe down on the visual, which nothing on screen says.
                if (category == CustomizeCategory.QUICK_KNOBS) nudge(GestureTip.SWIPE_DOWN_KNOBS)
                onSelect(category)
            },
            modifier = Modifier.padding(top = GeodeSpacing.S).tourTarget(TourSpot.CUSTOMIZE_LIST),
            cellModifier = { at ->
                if (categories[at] == CustomizeCategory.QUICK_KNOBS) Modifier.tourTarget(TourSpot.CUSTOMIZE_KNOBS) else Modifier
            },
        )
        // One scroll per tab, so a new tab starts at its top.
        key(selected) {
            LazyColumn(
                state = rememberLazyListState(),
                modifier = Modifier.weight(1f).fillMaxWidth(),
                contentPadding =
                    PaddingValues(start = ScreenMargin, end = ScreenMargin, top = GeodeSpacing.S, bottom = GeodeSpacing.XL),
            ) {
                items(basics, key = { it.path }) { section -> Column(Modifier.fillMaxWidth()) { sectionContent(section) } }
                item(key = "actions") { actions(selected) }
                items(folds, key = { it.path }) { section ->
                    GroupBlock(
                        section = section,
                        expanded = section.path in openGroups,
                        locked = sectionLocked(section),
                        onToggle = { onToggleGroup(section) },
                        onCollapseAll = { onCollapseAll(selected) }.takeIf { anyOpen },
                        content = { sectionContent(section) },
                    )
                }
                item(key = "footer") { footer(selected) }
            }
        }
    }
}

private const val QUARTER_TURN = 90f

/**
 * A group that drops open downwards under a hairline: ▸ its name (♛ when Pro and locked) and the line that says what
 * is inside, its controls under them when open. TalkBack reads the header as a heading with its state, and offers
 * Collapse all on it while any group in the tab is open.
 */
@Composable
private fun GroupBlock(
    section: CustomizeSection,
    expanded: Boolean,
    locked: Boolean,
    onToggle: () -> Unit,
    onCollapseAll: (() -> Unit)?,
    content: @Composable () -> Unit,
) {
    val motion = LocalGeodeMotion.current
    val toggleLabel = stringResource(if (expanded) R.string.customize_card_collapse else R.string.customize_card_expand)
    val openState = stringResource(if (expanded) R.string.customize_card_expanded else R.string.customize_card_collapsed)
    val collapseAllLabel = stringResource(R.string.customize_collapse_all)
    Column(Modifier.fillMaxWidth().animateContentSize(motion.defaultSpatialSpec())) {
        HorizontalDivider()
        Row(
            Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClickLabel = toggleLabel, onClick = onToggle)
                .heightIn(min = GeodeSpacing.TouchTarget)
                .padding(vertical = GeodeSpacing.S)
                .semantics(mergeDescendants = true) {
                    heading()
                    stateDescription = openState
                    if (onCollapseAll != null) {
                        customActions = listOf(CustomAccessibilityAction(collapseAllLabel) { true.also { onCollapseAll() } })
                    }
                },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            LineIconArt(
                LineIcon.DOWN,
                contentDescription = null,
                modifier = Modifier.size(20.dp).rotate(if (expanded) 0f else -QUARTER_TURN),
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            GroupWords(section.title, section.what, locked, Modifier.weight(1f).padding(start = GeodeSpacing.S))
        }
        if (expanded) Column(Modifier.fillMaxWidth().padding(bottom = GeodeSpacing.S)) { content() }
    }
}

/** A group's name, its crown while Pro's, and the small line under it that says what is inside. */
@Composable
internal fun GroupWords(
    title: String,
    what: String,
    locked: Boolean,
    modifier: Modifier = Modifier,
) {
    Column(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, Modifier.weight(1f, fill = false), style = MaterialTheme.typography.titleSmall)
            if (locked) ProCrown()
        }
        if (what.isNotEmpty()) {
            Text(what, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
