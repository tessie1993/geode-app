package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.key
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.geode.R
import dev.geode.data.Lyrics
import dev.geode.model.QueueTrack
import dev.geode.model.QueueUiState
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.merge
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState

/** A clock that reads the position itself, so a tick recomposes this Text and nothing around it. */
@Composable
fun PositionClock(
    positionMs: () -> Long,
    modifier: Modifier = Modifier,
    style: TextStyle = MaterialTheme.typography.labelSmall,
    format: (Long) -> String = ::formatClock,
) {
    // The position ticks twice a second; the text changes once.
    val text by remember(positionMs, format) { derivedStateOf { format(positionMs()) } }
    Text(text, modifier, style = style)
}

@Composable
fun LyricsPanel(
    lyrics: Lyrics?,
    positionMs: () -> Long,
    onSeek: (Long) -> Unit,
    modifier: Modifier = Modifier,
) {
    if (lyrics == null) {
        Column(
            modifier.padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                stringResource(R.string.lyrics_none),
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                stringResource(R.string.lyrics_none_explainer),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        return
    }
    // Recomposes when the sung line changes, not on every position tick.
    val current by remember(lyrics) { derivedStateOf { lyrics.indexAt(positionMs()) } }
    val listState = rememberLazyListState()
    val follows = rememberFollowsPlayback(listState)
    LaunchedEffect(current, follows.value) {
        if (follows.value && current >= 0) {
            listState.animateScrollToItem(current.coerceAtLeast(0), scrollOffset = -SCROLL_LEAD_PX)
        }
    }
    LazyColumn(
        modifier,
        state = listState,
        contentPadding =
            androidx.compose.foundation.layout
                .PaddingValues(horizontal = 24.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        itemsIndexed(lyrics.lines) { index, line ->
            val active = index == current
            Text(
                line.text,
                Modifier
                    .fillMaxWidth()
                    .then(
                        if (lyrics.synced) {
                            Modifier.clickable {
                                follows.value = true
                                onSeek(line.timeMs)
                            }
                        } else {
                            Modifier
                        },
                    ),
                style =
                    if (active) {
                        MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold)
                    } else {
                        MaterialTheme.typography.bodyMedium
                    },
                color =
                    when {
                        active -> accentTextColor()
                        !lyrics.synced -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.85f)
                        // 0.55, not lower: sung lines are still text someone may want to read back,
                        // and 0.35 measured 2.6:1 on black.
                        index < current -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.55f)
                        else -> MaterialTheme.colorScheme.onSurface.copy(alpha = 0.65f)
                    },
            )
        }
        item {
            Text(
                stringResource(
                    if (lyrics.synced) R.string.lyrics_source_timed else R.string.lyrics_source_untimed,
                    lyrics.source,
                ),
                Modifier.padding(top = 16.dp),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

private const val SCROLL_LEAD_PX = 160

private const val FOLLOW_RESUME_DELAY_MS = 5_000L

@Composable
private fun rememberFollowsPlayback(
    listState: LazyListState,
    // The list's rows being dragged: it must not scroll away from one, nor from where it was just dropped.
    rowDrags: InteractionSource = listState.interactionSource,
): MutableState<Boolean> {
    val follows = remember { mutableStateOf(true) }
    LaunchedEffect(listState, rowDrags) {
        merge(listState.interactionSource.interactions, rowDrags.interactions).collectLatest { interaction ->
            if (interaction is DragInteraction.Start) {
                follows.value = false
            } else {
                delay(FOLLOW_RESUME_DELAY_MS)
                follows.value = true
            }
        }
    }
    return follows
}

@Composable
fun QueuePanel(
    queue: QueueUiState,
    favourites: Set<String>,
    onPlayIndex: (Int) -> Unit,
    onMove: (from: Int, to: Int) -> Unit,
    onRemove: (Int) -> Unit,
    modifier: Modifier = Modifier,
    viewModel: LibraryViewModel = geodeViewModel(),
) {
    if (queue.tracks.isEmpty()) {
        Text(
            stringResource(R.string.queue_empty_explainer),
            modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.M),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        return
    }
    val library by viewModel.library.collectAsStateWithLifecycle()
    var saving by rememberSaveable { mutableStateOf(false) }
    Column(modifier) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = ScreenMargin, vertical = GeodeSpacing.XS),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                pluralStringResource(R.plurals.track_count, queue.tracks.size, queue.tracks.size),
                Modifier.weight(1f),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            PanelButton(stringResource(R.string.queue_save_as_playlist), onClick = { saving = true })
        }
        QueueRows(queue, favourites, onPlayIndex, onMove, onRemove, Modifier.weight(1f).fillMaxWidth())
    }
    if (saving) {
        PlaylistNameDialog(
            title = stringResource(R.string.queue_save_dialog_title),
            confirmLabel = stringResource(R.string.action_save),
            taken = library.playlists.map { it.name }.toSet(),
            onName = { name -> viewModel.createMusicPlaylist(name, queue.tracks.map { it.uri }) },
            onDismiss = { saving = false },
        )
    }
}

/**
 * Up next's rows. A row is dragged by its handle, and the queue is moved once, where it is dropped ([QueueDrag]). Without a
 * finger to drag it moves one place at a time: by the row's TalkBack actions, the menu a tap on the handle opens, or a
 * TV's two buttons.
 */
@Composable
internal fun QueueRows(
    queue: QueueUiState,
    favourites: Set<String>,
    onPlayIndex: (Int) -> Unit,
    onMove: (from: Int, to: Int) -> Unit,
    onRemove: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val listState = rememberLazyListState()
    val rowDrags = remember { MutableInteractionSource() }
    val follows = rememberFollowsPlayback(listState, rowDrags)
    LaunchedEffect(queue.index, follows.value) {
        if (follows.value) {
            listState.animateScrollToItem(queue.index.coerceIn(0, queue.tracks.lastIndex))
        }
    }
    val keys = remember(queue.tracks) { queueRowKeys(queue.tracks) }
    val drag = remember { QueueDrag() }
    LaunchedEffect(queue) { drag.settle() }
    val reorder =
        rememberReorderableLazyListState(listState, scroller = rememberDragScroller(listState)) { _, to -> drag.pass(to.key) }
    val inQueue = remember(keys) { keys.indices.toList() }
    val slide = LocalGeodeMotion.current.fastSpatialSpec<IntOffset>()
    // The handle keeps the callbacks it was first given, so both read the queue as it is now.
    val dropped by rememberUpdatedState<() -> Unit> {
        drag.drop(keys)?.let { (from, to) ->
            onMove(from, to)
            // Among copies of one song the queue reads as before, so no change of it comes to settle the drag.
            val passed = queue.tracks.subList(minOf(from, to), maxOf(from, to) + 1)
            if (passed.all { it == passed[0] }) drag.settle()
        }
    }
    LazyColumn(
        modifier,
        state = listState,
        contentPadding =
            androidx.compose.foundation.layout
                .PaddingValues(bottom = GeodeSpacing.S),
    ) {
        items(drag.order(keys) ?: inQueue, key = { keys[it] }) { index ->
            val grabbed by rememberUpdatedState { drag.lift(keys, index) }
            ReorderableItem(
                reorder,
                key = keys[index],
                animateItemModifier = Modifier.animateItem(fadeInSpec = null, placementSpec = slide, fadeOutSpec = null),
            ) { lifted ->
                QueueRow(
                    track = queue.tracks[index],
                    playing = index == queue.index,
                    favourite = queue.tracks[index].uri in favourites,
                    lifted = lifted,
                    onPlay = {
                        follows.value = true
                        onPlayIndex(index)
                    },
                    onUp = { onMove(index, index - 1) }.takeIf { index > 0 },
                    onDown = { onMove(index, index + 1) }.takeIf { index < queue.tracks.lastIndex },
                    onRemove = { onRemove(index) },
                    handle =
                        Modifier.draggableHandle(
                            interactionSource = rowDrags,
                            onDragStarted = { grabbed() },
                            onDragStopped = { dropped() },
                        ),
                )
            }
        }
    }
}

@Composable
private fun QueueRow(
    track: QueueTrack,
    playing: Boolean,
    favourite: Boolean,
    lifted: Boolean,
    onPlay: () -> Unit,
    onUp: (() -> Unit)?,
    onDown: (() -> Unit)?,
    onRemove: () -> Unit,
    handle: Modifier,
) {
    val up = stringResource(R.string.action_move_up)
    val down = stringResource(R.string.action_move_down)
    val moves = listOfNotNull(onUp?.let { up to it }, onDown?.let { down to it })
    Row(
        Modifier
            .fillMaxWidth()
            .semantics {
                selected = playing
                customActions =
                    moves.map { (label, move) ->
                        CustomAccessibilityAction(label) {
                            move()
                            true
                        }
                    }
            }.then(if (lifted) Modifier.background(MaterialTheme.colorScheme.primary.copy(alpha = 0.14f)) else Modifier)
            .clickable(onClick = onPlay)
            .padding(start = ScreenMargin, end = ScreenMargin - ICON_AIR, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TrackArtwork(track.uri, Modifier.size(40.dp), corner = 8.dp, decodeSize = 40.dp)
        Column(Modifier.weight(1f).padding(horizontal = 10.dp)) {
            Text(
                track.title,
                style = MaterialTheme.typography.bodyMedium,
                color = if (playing) accentTextColor() else MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            val artist = track.artist.takeIf { it.isNotBlank() }
            // The star is drawn, but read as a word: TalkBack says "black star" otherwise.
            val spoken =
                listOfNotNull(
                    artist ?: stringResource(R.string.subtitle_unknown_artist),
                    stringResource(R.string.a11y_favourite).takeIf { favourite },
                ).joinToString(", ")
            Text(
                listOfNotNull(artist, "★".takeIf { favourite })
                    .joinToString("  ")
                    .ifBlank { stringResource(R.string.subtitle_unknown_artist) },
                modifier = Modifier.semantics { contentDescription = spoken },
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        when {
            moves.isEmpty() -> Unit
            // A remote cannot drag, and there is room for both ways.
            LocalTelevision.current -> {
                IconButton(onClick = { onUp?.invoke() }, enabled = onUp != null) {
                    Icon(Icons.Filled.KeyboardArrowUp, up, Modifier.size(18.dp))
                }
                IconButton(onClick = { onDown?.invoke() }, enabled = onDown != null) {
                    Icon(Icons.Filled.KeyboardArrowDown, down, Modifier.size(18.dp))
                }
            }
            else -> MoveHandle(track.title, moves, handle)
        }
        IconButton(onClick = onRemove) {
            StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.action_remove_from_queue), Modifier.size(18.dp))
        }
    }
}

/** Drags its row; a tap, or a keyboard's Enter, opens the [moves] as a menu instead. */
@Composable
private fun MoveHandle(
    title: String,
    moves: List<Pair<String, () -> Unit>>,
    handle: Modifier,
) {
    var open by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { open = true }, handle) {
            Icon(
                Icons.Filled.DragHandle,
                stringResource(R.string.queue_move_track, title),
                Modifier.size(18.dp),
                tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f),
            )
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            moves.forEach { (label, move) ->
                DropdownMenuItem(
                    text = { Text(label) },
                    onClick = {
                        open = false
                        move()
                    },
                )
            }
        }
    }
}

/** The empty edge of a 48 dp button round its small icon, so the icon and not the button ends at the margin. */
private val ICON_AIR = 15.dp

internal fun queueRowKeys(tracks: List<QueueTrack>): List<String> {
    val seen = HashMap<String, Int>()
    return tracks.map { t ->
        val n = seen[t.uri] ?: 0
        seen[t.uri] = n + 1
        if (n == 0) t.uri else "${t.uri}#$n"
    }
}

internal fun playlistNameAccepted(
    name: String,
    existing: Collection<String>,
): Boolean = name.isNotBlank() && name.trim() !in existing

@Composable
internal fun PlaylistNameDialog(
    title: String,
    confirmLabel: String,
    taken: Set<String>,
    onName: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var name by rememberSaveable { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                // The title names the field on screen; TalkBack reads the field alone.
                modifier = Modifier.semantics { contentDescription = title },
                label = { Text(stringResource(R.string.playlist_name)) },
                singleLine = true,
            )
        },
        confirmButton = {
            Button(
                onClick = {
                    onName(name.trim())
                    onDismiss()
                },
                enabled = playlistNameAccepted(name, taken),
            ) { Text(confirmLabel) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}
