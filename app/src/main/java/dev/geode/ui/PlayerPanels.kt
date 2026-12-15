package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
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
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.media3.common.C
import dev.geode.R
import dev.geode.data.Lyrics
import dev.geode.model.QueueTrack
import dev.geode.model.QueueUiState
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest

/** A clock that reads the position itself, so a tick recomposes this Text and nothing around it. */
@Composable
fun PositionClock(
    positionMs: () -> Long,
    format: (Long) -> String = ::formatClock,
) {
    // The position ticks twice a second; the text changes once.
    val text by remember(positionMs, format) { derivedStateOf { format(positionMs()) } }
    Text(text, style = MaterialTheme.typography.labelSmall)
}

@Composable
fun TrackSeekBar(
    positionMs: () -> Long,
    durationMs: Long,
    loopStartMs: Long?,
    loopEndMs: Long?,
    onSeek: (Float) -> Unit,
    modifier: Modifier = Modifier,
    trackHeight: Dp = SEEK_TRACK,
    // Null: the playhead is a dot on the line (the Player); else a bar this tall (the mini player).
    playheadHeight: Dp? = null,
) {
    var dragFraction by remember { mutableFloatStateOf(-1f) }
    var focused by remember { mutableStateOf(false) }
    // Read where it is drawn: a tick or a drag redraws the bar instead of recomposing it.
    val playedNow = {
        if (dragFraction >= 0f) {
            dragFraction
        } else if (durationMs > 0) {
            (positionMs() / durationMs.toFloat()).coerceIn(0f, 1f)
        } else {
            0f
        }
    }
    val primary = MaterialTheme.colorScheme.primary
    val idle = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f)
    val loopTint = MaterialTheme.colorScheme.secondary.copy(alpha = 0.28f)
    val playhead = MaterialTheme.colorScheme.onSurface
    // The spoken position changes once a second, so the bar recomposes then and not per tick or drag event.
    val positionLabel by remember(positionMs, durationMs) {
        derivedStateOf { formatClock(if (dragFraction >= 0f) (dragFraction * durationMs).toLong() else positionMs()) }
    }
    val durationLabel = formatClock(durationMs)
    val seekDescription = stringResource(R.string.seek_description, positionLabel, durationLabel)
    Canvas(
        modifier
            .semantics {
                contentDescription = seekDescription
                progressBarRangeInfo = ProgressBarRangeInfo(playedNow(), 0f..1f)
                setProgress { target ->
                    onSeek(target.coerceIn(0f, 1f))
                    true
                }
            }.onKeyEvent { event ->
                // D-pad and arrow keys step as the remote's rewind and fast-forward do (TV-PC):
                // Media3's default seek-back and seek-forward increments.
                val stepMs =
                    when (event.key) {
                        Key.DirectionLeft -> -C.DEFAULT_SEEK_BACK_INCREMENT_MS
                        Key.DirectionRight -> C.DEFAULT_SEEK_FORWARD_INCREMENT_MS
                        else -> return@onKeyEvent false
                    }
                if (durationMs <= 0) return@onKeyEvent false
                if (event.type == KeyEventType.KeyDown) onSeek(((positionMs() + stepMs) / durationMs.toFloat()).coerceIn(0f, 1f))
                true
            }.onFocusChanged { focused = it.isFocused }
            .focusable()
            .pointerInput(durationMs) {
                detectTapGestures { offset ->
                    onSeek((offset.x / size.width.toFloat()).coerceIn(0f, 1f))
                }
            }.pointerInput(durationMs) {
                detectHorizontalDragGestures(
                    onDragStart = { offset ->
                        dragFraction = (offset.x / size.width.toFloat()).coerceIn(0f, 1f)
                    },
                    onDragEnd = {
                        if (dragFraction >= 0f) onSeek(dragFraction)
                        dragFraction = -1f
                    },
                    onDragCancel = { dragFraction = -1f },
                ) { change, dragAmount ->
                    change.consume()
                    dragFraction = (dragFraction + dragAmount / size.width.toFloat()).coerceIn(0f, 1f)
                }
            },
    ) {
        // The canvas is the 48 dp touch target; the drawing keeps to a band around the track, so
        // the Player's thumb is a dot on the line and not a bar the height of the target.
        val played = playedNow()
        val h = trackHeight.toPx()
        val thumb = SEEK_THUMB_RADIUS.toPx()
        val mid = size.height / 2f
        if (loopStartMs != null && durationMs > 0) {
            val from = (loopStartMs / durationMs.toFloat()).coerceIn(0f, 1f) * size.width
            val to = ((loopEndMs ?: durationMs) / durationMs.toFloat()).coerceIn(0f, 1f) * size.width
            drawRoundRect(
                loopTint,
                topLeft = Offset(from, mid - thumb),
                size = Size((to - from).coerceAtLeast(2f), thumb * 2f),
                cornerRadius = CornerRadius(h / 2f),
            )
        }
        val y = mid - h / 2f
        drawRoundRect(idle, Offset(0f, y), Size(size.width, h), CornerRadius(h / 2f))
        drawRoundRect(primary, Offset(0f, y), Size(size.width * played, h), CornerRadius(h / 2f))
        val head = playheadHeight?.toPx()
        if (focused) {
            // The remote's place: a ring round the playhead, the size of the band the drawing keeps to.
            val x = (size.width * played).coerceIn(0f, size.width)
            drawCircle(primary, radius = thumb * 2f, center = Offset(x, mid), style = Stroke(SEEK_FOCUS_RING.toPx()))
        }
        if (head == null) {
            val x = (size.width * played).coerceIn(thumb, maxOf(thumb, size.width - thumb))
            drawCircle(playhead, radius = thumb, center = Offset(x, mid))
        } else {
            val x = (size.width * played).coerceIn(1f, maxOf(1f, size.width - 1f))
            drawRoundRect(
                playhead,
                topLeft = Offset(x - 1.dp.toPx(), mid - head / 2f),
                size = Size(2.dp.toPx(), head),
                cornerRadius = CornerRadius(1.dp.toPx()),
            )
        }
    }
}

private val SEEK_TRACK = 4.dp
private val SEEK_FOCUS_RING = 2.dp
private val SEEK_THUMB_RADIUS = 6.dp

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
private fun rememberFollowsPlayback(listState: LazyListState): MutableState<Boolean> {
    val follows = remember { mutableStateOf(true) }
    LaunchedEffect(listState) {
        listState.interactionSource.interactions.collectLatest { interaction ->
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
    onMoveUp: (Int) -> Unit,
    onRemove: (Int) -> Unit,
    modifier: Modifier = Modifier,
    viewModel: LibraryViewModel = geodeViewModel(),
) {
    if (queue.tracks.isEmpty()) {
        Column(modifier.padding(24.dp)) {
            Text(
                stringResource(R.string.queue),
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                stringResource(R.string.queue_empty_explainer),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        return
    }
    val library by viewModel.library.collectAsStateWithLifecycle()
    var saving by rememberSaveable { mutableStateOf(false) }
    val listState = rememberLazyListState()
    val follows = rememberFollowsPlayback(listState)
    LaunchedEffect(queue.index, follows.value) {
        if (follows.value) {
            listState.animateScrollToItem(queue.index.coerceIn(0, queue.tracks.lastIndex))
        }
    }
    val keys = remember(queue.tracks) { queueRowKeys(queue.tracks) }
    Column(modifier) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.queue),
                Modifier.weight(1f),
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            FilledTonalButton(
                onClick = { saving = true },
                contentPadding =
                    androidx.compose.foundation.layout
                        .PaddingValues(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.XS),
            ) { Text(stringResource(R.string.queue_save_as_playlist)) }
        }
        LazyColumn(
            Modifier.weight(1f).fillMaxWidth(),
            state = listState,
            contentPadding =
                androidx.compose.foundation.layout
                    .PaddingValues(horizontal = 12.dp, vertical = 8.dp),
        ) {
            itemsIndexed(queue.tracks, key = { i, _ -> keys[i] }) { index, track ->
                val playing = index == queue.index
                Row(
                    Modifier
                        .fillMaxWidth()
                        .semantics { selected = playing }
                        .clickable {
                            follows.value = true
                            onPlayIndex(index)
                        }.padding(vertical = 6.dp, horizontal = 4.dp),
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
                        val favourite = track.uri in favourites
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
                    if (index > 0) {
                        IconButton(onClick = { onMoveUp(index) }) {
                            Icon(Icons.Filled.KeyboardArrowUp, stringResource(R.string.action_move_up), Modifier.size(18.dp))
                        }
                    }
                    IconButton(onClick = { onRemove(index) }) {
                        StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.action_remove_from_queue), Modifier.size(18.dp))
                    }
                }
            }
        }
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
        text = { OutlinedTextField(value = name, onValueChange = { name = it }, singleLine = true) },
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
