package dev.geode.ui

import android.net.Uri
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import dev.geode.model.QueueTrack
import dev.geode.model.TrackTap
import dev.geode.playback.PlaybackQueue
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.GroundTint
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.TABULAR_FIGURES

/**
 * Settings › Preferences › Library's tap on a track, provided once by [LibraryScreen]: the rows sit
 * four lists deep (tracks, an album or artist, search, favourites), and none of the lists between
 * has any other use for it.
 */
internal val LocalTrackTap = staticCompositionLocalOf { TrackTap.PLAY_LIST }

/** The song playing now, for the row that lights up. Only its change recomposes, not the rest of the Player's state. */
@Composable
internal fun rememberPlayingUri(viewModel: PlayerViewModel): State<String?> {
    val state = viewModel.uiState.collectAsStateWithLifecycle()
    return remember(state) { derivedStateOf { state.value.trackUri } }
}

/** A tap on [track] as Settings › Preferences › Library says; with nothing loaded every choice plays. */
private fun PlayerViewModel.tapTrack(
    tap: TrackTap,
    track: DeviceTrack,
    queue: List<QueueTrack>,
) {
    val loaded = uiState.value.hasMedia
    when {
        tap == TrackTap.PLAY_NEXT && loaded -> playNext(track.uri)
        tap == TrackTap.ADD_TO_QUEUE && loaded -> enqueue(track.uri)
        tap == TrackTap.PLAY_ALONE -> playFrom(listOf(PlaybackQueue.queueTrack(track)), track.uri)
        queue.isEmpty() -> playTrack(track.uri)
        else -> playFrom(queue, track.uri)
    }
}

/**
 * One song: its picture flush with the edge, title over artist, its waveform once it was analysed, and its length. The
 * one [playing] stands on a lighter ground with its title in the accent. A tap plays it; holding it opens what else it
 * can do.
 */
@Composable
internal fun TrackRow(
    t: DeviceTrack,
    viewModel: PlayerViewModel,
    libraryViewModel: LibraryViewModel,
    stored: LibraryTrack?,
    favourite: Boolean,
    playing: Boolean,
    subtitleOverride: String? = null,
    queue: List<QueueTrack> = emptyList(),
) {
    var menu by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf(false) }
    var addingToPlaylist by remember { mutableStateOf(false) }
    val tap = LocalTrackTap.current
    val haptics = LocalHapticFeedback.current
    Box {
        SongRow(
            title = stored?.title?.ifBlank { null } ?: t.title,
            subtitle =
                subtitleOverride
                    ?: listOf(
                        stored?.artist?.ifBlank { null } ?: t.artist,
                        stored?.album?.ifBlank { null } ?: t.album,
                    ).filter { it.isNotBlank() }.joinToString(" \u00b7 "),
            artworkUri = t.uri,
            length = LibraryBrowse.formatDuration(t.durationMs),
            levels = rememberSongOutline(t.uri)?.levels,
            playing = playing,
            favourite = favourite,
            onClick = { viewModel.tapTrack(tap, t, queue) },
            onHold = {
                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                menu = true
            },
        )
        Box(Modifier.align(Alignment.BottomEnd).padding(end = ScreenMargin)) {
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                val line: @Composable (Int, () -> Unit) -> Unit = { label, action ->
                    DropdownMenuItem(text = { Text(stringResource(label)) }, onClick = {
                        menu = false
                        action()
                    })
                }
                line(if (favourite) R.string.action_favourite_remove else R.string.action_favourite_add) {
                    libraryViewModel.toggleFavourite(t.uri)
                }
                line(R.string.action_play_next) { viewModel.playNext(t.uri) }
                line(R.string.action_add_to_queue) { viewModel.enqueue(t.uri) }
                line(R.string.action_add_to_playlist) { addingToPlaylist = true }
                line(R.string.action_add_to_library_list) { libraryViewModel.importTracks(listOf(Uri.parse(t.uri))) }
                line(R.string.action_edit_track_info) { editing = true }
            }
        }
    }
    if (editing) {
        TrackInfoEditor(uri = t.uri, viewModel = libraryViewModel, onDismiss = { editing = false })
    }
    if (addingToPlaylist) {
        AddToPlaylistDialog(uri = t.uri, viewModel = libraryViewModel, onDismiss = { addingToPlaylist = false })
    }
}

/** How a song's row looks, wherever its parts come from. */
@Composable
internal fun SongRow(
    title: String,
    subtitle: String,
    artworkUri: String?,
    length: String,
    levels: SongLevels?,
    playing: Boolean,
    favourite: Boolean,
    onClick: () -> Unit,
    onHold: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val nowPlaying = stringResource(R.string.library_now_playing)
    Row(
        modifier
            .fillMaxWidth()
            .padding(bottom = ROW_GAP)
            .background(if (playing) cs.surfaceContainer else cs.background)
            .combinedClickable(
                onLongClickLabel = stringResource(R.string.action_more),
                onLongClick = onHold,
                onClick = onClick,
            ).semantics { if (playing) stateDescription = nowPlaying }
            .heightIn(min = LIBRARY_ROW),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        TrackArtwork(artworkUri, Modifier.size(LIBRARY_ROW), corner = 0.dp, decodeSize = LIBRARY_ROW)
        RowNames(title, subtitle, if (playing) cs.primary else cs.onBackground)
        if (favourite) {
            LineIconArt(
                LineIcon.HEART,
                stringResource(R.string.a11y_favourite),
                Modifier.padding(end = GeodeSpacing.M).size(16.dp),
                tint = cs.primary,
                filled = true,
            )
        }
        if (levels != null) {
            val unplayed = remember(cs.primary) { GroundTint.from(cs.primary).unplayed }
            Canvas(Modifier.size(ROW_WAVE, ROW_WAVE_HEIGHT)) {
                drawWave(levels, 0f, cs.primary, if (playing) cs.primary else unplayed, size.height, ROW_WAVE_BAR.toPx())
            }
        }
        Text(
            length,
            Modifier.padding(start = GeodeSpacing.S, end = ScreenMargin),
            style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = TABULAR_FIGURES),
            color = cs.onSurfaceVariant,
            maxLines = 1,
        )
    }
}

/** One album, artist or folder: the picture of its first song (or [icon]), its name over [subtitle]. */
@Composable
internal fun GroupRow(
    name: String,
    subtitle: String,
    artworkUri: String?,
    onClick: () -> Unit,
    icon: LineIcon? = null,
) {
    val cs = MaterialTheme.colorScheme
    Row(
        Modifier
            .fillMaxWidth()
            .padding(bottom = ROW_GAP)
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = LIBRARY_ROW),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon == null) {
            TrackArtwork(artworkUri, Modifier.size(LIBRARY_ROW), corner = 0.dp, decodeSize = LIBRARY_ROW)
        } else {
            Box(Modifier.size(LIBRARY_ROW).background(cs.surfaceContainer), contentAlignment = Alignment.Center) {
                LineIconArt(icon, null, Modifier.size(24.dp), tint = cs.primary)
            }
        }
        RowNames(name.ifEmpty { stringResource(R.string.library_group_unnamed) }, subtitle, cs.onBackground)
        LineIconArt(LineIcon.RIGHT, null, Modifier.padding(end = 12.dp).size(20.dp), tint = cs.onSurfaceVariant)
    }
}

/** A row's two lines, taking the room its ends leave. */
@Composable
internal fun RowScope.RowNames(
    title: String,
    subtitle: String,
    ink: Color = MaterialTheme.colorScheme.onBackground,
) {
    Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
        Text(
            title,
            style = MaterialTheme.typography.titleSmall,
            color = ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        if (subtitle.isNotBlank()) {
            Text(
                subtitle,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
internal fun trackCount(count: Int): String = pluralStringResource(R.plurals.track_count, count, count)

@Composable
private fun AddToPlaylistDialog(
    uri: String,
    viewModel: LibraryViewModel,
    onDismiss: () -> Unit,
) {
    val library by viewModel.library.collectAsStateWithLifecycle()
    var naming by remember { mutableStateOf(false) }
    if (naming) {
        PlaylistNameDialog(
            title = stringResource(R.string.playlist_new),
            confirmLabel = stringResource(R.string.action_create),
            taken = library.playlists.map { it.name }.toSet(),
            onName = { name -> viewModel.createMusicPlaylist(name, listOf(uri)) },
            onDismiss = onDismiss,
        )
        return
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.action_add_to_playlist)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                library.playlists.forEach { pl ->
                    Text(
                        pl.name,
                        Modifier
                            .fillMaxWidth()
                            .clickable {
                                viewModel.addTrackToPlaylist(pl.name, uri)
                                onDismiss()
                            }.padding(vertical = 10.dp),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Text(
                    stringResource(R.string.playlist_new_branch),
                    Modifier.fillMaxWidth().clickable { naming = true }.padding(vertical = 10.dp),
                    color = accentTextColor(),
                )
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}

/** A row's height, and its picture's: full height and square, flush with the edge. */
internal val LIBRARY_ROW = 64.dp
internal val ROW_GAP = 2.dp
private val ROW_WAVE = 64.dp
private val ROW_WAVE_HEIGHT = 24.dp
private val ROW_WAVE_BAR = 3.dp
