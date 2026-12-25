package dev.geode.ui

import androidx.annotation.StringRes
import androidx.annotation.WorkerThread
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.MusicPlaylist
import dev.geode.data.Preset
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.engine.bridge.TagsNative
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import dev.geode.model.QueueTrack
import dev.geode.model.StyleCatalogue
import dev.geode.ui.theme.GeodeRadius
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/** A track the search sheet offers; [fields] are title, artist, album and one more, the order native searches them in. */
internal data class SearchTrackRow(
    val uri: String,
    val title: String,
    val subtitle: String,
    val fields: List<String>,
    val fromDevice: Boolean,
)

/** A style the search sheet offers, found by its own name or its family's. */
internal data class SearchStyleRow(
    val id: String,
    val label: String,
    val family: String,
)

/** The looks the sheet searches; [presetNames] are [presets]' names as people read them, which is what they type. */
internal class SearchLooks(
    val presets: List<Preset>,
    val presetNames: List<String>,
    val styles: List<SearchStyleRow>,
)

/** [presets] and every style with the names they are searched by: a native call each, so off the main thread. */
@WorkerThread
private fun searchLooks(presets: List<Preset>): SearchLooks {
    val styleNames = StyleCatalogue.ids.associateWith(::sceneDisplayLabel)
    val families =
        buildMap {
            StyleCatalogue.picker.forEach { (family, ids) ->
                val label = CustomizeNative.styleFamilyLabel(family)
                ids.forEach { put(it, label) }
            }
        }
    return SearchLooks(
        presets = presets,
        presetNames = presets.map { presetLineLabel(it.name, it.sceneId) },
        styles = styleNames.map { (id, label) -> SearchStyleRow(id, label, families[id].orEmpty()) },
    )
}

/** One answer of [SearchSheet.search], best first; [query] is what it answers, so the screen can tell an old answer from "nothing found". */
internal data class SearchHits(
    val query: String = "",
    val tracks: List<SearchTrackRow> = emptyList(),
    val playlists: List<MusicPlaylist> = emptyList(),
    val presets: List<Preset> = emptyList(),
    val styles: List<SearchStyleRow> = emptyList(),
) {
    val isEmpty: Boolean get() = tracks.isEmpty() && playlists.isEmpty() && presets.isEmpty() && styles.isEmpty()
}

/** Native's search ([TagsNative.searchSheet]); a seam for JVM tests, which have no libgeode. */
internal typealias SearchSheetFn =
    (Array<ByteArray?>, BooleanArray, Array<ByteArray?>, Array<ByteArray?>, Array<ByteArray?>, ByteArray) -> IntArray

/**
 * What the search sheet searches, as UTF-8 for native (`core/library/Search`, `searchSheet`): encoded once per
 * change of the lists, so each query is one native call. Matching, ranking, one hit per song and the cap are native.
 * It holds the lists it encoded, because native answers with rows of them.
 *
 * Building one and searching it both walk the whole library, so neither belongs on the main thread.
 */
@WorkerThread
internal class SearchSheet(
    deviceTracks: List<DeviceTrack>,
    libraryTracks: List<LibraryTrack>,
    private val playlists: List<MusicPlaylist>,
    private val looks: SearchLooks,
    private val searchFn: SearchSheetFn = TagsNative::searchSheet,
) {
    private val tracks: List<SearchTrackRow> =
        deviceTracks.map { t -> row(t.uri, t.title, t.artist, t.album, t.folder, fromDevice = true) } +
            libraryTracks.map { t -> row(t.uri, t.title, t.artist, t.album, t.genre, fromDevice = false) }
    private val cells: Array<ByteArray?> = utf8(tracks.flatMap { it.fields + it.uri })
    private val preferred = BooleanArray(tracks.size) { tracks[it].fromDevice }
    private val playlistNames = utf8(playlists.map { it.name })
    private val presetNames = utf8(looks.presetNames)
    private val styleNames = utf8(looks.styles.flatMap { listOf(it.label, it.family) })

    fun search(query: String): SearchHits {
        if (query.isBlank()) return SearchHits(query)
        // Four counts (tracks, playlists, presets, styles), then those rows, best first.
        val found = searchFn(cells, preferred, playlistNames, presetNames, styleNames, query.encodeToByteArray())
        return SearchHits(
            query = query,
            tracks = found.sheetRows(0).map { tracks[it] },
            playlists = found.sheetRows(1).map { playlists[it] },
            // A list read twice (the built-ins and the files are merged) must not give one name two rows.
            presets = found.sheetRows(2).map { looks.presets[it] }.distinctBy { it.name },
            styles = found.sheetRows(3).map { looks.styles[it] },
        )
    }

    private fun row(
        uri: String,
        title: String,
        artist: String,
        album: String,
        more: String,
        fromDevice: Boolean,
    ) = SearchTrackRow(
        uri = uri,
        title = title,
        subtitle = listOf(artist, album).filter { it.isNotBlank() }.joinToString(" · "),
        fields = listOf(title, artist, album, more),
        fromDevice = fromDevice,
    )

    private fun utf8(texts: List<String>): Array<ByteArray?> = Array(texts.size) { texts[it].encodeToByteArray() }
}

/** The rows of list [list] (0 tracks, 1 playlists, 2 presets, 3 styles) in native's answer. */
private fun IntArray.sheetRows(list: Int): List<Int> {
    val start = SHEET_LISTS + (0 until list).sumOf { this[it] }
    return (start until start + this[list]).map { this[it] }
}

private const val SHEET_LISTS = 4

/** The artist among [SearchTrackRow.fields]; the subtitle joins the album to it. */
private const val ARTIST = 1

/**
 * One search over songs, playlists, styles and presets. A style is found here because the Styles page has 333 of them
 * and no search of its own; [onStyle] puts the chosen one on and shows it there. [stylesFirst] is for a search opened
 * from Looks, where a name typed is most likely a look's.
 */
@Composable
internal fun SearchScreen(
    viewModel: PlayerViewModel,
    onClose: () -> Unit,
    onStyle: (String) -> Unit,
    stylesFirst: Boolean,
    onLifting: (Boolean) -> Unit,
) {
    val libraryViewModel: LibraryViewModel = geodeViewModel()
    var query by rememberSaveable { mutableStateOf("") }
    var debounced by rememberSaveable { mutableStateOf("") }
    val library by libraryViewModel.library.collectAsStateWithLifecycle()
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    // Derived: the visual's params move without recomposing the search.
    val presets by remember { derivedStateOf { vizState.value.presets } }
    val deviceTracks by libraryViewModel.deviceTracks.collectAsStateWithLifecycle()
    LaunchedEffect(Unit) { libraryViewModel.refreshDeviceTracks() }
    LaunchedEffect(query) {
        if (query.isNotBlank()) delay(250)
        debounced = query
    }
    val dismiss = rememberPredictiveDismiss(onDismiss = onClose)
    val tellLifting by rememberUpdatedState(onLifting)
    LaunchedEffect(dismiss) { snapshotFlow { dismiss.fraction > 0f }.collect { tellLifting(it) } }
    DisposableEffect(Unit) { onDispose { tellLifting(false) } }
    // Search opens ready to type: the field takes focus, which raises the keyboard.
    val searchFocus = remember { FocusRequester() }
    LaunchedEffect(Unit) { searchFocus.requestFocus() }

    // Off the main thread: encoding and searching a large library takes longer than a frame, and this
    // runs while the user types. Until a new answer lands, the last one stays on screen.
    val playlists = library.playlists
    val looks by produceState<SearchLooks?>(null, presets) {
        value = withContext(Dispatchers.Default) { searchLooks(presets) }
    }
    val sheet by produceState<SearchSheet?>(null, deviceTracks, library.tracks, playlists, looks) {
        val named = looks ?: return@produceState
        value = withContext(Dispatchers.Default) { SearchSheet(deviceTracks, library.tracks, playlists, named) }
    }
    val hits by produceState(SearchHits(), sheet, debounced) {
        val searched = sheet ?: return@produceState
        value = withContext(Dispatchers.Default) { searched.search(debounced) }
    }
    val gate by viewModel.gate.collectAsStateWithLifecycle()
    val picks =
        SearchPicks(
            onTrack = { t ->
                viewModel.playFrom(hits.tracks.map { r -> QueueTrack(r.uri, r.title, r.fields[ARTIST]) }, t.uri)
                onClose()
            },
            onQueue = { t -> viewModel.enqueue(t.uri) },
            onPlaylist = { pl ->
                libraryViewModel.playPlaylist(pl.name)
                onClose()
            },
            onStyle = { onStyle(it.id) },
            onPreset = { p ->
                viewModel.applyPreset(p)
                onClose()
            },
            styleLocked = { !gate.allowsStyle(it) },
        )

    Box(
        Modifier
            .fillMaxSize()
            .dismissTransform(dismiss)
            .background(MaterialTheme.colorScheme.background)
            // The overlay owns the window: a tap in its margins must not reach the screen or the
            // tab bar under it.
            .pointerInput(Unit) { detectTapGestures { } },
    ) {
        Column(
            Modifier
                .fillMaxSize()
                // The results list runs to the bottom, under the keyboard that typing opens.
                .safeDrawingPadding()
                .padding(16.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    modifier =
                        Modifier
                            .weight(1f)
                            .focusRequester(searchFocus),
                    placeholder = { Text(stringResource(R.string.search_placeholder), maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    leadingIcon = { StoneIconArt(StoneIcon.SEARCH, contentDescription = null) },
                    singleLine = true,
                )
                IconButton(onClick = onClose) { StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.search_close)) }
            }
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(top = GeodeSpacing.S)) {
                if (debounced.isBlank()) {
                    item(key = "hint", contentType = "note") {
                        Text(
                            stringResource(R.string.search_hint),
                            Modifier.padding(vertical = 16.dp),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                } else {
                    if (stylesFirst) {
                        lookResults(hits, picks)
                        musicResults(hits, picks)
                    } else {
                        musicResults(hits, picks)
                        lookResults(hits, picks)
                    }
                    // Only an answer to this query says "nothing": before it lands there is none to give.
                    if (hits.isEmpty && hits.query == debounced) {
                        item(key = "none", contentType = "note") {
                            Text(
                                stringResource(R.string.search_no_results, debounced),
                                Modifier.padding(vertical = 16.dp).semantics { liveRegion = LiveRegionMode.Polite },
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
            }
        }
    }
}

/** What choosing a result does. */
private class SearchPicks(
    val onTrack: (SearchTrackRow) -> Unit,
    val onQueue: (SearchTrackRow) -> Unit,
    val onPlaylist: (MusicPlaylist) -> Unit,
    val onStyle: (SearchStyleRow) -> Unit,
    val onPreset: (Preset) -> Unit,
    val styleLocked: (String) -> Boolean,
)

/** One kind of result, [type], under its heading with the count; nothing when there are none. */
private fun <T> LazyListScope.resultGroup(
    type: String,
    @StringRes heading: Int,
    results: List<T>,
    key: (T) -> String,
    row: @Composable (T) -> Unit,
) {
    if (results.isEmpty()) return
    item(key = "heading:$type", contentType = "heading") {
        SearchHeading(stringResource(heading, results.size), Modifier.padding(top = 8.dp))
    }
    items(results, key = { "$type:${key(it)}" }, contentType = { type }) { row(it) }
}

private fun LazyListScope.musicResults(
    hits: SearchHits,
    picks: SearchPicks,
) {
    resultGroup("track", R.string.search_heading_tracks, hits.tracks, { it.uri }) { t ->
        SearchRow(
            title = t.title,
            detail = t.subtitle,
            onClick = { picks.onTrack(t) },
            leading = { TrackArtwork(t.uri, Modifier.size(ROW_ART), corner = GeodeRadius.Small, decodeSize = ROW_ART) },
            trailing = {
                IconButton(onClick = { picks.onQueue(t) }) {
                    StoneIconArt(StoneIcon.QUEUE, stringResource(R.string.action_add_to_queue))
                }
            },
        )
    }
    resultGroup("playlist", R.string.search_heading_playlists, hits.playlists, { it.name }) { pl ->
        SearchRow(
            title = pl.name,
            detail = pluralStringResource(R.plurals.track_count, pl.trackUris.size, pl.trackUris.size),
            onClick = { picks.onPlaylist(pl) },
            leading = { SearchRowIcon(StoneIcon.LIBRARY) },
        )
    }
}

private fun LazyListScope.lookResults(
    hits: SearchHits,
    picks: SearchPicks,
) {
    resultGroup("style", R.string.search_heading_styles, hits.styles, { it.id }) { style ->
        SearchRow(
            title = style.label,
            detail = style.family,
            onClick = { picks.onStyle(style) },
            leading = { StylePicture(style.id, Modifier.size(ROW_ART).clip(RoundedCornerShape(GeodeRadius.Small))) },
            trailing = if (picks.styleLocked(style.id)) ({ ProCrown(Modifier.padding(end = GeodeSpacing.S)) }) else null,
        )
    }
    resultGroup("preset", R.string.search_heading_presets, hits.presets, { it.name }) { p ->
        SearchRow(
            title = remember(p.name) { presetLabel(p.name) },
            detail = remember(p.sceneId) { sceneDisplayLabel(p.sceneId) },
            onClick = { picks.onPreset(p) },
            leading = { SearchRowIcon(StoneIcon.VISUALIZER) },
        )
    }
}

/** A result group's heading: an M3 title in the accent, marked as a heading for TalkBack. */
@Composable
private fun SearchHeading(
    text: String,
    modifier: Modifier = Modifier,
) {
    Text(
        text,
        modifier.semantics { heading() },
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.primary,
    )
}

/** One result, drawn as Library draws a track: a picture or icon, the name, a quiet second line, then its action. */
@Composable
private fun SearchRow(
    title: String,
    detail: String,
    onClick: () -> Unit,
    leading: @Composable () -> Unit,
    trailing: (@Composable () -> Unit)? = null,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.small)
            .clickable(role = Role.Button, onClick = onClick)
            .heightIn(min = SEARCH_ROW_HEIGHT)
            .padding(vertical = GeodeSpacing.XS),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.M),
    ) {
        leading()
        Column(Modifier.weight(1f)) {
            Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (detail.isNotBlank()) {
                Text(
                    detail,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        trailing?.invoke()
    }
}

/** What stands where a track's artwork does, so every result's name starts on one line. */
@Composable
private fun SearchRowIcon(icon: StoneIcon) {
    Box(
        Modifier
            .size(ROW_ART)
            .clip(RoundedCornerShape(GeodeRadius.Small))
            .background(MaterialTheme.colorScheme.surfaceContainerHigh),
        contentAlignment = Alignment.Center,
    ) {
        StoneIconArt(icon, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

private val ROW_ART = 44.dp
private val SEARCH_ROW_HEIGHT = 56.dp
