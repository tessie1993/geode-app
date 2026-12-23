package dev.geode.ui

import androidx.annotation.StringRes
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.HistoryStore
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryStartTab
import dev.geode.model.QueueTrack
import dev.geode.playback.PlaybackQueue
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt

/** Library's pages: [HOME], and the six it opens, in the order it lists them. */
internal enum class LibraryPage(
    @param:StringRes val title: Int,
    val icon: LineIcon,
) {
    HOME(R.string.nav_library, LineIcon.LIBRARY),
    TRACKS(R.string.library_tab_tracks, LineIcon.TRACK),
    ALBUMS(R.string.library_tab_albums, LineIcon.ALBUM),
    ARTISTS(R.string.library_tab_artists, LineIcon.ARTIST),
    PLAYLISTS(R.string.library_tab_playlists, LineIcon.QUEUE),
    FOLDERS(R.string.library_tab_folders, LineIcon.FOLDER),
    DUPLICATES(R.string.library_tab_duplicates, LineIcon.DUPLICATE),
    ;

    companion object {
        /** The page each choice of Settings › Watermark & buttons opens Library on. */
        fun of(start: LibraryStartTab): LibraryPage = valueOf(start.name)
    }
}

/** What Library's first page lists under its categories: the last songs [played], or the newest ones until any was. */
internal data class HomeTracks(
    val tracks: List<DeviceTrack> = emptyList(),
    val played: Boolean = true,
) {
    companion object {
        /** A song played that the device does not list (a stream, a deleted file) is left out rather than shown dead. */
        fun of(
            history: List<HistoryStore.Entry>,
            library: List<DeviceTrack>,
        ): HomeTracks {
            val recent = LibraryBrowse.favouriteTracks(history.map { it.uri }, library)
            if (recent.isNotEmpty()) return HomeTracks(recent)
            return HomeTracks(library.sortedByDescending { it.addedSec }.take(HOME_TRACKS), played = false)
        }
    }
}

/** How many songs Library's first page lists. */
internal const val HOME_TRACKS = 20

/** Library's first page: its six categories, then what was played last. */
@Composable
internal fun LibraryHome(
    home: HomeTracks,
    viewModel: PlayerViewModel,
    libraryViewModel: LibraryViewModel,
    columns: Int,
    onOpen: (LibraryPage) -> Unit,
) {
    val overrides by libraryViewModel.trackOverrides.collectAsStateWithLifecycle()
    val favourites by libraryViewModel.favourites.collectAsStateWithLifecycle()
    val playing = rememberPlayingUri(viewModel)
    val queue = remember(home) { home.tracks.map(PlaybackQueue::queueTrack) }
    LazyVerticalGrid(GridCells.Fixed(columns), Modifier.libraryListWidth(columns)) {
        item(key = "categories", span = { GridItemSpan(maxLineSpan) }, contentType = "categories") {
            Categories(perRow = if (columns > 1) 3 else 2, onOpen)
        }
        if (home.tracks.isNotEmpty()) {
            item(key = "heading", span = { GridItemSpan(maxLineSpan) }, contentType = "heading") {
                PlayStrip(viewModel, queue, Modifier.padding(top = GeodeSpacing.M)) {
                    Text(
                        stringResource(if (home.played) R.string.auto_recently_played else R.string.library_recently_added),
                        Modifier.padding(start = ScreenMargin).semantics { heading() },
                        style = MaterialTheme.typography.titleLarge,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            items(home.tracks, key = { it.uri }, contentType = { "track" }) { t ->
                TrackRow(t, viewModel, libraryViewModel, overrides[t.uri], t.uri in favourites, t.uri == playing.value, queue = queue)
            }
        }
    }
}

@Composable
private fun Categories(
    perRow: Int,
    onOpen: (LibraryPage) -> Unit,
) {
    Column(Modifier.padding(horizontal = ScreenMargin)) {
        LibraryPage.entries.minus(LibraryPage.HOME).chunked(perRow).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(ScreenMargin)) {
                row.forEach { page -> Category(page, { onOpen(page) }, Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun Category(
    page: LibraryPage,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val line = MaterialTheme.colorScheme.outlineVariant
    Row(
        modifier
            .clickable(role = Role.Button, onClick = onClick)
            .drawBehind { drawLine(line, Offset(0f, size.height), Offset(size.width, size.height), 1.dp.toPx()) }
            .heightIn(min = CATEGORY_HEIGHT),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.M),
    ) {
        LineIconArt(page.icon, null, Modifier.size(24.dp), tint = MaterialTheme.colorScheme.primary)
        Text(
            stringResource(page.title),
            style = MaterialTheme.typography.titleMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** A list's top line: what it is, then shuffle and play for the whole [queue]. */
@Composable
internal fun PlayStrip(
    viewModel: PlayerViewModel,
    queue: List<QueueTrack>,
    modifier: Modifier = Modifier,
    label: @Composable () -> Unit,
) {
    Row(modifier.fillMaxWidth().padding(end = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        label()
        Spacer(Modifier.weight(1f))
        LineIconButton(
            LineIcon.SHUFFLE,
            stringResource(R.string.action_shuffle),
            { viewModel.playAll(queue, shuffled = true) },
            enabled = queue.isNotEmpty(),
        )
        LineIconButton(
            LineIcon.PLAY,
            stringResource(R.string.library_play_all),
            { viewModel.playAll(queue) },
            tint = MaterialTheme.colorScheme.primary,
            enabled = queue.isNotEmpty(),
        )
    }
}

private val CATEGORY_HEIGHT = 60.dp
