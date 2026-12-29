package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.model.TabLabels
import dev.geode.model.TourSpot
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.LocalTextScale
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.litTab
import dev.geode.ui.theme.performStoneHaptic
import dev.geode.ui.tour.tourTarget

/**
 * What is playing, on every screen but the Player: a thin line along the top as the song's progress, the art to the
 * edge, the title over the visual's name, play and next. A tap anywhere else, or a swipe up, opens the Player. The
 * buttons are the only way to skip, so a sideways brush never changes the song. [onPrevious] adds a previous button
 * (Settings › Preferences; off by default, so the title keeps its room).
 */
@Composable
internal fun MiniPlayer(
    title: String?,
    subtitle: String?,
    artworkUri: String?,
    isPlaying: Boolean,
    positionMs: () -> Long,
    durationMs: Long,
    onOpenPlayer: () -> Unit,
    onPlayPause: () -> Unit,
    onNext: () -> Unit,
    modifier: Modifier = Modifier,
    onPrevious: (() -> Unit)? = null,
    /** Another app's artwork while it is the source, in place of [artworkUri]'s. */
    artwork: ImageBitmap? = null,
) {
    val cs = MaterialTheme.colorScheme
    val accent = cs.primary
    val skin = LocalSkin.current
    val unplayed = remember(accent, skin) { skin.grounds(accent).unplayed }
    val view = LocalView.current
    val open by rememberUpdatedState(onOpenPlayer)
    Column(
        modifier
            .fillMaxWidth()
            .background(Brush.verticalGradient(listOf(cs.surfaceContainerHighest, cs.surfaceContainerLow)))
            .pointerInput(Unit) {
                var dy = 0f
                detectVerticalDragGestures(
                    onDragStart = { dy = 0f },
                    onDragEnd = {
                        if (dy < -SWIPE.toPx()) {
                            view.performStoneHaptic(StoneHapticCue.CONFIRM)
                            open()
                        }
                    },
                ) { _, delta -> dy += delta }
            }.clickable(role = Role.Button, onClickLabel = stringResource(R.string.mini_player_open)) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onOpenPlayer()
            },
    ) {
        // A layer of its own: a tick redraws this line, not the whole window.
        Spacer(
            Modifier.fillMaxWidth().height(LINE).graphicsLayer().drawBehind {
                drawRect(unplayed)
                drawRect(accent, size = size.copy(width = size.width * playedShare(positionMs(), durationMs)))
            },
        )
        Row(Modifier.fillMaxWidth().heightIn(min = ROW), verticalAlignment = Alignment.CenterVertically) {
            TrackArtwork(artworkUri, Modifier.size(ROW), corner = 0.dp, decodeSize = ROW, image = artwork)
            Column(Modifier.weight(1f).padding(horizontal = GeodeSpacing.M)) {
                Text(
                    title ?: stringResource(R.string.mini_player_idle),
                    style = MaterialTheme.typography.titleSmall,
                    color = cs.onBackground,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                if (!subtitle.isNullOrBlank()) {
                    Text(
                        subtitle,
                        style = MaterialTheme.typography.bodySmall,
                        color = cs.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            if (onPrevious != null) {
                LineIconButton(LineIcon.PREVIOUS, stringResource(R.string.action_previous), onPrevious)
            }
            LineIconButton(
                if (isPlaying) LineIcon.PAUSE else LineIcon.PLAY,
                stringResource(if (isPlaying) R.string.action_pause else R.string.action_play),
                onPlayPause,
                iconSize = 28.dp,
            )
            LineIconButton(
                LineIcon.NEXT,
                stringResource(R.string.action_next),
                onNext,
                Modifier.padding(start = GeodeSpacing.S, end = GeodeSpacing.S),
            )
        }
    }
}

/** One tab of the bar and the wide shell's rail: its label and its icon. */
internal data class ShellTab(
    val label: String,
    val icon: LineIcon,
    /** The tour's name for this tab, where it points at it. */
    val tour: TourSpot? = null,
)

/**
 * The tab bar, flat along the bottom of the window: an icon over its name, the open one in the accent. [selected] is
 * -1 on the Player and in Settings, which are not tabs. [labels] is the user's choice (Settings › Look › Layout): on
 * Auto every name shows while there is room, and only the open tab's when there is not ([compactTabLabels]). A tab
 * drawn without its name says it to TalkBack through the icon.
 */
@Composable
internal fun TabBar(
    tabs: List<ShellTab>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    labels: TabLabels = TabLabels.AUTO,
) {
    val compact = compactTabLabels()
    val line = MaterialTheme.colorScheme.outlineVariant
    Row(
        modifier
            .fillMaxWidth()
            .drawBehind { drawRect(line, Offset.Zero, Size(size.width, 1.dp.toPx())) }
            .padding(horizontal = GeodeSpacing.M)
            .selectableGroup(),
    ) {
        tabs.forEachIndexed { i, tab ->
            val on = i == selected
            ShellTabItem(tab, on, labels.shows(on, roomIsShort = compact), { onSelect(i) }, Modifier.weight(1f))
        }
    }
}

/** A tab in the bar or the rail: a whole-width target, its icon over its name. */
@Composable
internal fun ShellTabItem(
    tab: ShellTab,
    selected: Boolean,
    showLabel: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val view = LocalView.current
    val ink = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        modifier
            .then(tab.tour?.let { Modifier.tourTarget(it) } ?: Modifier)
            .selectable(
                selected = selected,
                interactionSource = remember { MutableInteractionSource() },
                indication = ripple(bounded = false, radius = 36.dp),
                role = Role.Tab,
            ) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            }.semantics(mergeDescendants = true) { if (!showLabel) contentDescription = tab.label }
            .litTab(selected)
            .heightIn(min = TAB_HEIGHT)
            .padding(vertical = 5.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        LineIconArt(tab.icon, null, Modifier.size(26.dp), tint = ink)
        if (showLabel) {
            Text(
                tab.label,
                style = MaterialTheme.typography.labelSmall,
                color = ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/**
 * Whether the tab bar is short of room for every label: a window under [COMPACT_TAB_WIDTH] wide, or a font scale
 * (Android's times the app's text size) of [COMPACT_TAB_FONT_SCALE] or more.
 *
 * WHY `derivedStateOf`: `LocalWindowInfo.containerSize` is snapshot state that changes on every pixel of a window
 * resize (a freeform window dragged, a foldable mid-unfold), and the bar only cares which side of the line the width
 * is on. The density is a key, not a read inside, because a font-scale change hands down a new `Density` object.
 */
@Composable
private fun compactTabLabels(): Boolean {
    val windowInfo = LocalWindowInfo.current
    val density = LocalDensity.current
    val textScale = LocalTextScale.current
    val compact by remember(windowInfo, density, textScale) {
        derivedStateOf {
            with(density) { windowInfo.containerSize.width.toDp() } < COMPACT_TAB_WIDTH ||
                density.fontScale * textScale >= COMPACT_TAB_FONT_SCALE
        }
    }
    return compact
}

/** How far a swipe up travels to open the Player: a full touch target, so the brush of a tap never does. */
private val SWIPE = 48.dp
private val LINE = 3.dp
private val ROW = 64.dp
private val TAB_HEIGHT = 56.dp
private const val COMPACT_TAB_FONT_SCALE = 1.6f
private val COMPACT_TAB_WIDTH = 320.dp
