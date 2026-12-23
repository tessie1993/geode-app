package dev.geode.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collapse
import androidx.compose.ui.semantics.expand
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.data.Preset
import dev.geode.ui.pro.ProBadge
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt

/**
 * The top of Studio › Render: the style the video will show, and play for hearing what goes with it. On a wide screen
 * the picture stands at a size it is sharp at, over a soft copy of itself, instead of being stretched from side to side.
 */
@Composable
internal fun RenderPreview(
    sceneId: String,
    playing: Boolean,
    canPlay: Boolean,
    onPlayPause: () -> Unit,
    modifier: Modifier = Modifier,
) {
    BoxWithConstraints(modifier.fillMaxWidth().height(PREVIEW_HEIGHT).clipToBounds(), contentAlignment = Alignment.Center) {
        val wide = maxWidth > PREVIEW_STRETCH_MAX
        StylePicture(sceneId, Modifier.fillMaxSize().then(if (wide) Modifier.blur(PREVIEW_BLUR) else Modifier))
        if (wide) {
            Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background.copy(alpha = PREVIEW_DIM)))
            StylePicture(sceneId, Modifier.fillMaxHeight().aspectRatio(1f))
        }
        if (canPlay) {
            LineIconButton(
                if (playing) LineIcon.PAUSE else LineIcon.PLAY,
                stringResource(if (playing) R.string.action_pause else R.string.action_play),
                onPlayPause,
                Modifier.size(PREVIEW_BUTTON).background(OverVisualFill, CircleShape),
                tint = Color.White,
                iconSize = 30.dp,
            )
        }
    }
}

/** What the render covers over the look it wears; a tap opens both choices ([RenderSourceSheet]). */
@Composable
internal fun RenderSourceRow(
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClickLabel = stringResource(R.string.render_change_source), onClick = onClick)
            .heightIn(min = SOURCE_ROW)
            .padding(start = ScreenMargin, end = GeodeSpacing.M),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                subtitle,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        LineIconArt(LineIcon.RIGHT, null, Modifier.size(24.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/**
 * The two questions behind [RenderSourceRow]. First what to render: the song playing, the queue, a playlist or chosen
 * tracks; the last three are Pro batches, and the two that need a choice open their picker. Then the look: the current
 * one or a preset. Picking a look leaves the sheet open, so both can be set in one visit.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RenderSourceSheet(
    scope: RenderScope,
    batchLocked: Boolean,
    presets: List<Preset>,
    lookName: String?,
    onScope: (RenderScope) -> Unit,
    onLook: (String?) -> Unit,
    onDismiss: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        LazyColumn(Modifier.navigationBarsPadding()) {
            item { SheetHeading(R.string.render_group_source) }
            items(RenderScope.entries) { option ->
                PickLine(
                    when (option) {
                        RenderScope.PLAYLIST -> stringResource(R.string.render_scope_pick_playlist)
                        RenderScope.CHOSEN_TRACKS -> stringResource(R.string.render_scope_pick_tracks)
                        else -> renderScopeLabel(option)
                    },
                    picked = option == scope,
                    pro = option.isBatch && batchLocked,
                ) { onScope(option) }
            }
            item { SheetHeading(R.string.render_group_look) }
            item { PickLine(stringResource(R.string.render_look_current), picked = lookName == null) { onLook(null) } }
            items(presets, key = { it.name }) { preset ->
                PickLine(presetLineLabel(preset.name, preset.sceneId), picked = preset.name == lookName) { onLook(preset.name) }
            }
        }
    }
}

@Composable
private fun SheetHeading(
    @StringRes title: Int,
) {
    Text(
        stringResource(title),
        Modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.S).semantics { heading() },
        style = MaterialTheme.typography.titleLarge,
    )
}

/** One choice of a list, checked in the accent while it stands. */
@Composable
private fun PickLine(
    label: String,
    picked: Boolean,
    pro: Boolean = false,
    onClick: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .selectable(selected = picked, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = GeodeSpacing.TouchTarget)
            .padding(horizontal = ScreenMargin),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            label,
            Modifier.weight(1f),
            style = MaterialTheme.typography.bodyLarge,
            color = if (picked) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (pro) ProBadge()
        if (picked) LineIconArt(LineIcon.CHECK, null, Modifier.size(22.dp), tint = MaterialTheme.colorScheme.primary)
    }
}

/** A row that folds what is needed now and then under it; [value] says what it holds while it is shut. */
@Composable
internal fun FoldRow(
    name: String,
    value: String,
    open: Boolean,
    onToggle: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onToggle)
            .semantics {
                val toggle = {
                    onToggle()
                    true
                }
                if (open) collapse(action = toggle) else expand(action = toggle)
            }.heightIn(min = GeodeSpacing.TouchTarget)
            .padding(start = ScreenMargin, end = GeodeSpacing.M),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (open) {
            Spacer(Modifier.weight(1f))
        } else {
            Text(
                value,
                Modifier.weight(1f).padding(start = GeodeSpacing.L),
                textAlign = TextAlign.End,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        LineIconArt(
            LineIcon.DOWN,
            null,
            Modifier.padding(start = GeodeSpacing.S).size(24.dp).rotate(if (open) 180f else 0f),
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

private val PREVIEW_HEIGHT = 220.dp

/** The widest a style's picture (288 px a side) is stretched: a phone held upright. */
private val PREVIEW_STRETCH_MAX = 480.dp
private val PREVIEW_BLUR = 24.dp
private const val PREVIEW_DIM = 0.45f
private val PREVIEW_BUTTON = 64.dp
private val SOURCE_ROW = 72.dp
