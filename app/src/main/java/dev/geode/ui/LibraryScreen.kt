package dev.geode.ui

import android.Manifest
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Sort
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfoV2
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.LocalPinnableContainer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.collapse
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.expand
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.window.core.layout.WindowSizeClass
import dev.geode.R
import dev.geode.data.MusicPlaylist
import dev.geode.data.PlaylistImportResult
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryStartTab
import dev.geode.model.QueueTrack
import dev.geode.playback.PlaybackQueue
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/**
 * The pane width from which a landscape or expanded window splits the library into two columns
 * or panes. Read from the pane, not only the window: on a tablet the Player pane already takes
 * half the window, and two 200 dp columns would be worse than one.
 */
private val LIBRARY_SPLIT_WIDTH = 640.dp

/** A list column never stretches past this, so a row stays one glance wide on a tablet. */
private val LIBRARY_COLUMN_MAX = 600.dp

/**
 * Landscape or expanded width, from the window size class. Portrait stays one column at any
 * width: a portrait tablet is read top to bottom, and a second column there splits a list the
 * eye expects to run down.
 */
@Composable
private fun libraryLandscapeOrExpanded(): Boolean {
    val size = currentWindowAdaptiveInfoV2().windowSizeClass
    return size.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND) ||
        (
            size.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND) &&
                !size.isHeightAtLeastBreakpoint(WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND)
        )
}

/** Centres a list and caps it at [LIBRARY_COLUMN_MAX] per column, so a wide pane is not one stretched row. */
internal fun Modifier.libraryListWidth(columns: Int): Modifier =
    fillMaxSize()
        .wrapContentWidth(Alignment.CenterHorizontally)
        .widthIn(max = LIBRARY_COLUMN_MAX * columns)
        .fillMaxWidth()

/**
 * The library: a first page of six categories over what was played last, each opening its own list under a heading with
 * a way back. [onOpenFolders] opens Settings › Library and [onOpenVisuals] opens Looks: the empty library's ways out
 * ([LibraryEmptyHost]).
 *
 * Search is the library's own: the heading's icon turns the heading into the field, and while it is open the page
 * steps aside for one result list (artists, albums, tracks). Back, or the arrow, closes it and returns to the page
 * that was open. [homeRequested] asks for the first page from outside (its tab tapped again), answered with [onHomeShown].
 */
@Composable
fun LibraryScreen(
    onOpenFolders: () -> Unit = {},
    onOpenVisuals: () -> Unit = {},
    onOpenSettings: () -> Unit = {},
    homeRequested: Boolean = false,
    onHomeShown: () -> Unit = {},
) {
    val settings: SettingsViewModel = geodeViewModel()
    val general by settings.general.collectAsStateWithLifecycle()
    CompositionLocalProvider(LocalTrackTap provides general.trackTap) {
        LibraryContent(onOpenFolders, onOpenVisuals, onOpenSettings, general.libraryStartTab, homeRequested, onHomeShown)
    }
}

/**
 * [startTab] is the page that stands until one is picked; read live rather than seeded once, since
 * the prefs may finish loading after the screen first draws.
 */
@Composable
private fun LibraryContent(
    onOpenFolders: () -> Unit,
    onOpenVisuals: () -> Unit,
    onOpenSettings: () -> Unit,
    startTab: LibraryStartTab,
    homeRequested: Boolean,
    onHomeShown: () -> Unit,
) {
    val libraryViewModel: LibraryViewModel = geodeViewModel()
    val playerViewModel: PlayerViewModel = geodeViewModel()
    val permission = Manifest.permission.READ_MEDIA_AUDIO
    // Through rememberPermissionRequest, not a one-off check: it re-reads the grant on every
    // resume. The old check ran once per composition, so music access turned on in system
    // Settings (the only way back after "don't ask again") left the library empty until the app
    // restarted. The grant flips `granted`, and the effect below then re-queries the library.
    val access = rememberPermissionRequest(permission)
    val granted = access.granted
    var reloadKey by remember { mutableIntStateOf(0) }
    val state by libraryViewModel.uiState.collectAsStateWithLifecycle()
    // The field shows every keystroke; the list follows the debounced query in [state].
    val query by libraryViewModel.query.collectAsStateWithLifecycle()
    val hiddenShort by libraryViewModel.hiddenShortTracks.collectAsStateWithLifecycle()
    LaunchedEffect(granted, reloadKey) { if (granted) libraryViewModel.refreshDeviceTracks() }
    var picked by rememberSaveable { mutableStateOf<LibraryPage?>(null) }
    val page = picked ?: LibraryPage.of(startTab)
    // The album, artist or folder open on its page; another page starts with none.
    var openGroup by rememberSaveable(page) { mutableStateOf<String?>(null) }
    val folderRows = remember(state.browse.folders) { FolderTree.rows(state.browse.folders) }
    val groups =
        when (page) {
            LibraryPage.ALBUMS -> state.browse.albums
            LibraryPage.ARTISTS -> state.browse.artists
            LibraryPage.FOLDERS -> folderRows
            else -> emptyMap()
        }
    // A group that is gone (its last song deleted) leaves its list, not a page with nothing on it.
    val opened = openGroup?.takeIf { it in groups }
    var searchOpen by rememberSaveable { mutableStateOf(false) }
    // A query kept across process death reopens the search it belongs to.
    val searching = searchOpen || query.isNotEmpty()
    val closeSearch = {
        libraryViewModel.setQuery("")
        searchOpen = false
    }
    // Keeps a page's place in its list while an album, the search or another screen is over it.
    val kept = rememberSaveableStateHolder()
    // Left for the first page, a page starts at its top the next time.
    val goHome = {
        if (page != LibraryPage.HOME) kept.removeState(page.name)
        picked = LibraryPage.HOME
    }
    LaunchedEffect(homeRequested) {
        if (!homeRequested) return@LaunchedEffect
        closeSearch()
        openGroup = null
        goHome()
        onHomeShown()
    }
    // The last one registered answers back first: an open album, then the search, then the page.
    val leaving = rememberPredictiveDismiss(enabled = page != LibraryPage.HOME, onDismiss = goHome)
    rememberPredictiveDismiss(enabled = searching, onDismiss = closeSearch)
    val closing = rememberPredictiveDismiss(enabled = opened != null && !searching) { openGroup = null }
    val rescan: () -> Unit = {
        libraryViewModel.rescanMediaRoots()
        reloadKey++
    }

    Column(Modifier.fillMaxSize()) {
        if (searching) {
            LibrarySearchField(
                query,
                onQueryChange = {
                    libraryViewModel.setQuery(it)
                    // Emptying the field keeps the search open to type again.
                    searchOpen = true
                },
                onClose = closeSearch,
            )
        } else {
            ScreenHeading(
                if (opened == null) stringResource(page.title) else opened.ifEmpty { stringResource(R.string.library_group_unnamed) },
                onBack =
                    when {
                        opened != null -> ({ openGroup = null })
                        page != LibraryPage.HOME -> goHome
                        else -> null
                    },
            ) {
                LineIconButton(LineIcon.SEARCH, stringResource(R.string.action_search), { searchOpen = true })
                ScreenMenu { pick ->
                    MenuLine(Icons.Filled.Refresh, stringResource(R.string.folders_rescan), enabled = granted) { pick(rescan) }
                    MenuLine(Icons.Filled.Settings, stringResource(R.string.nav_settings)) { pick(onOpenSettings) }
                }
            }
        }
        if (!granted) {
            MusicAccess(access)
            return
        }
        val landscapeOrExpanded = libraryLandscapeOrExpanded()
        // The results outlive a closed search by the moment the library takes to list itself again:
        // better than the page flashing the last hits.
        if (searching || state.isSearching) {
            BoxWithConstraints(Modifier.fillMaxWidth().weight(1f)) {
                val columns = if (landscapeOrExpanded && maxWidth >= LIBRARY_SPLIT_WIDTH) 2 else 1
                LibrarySearchResults(state, typed = query, playerViewModel, libraryViewModel, columns)
            }
            return
        }
        if (state.showEmptyLibrary && page != LibraryPage.PLAYLISTS) {
            // Granted, asked, and nothing: the ways out instead of an empty list (#340). Playlists
            // stay reachable, since a playlist can hold imported files MediaStore does not list.
            LibraryEmptyHost(
                libraryViewModel = libraryViewModel,
                playerViewModel = playerViewModel,
                onRescan = rescan,
                onChooseFolder = onOpenFolders,
                onOpenVisuals = onOpenVisuals,
                modifier = Modifier.weight(1f),
            )
            HiddenShortTracks(hiddenShort, onOpenFolders)
            TextButton(onClick = { picked = LibraryPage.PLAYLISTS }, modifier = Modifier.padding(horizontal = GeodeSpacing.S)) {
                Text(stringResource(R.string.library_tab_playlists))
            }
            return
        }
        if (state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
        // Measured below the heading, where the lists live: the pane's own width decides the split.
        BoxWithConstraints(Modifier.fillMaxWidth().weight(1f).dismissTransform(if (opened != null) closing else leaving)) {
            val wide = landscapeOrExpanded && maxWidth >= LIBRARY_SPLIT_WIDTH
            val columns = if (wide) 2 else 1
            if (opened != null) {
                GroupTracks(groups.getValue(opened), playerViewModel, libraryViewModel, columns)
                return@BoxWithConstraints
            }
            val open = { name: String -> openGroup = name }
            // Grouping walks the whole library, so the ViewModel does it off the main thread
            // (LibraryBrowse.browse); the pages only draw the groups.
            kept.SaveableStateProvider(page.name) {
                when (page) {
                    LibraryPage.HOME -> {
                        val home by libraryViewModel.home.collectAsStateWithLifecycle()
                        LibraryHome(home, playerViewModel, libraryViewModel, columns, onOpen = { picked = it })
                    }
                    LibraryPage.TRACKS ->
                        TrackList(state, playerViewModel, libraryViewModel, columns) {
                            HiddenShortTracks(hiddenShort, onOpenFolders)
                        }
                    LibraryPage.ALBUMS, LibraryPage.ARTISTS -> GroupList(groups, columns, onOpen = open)
                    LibraryPage.PLAYLISTS -> PlaylistsTab(libraryViewModel, playerViewModel, wide)
                    LibraryPage.FOLDERS -> FoldersTab(folderRows, libraryViewModel, wide, open)
                    LibraryPage.DUPLICATES -> {
                        val duplicates by libraryViewModel.duplicates.collectAsStateWithLifecycle()
                        DuplicatesTab(duplicates, playerViewModel, onDeleted = { reloadKey++ })
                    }
                }
            }
        }
    }
}

/** Why the library is empty before music access, and the button that asks for it. */
@Composable
private fun MusicAccess(access: PermissionRequestState) {
    PermissionRationales.Shown()
    val canAskAgain = access.status != PermissionStatus.PERMANENTLY_DENIED
    Column(Modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.S), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text(
            stringResource(if (canAskAgain) R.string.library_permission_rationale else R.string.library_permission_denied_forever),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        // request() opens the system dialog, or app Settings once Android stops asking.
        LitButton(
            stringResource(if (canAskAgain) R.string.library_permission_allow else R.string.library_permission_open_settings),
            onClick = access::request,
        )
    }
}

/** "N short tracks hidden · Settings": the minimum length's count, opening Settings › Library where it is set. */
@Composable
private fun HiddenShortTracks(
    count: Int,
    onOpenSettings: () -> Unit,
) {
    if (count <= 0) return
    TextButton(onClick = onOpenSettings, modifier = Modifier.padding(horizontal = GeodeSpacing.S)) {
        Text(pluralStringResource(R.plurals.library_short_hidden, count, count), style = MaterialTheme.typography.bodySmall)
    }
}

/**
 * The track order as one row with its value and ▾, opening a menu with a check on the current
 * order. It was a chip per order; a menu keeps the row one control wide however many orders
 * there are, and a long label at a large font scale wraps in the menu instead of being cut.
 */
@Composable
private fun SortPicker(
    sort: LibrarySort,
    onSort: (LibrarySort) -> Unit,
    modifier: Modifier = Modifier,
) {
    LibraryDropdownRow(
        value = stringResource(sort.labelRes),
        options = LibrarySort.entries,
        label = { stringResource(it.labelRes) },
        isSelected = { it == sort },
        onPick = onSort,
        modifier = modifier,
        leading = { Icon(Icons.AutoMirrored.Filled.Sort, contentDescription = null, Modifier.size(20.dp)) },
    )
}

/**
 * One pick from a list, Material's way: the current value and a ▾ on a 48 dp row, and an M3
 * [DropdownMenu] with a check on the chosen item (TalkBack hears it as selected). Shared by the
 * library's sort and the smart playlist editor's rule pickers;
 * [detail] is a quiet note at an item's end (a family's style count).
 */
@Composable
internal fun <T> LibraryDropdownRow(
    value: String,
    options: List<T>,
    label: @Composable (T) -> String,
    isSelected: (T) -> Boolean,
    onPick: (T) -> Unit,
    modifier: Modifier = Modifier,
    leading: (@Composable () -> Unit)? = null,
    detail: ((T) -> String)? = null,
) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        Row(
            Modifier
                .heightIn(min = 48.dp)
                .clip(MaterialTheme.shapes.small)
                .clickable(role = Role.DropdownList) { open = true }
                .padding(horizontal = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            leading?.invoke()
            Text(value, style = MaterialTheme.typography.labelLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Icon(Icons.Filled.ArrowDropDown, contentDescription = null)
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEach { option ->
                val chosen = isSelected(option)
                DropdownMenuItem(
                    text = { Text(label(option)) },
                    onClick = {
                        open = false
                        onPick(option)
                    },
                    modifier = Modifier.semantics { selected = chosen },
                    trailingIcon =
                        if (chosen || detail != null) {
                            {
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                    detail?.let {
                                        Text(
                                            it(option),
                                            style = MaterialTheme.typography.labelMedium,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    }
                                    // The check's place is kept on every item, so the notes line up.
                                    if (chosen) Icon(Icons.Filled.Check, contentDescription = null) else Spacer(Modifier.size(24.dp))
                                }
                            }
                        } else {
                            null
                        },
                )
            }
        }
    }
}

/** Every track: its order, shuffle and play for all of them, then the songs. */
@Composable
private fun TrackList(
    state: LibraryUiState,
    viewModel: PlayerViewModel,
    libraryViewModel: LibraryViewModel,
    columns: Int,
    note: @Composable () -> Unit,
) {
    // Already sorted by the ViewModel, off the main thread: the screen draws what it is handed.
    val tracks = state.tracks
    val queue = remember(tracks) { tracks.map(PlaybackQueue::queueTrack) }
    Column(Modifier.fillMaxSize()) {
        PlayStrip(viewModel, queue) {
            SortPicker(state.sort, libraryViewModel::setSort, Modifier.padding(start = GeodeSpacing.M))
        }
        note()
        SongList(tracks, queue, viewModel, libraryViewModel, columns) {
            if (tracks.isEmpty() && !state.loading) {
                item(key = "empty", span = { GridItemSpan(maxLineSpan) }, contentType = "empty") {
                    Text(stringResource(R.string.library_no_music), Modifier.padding(ScreenMargin))
                }
            }
        }
    }
}

/** [tracks] as rows; a wide pane flows them into side-by-side columns. [more] goes under them. */
@Composable
private fun SongList(
    tracks: List<DeviceTrack>,
    queue: List<QueueTrack>,
    viewModel: PlayerViewModel,
    libraryViewModel: LibraryViewModel,
    columns: Int,
    subtitle: ((DeviceTrack) -> String)? = null,
    more: LazyGridScope.() -> Unit = {},
) {
    // Collected once for the list: per row it was a ViewModel lookup and a collector per item.
    val overrides by libraryViewModel.trackOverrides.collectAsStateWithLifecycle()
    val favourites by libraryViewModel.favourites.collectAsStateWithLifecycle()
    val playing = rememberPlayingUri(viewModel)
    LazyVerticalGrid(GridCells.Fixed(columns), Modifier.libraryListWidth(columns)) {
        items(tracks, key = { it.uri }, contentType = { "track" }) { t ->
            TrackRow(
                t,
                viewModel,
                libraryViewModel,
                overrides[t.uri],
                t.uri in favourites,
                playing = t.uri == playing.value,
                subtitleOverride = subtitle?.invoke(t),
                queue = queue,
            )
        }
        more()
    }
}

/** Albums, artists or folders by name; [icon] stands in for the picture where a group has none of its own. */
@Composable
private fun GroupList(
    groups: Map<String, List<DeviceTrack>>,
    columns: Int,
    icon: LineIcon? = null,
    onOpen: (String) -> Unit,
) {
    val names = remember(groups) { groups.keys.sorted() }
    LazyVerticalGrid(GridCells.Fixed(columns), Modifier.libraryListWidth(columns)) {
        items(names, key = { it }, contentType = { "group" }) { name ->
            val tracks = groups.getValue(name)
            GroupRow(name, trackCount(tracks.size), tracks.firstOrNull()?.uri, onClick = { onOpen(name) }, icon = icon)
        }
    }
}

/** An album's, artist's or folder's tracks: how many, shuffle and play, then the list. */
@Composable
private fun GroupTracks(
    tracks: List<DeviceTrack>,
    viewModel: PlayerViewModel,
    libraryViewModel: LibraryViewModel,
    columns: Int,
    modifier: Modifier = Modifier,
) {
    val queue = remember(tracks) { tracks.map(PlaybackQueue::queueTrack) }
    Column(modifier) {
        PlayStrip(viewModel, queue) {
            Text(
                trackCount(tracks.size),
                Modifier.padding(start = ScreenMargin),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        SongList(tracks, queue, viewModel, libraryViewModel, columns, subtitle = { it.album })
    }
}

/**
 * The header while searching: ← closes the search, × empties the field and keeps it open. It takes
 * the keyboard when opened empty; a query restored with the screen does not raise it again. The
 * keyboard's Search key only puts the keyboard away: the results are already there.
 */
@Composable
private fun LibrarySearchField(
    query: String,
    onQueryChange: (String) -> Unit,
    onClose: () -> Unit,
) {
    val focus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    Row(
        Modifier
            .fillMaxWidth()
            .padding(start = 6.dp, end = ScreenMargin, bottom = GeodeSpacing.S),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        LineIconButton(LineIcon.LEFT, stringResource(R.string.search_close), onClose)
        OutlinedTextField(
            value = query,
            onValueChange = onQueryChange,
            singleLine = true,
            placeholder = {
                Text(stringResource(R.string.library_search_hint), maxLines = 1, overflow = TextOverflow.Ellipsis)
            },
            trailingIcon =
                if (query.isEmpty()) {
                    null
                } else {
                    {
                        IconButton(onClick = {
                            onQueryChange("")
                            focus.requestFocus()
                        }) { StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.library_search_clear)) }
                    }
                },
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None, imeAction = ImeAction.Search),
            // Clearing focus puts the keyboard away with it.
            keyboardActions = KeyboardActions(onSearch = { focusManager.clearFocus() }),
            modifier = Modifier.weight(1f).focusRequester(focus),
        )
    }
    LaunchedEffect(Unit) { if (query.isEmpty()) focus.requestFocus() }
}

/**
 * What the query found, as one list whatever tab was open: the artists and albums it names, then
 * the tracks, best first (ranked natively, `core/library/Search`). An artist or album opens in
 * place with all its tracks; a tapped track plays the result list from there. [typed] is the
 * field's text, which the results in [state] trail by the debounce.
 */
@Composable
private fun LibrarySearchResults(
    state: LibraryUiState,
    typed: String,
    viewModel: PlayerViewModel,
    libraryViewModel: LibraryViewModel,
    columns: Int,
) {
    val browse = state.browse
    // Keyed by the query: typing on closes whatever was opened from the last results.
    var openAlbum by rememberSaveable(state.query) { mutableStateOf<String?>(null) }
    var openArtist by rememberSaveable(state.query) { mutableStateOf<String?>(null) }
    val opened =
        browse.albumHits.firstOrNull { it.name == openAlbum } ?: browse.artistHits.firstOrNull { it.name == openArtist }
    val closeGroup = {
        openAlbum = null
        openArtist = null
    }
    val dismiss = rememberPredictiveDismiss(enabled = opened != null, onDismiss = closeGroup)
    // Kept above the branch so coming back from an album returns to where the list was; a new
    // query starts at the top, where its best match is.
    val grid = rememberLazyGridState()
    var scrolledFor by rememberSaveable { mutableStateOf(state.query) }
    LaunchedEffect(state.query) {
        if (scrolledFor != state.query) {
            grid.scrollToItem(0)
            scrolledFor = state.query
        }
    }
    if (opened != null) {
        Column(Modifier.dismissTransform(dismiss)) {
            GroupRow(
                opened.name,
                stringResource(R.string.library_back_to_results),
                opened.tracks.firstOrNull()?.uri,
                onClick = closeGroup,
                icon = LineIcon.LEFT,
            )
            GroupTracks(opened.tracks, viewModel, libraryViewModel, columns)
        }
        return
    }
    val queue = remember(browse.tracks) { browse.tracks.map(PlaybackQueue::queueTrack) }
    val overrides by libraryViewModel.trackOverrides.collectAsStateWithLifecycle()
    val favourites by libraryViewModel.favourites.collectAsStateWithLifecycle()
    val playing = rememberPlayingUri(viewModel)
    val variousArtists = stringResource(R.string.library_search_various_artists)
    LazyVerticalGrid(GridCells.Fixed(columns), Modifier.libraryListWidth(columns), state = grid) {
        if (!state.isSearching) {
            // Nothing typed yet. Mid-debounce the list stays empty for a moment instead of flashing the tip.
            if (typed.isBlank()) {
                item(key = "prompt", span = { GridItemSpan(maxLineSpan) }, contentType = "note") {
                    SearchNote(stringResource(R.string.library_search_prompt))
                }
            }
            return@LazyVerticalGrid
        }
        if (browse.nothingFound) {
            item(key = "none", span = { GridItemSpan(maxLineSpan) }, contentType = "note") {
                SearchNote(
                    stringResource(R.string.library_no_results),
                    Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                    stringResource(R.string.library_search_no_results_hint),
                )
            }
        }
        if (browse.artistHits.isNotEmpty()) {
            item(key = "heading:artists", span = { GridItemSpan(maxLineSpan) }, contentType = "heading") {
                ResultsHeading(stringResource(R.string.library_tab_artists))
            }
            items(browse.artistHits, key = { "artist:${it.name}" }, contentType = { "group" }) { hit ->
                GroupRow(hit.name, trackCount(hit.tracks.size), hit.tracks.firstOrNull()?.uri, onClick = { openArtist = hit.name })
            }
        }
        if (browse.albumHits.isNotEmpty()) {
            item(key = "heading:albums", span = { GridItemSpan(maxLineSpan) }, contentType = "heading") {
                ResultsHeading(stringResource(R.string.library_tab_albums))
            }
            items(browse.albumHits, key = { "album:${it.name}" }, contentType = { "group" }) { hit ->
                val artists = hit.tracks.map { it.artist }.distinct()
                val artist = artists.singleOrNull() ?: variousArtists
                val tracks = trackCount(hit.tracks.size)
                GroupRow(hit.name, "$artist \u00b7 $tracks", hit.tracks.firstOrNull()?.uri, onClick = { openAlbum = hit.name })
            }
        }
        if (browse.tracks.isNotEmpty()) {
            item(key = "heading:tracks", span = { GridItemSpan(maxLineSpan) }, contentType = "heading") {
                ResultsHeading(stringResource(R.string.search_heading_tracks, browse.tracks.size))
            }
            items(browse.tracks, key = { it.uri }, contentType = { "track" }) { t ->
                TrackRow(t, viewModel, libraryViewModel, overrides[t.uri], t.uri in favourites, t.uri == playing.value, queue = queue)
            }
        }
    }
}

@Composable
private fun ResultsHeading(text: String) {
    Text(
        text,
        Modifier
            .padding(start = ScreenMargin, end = ScreenMargin, top = GeodeSpacing.M, bottom = GeodeSpacing.S)
            .semantics { heading() },
        style = MaterialTheme.typography.titleMedium,
    )
}

/** A line or two in place of results: the tip before typing, or that nothing matched. */
@Composable
private fun SearchNote(
    title: String,
    modifier: Modifier = Modifier,
    detail: String? = null,
) {
    Column(
        modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.L),
        verticalArrangement = Arrangement.spacedBy(GeodeSpacing.XS),
    ) {
        Text(title)
        if (detail != null) {
            Text(detail, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

/** Every favourite, above the hand-made playlists: opens in place like one, and plays newest first. */
@Composable
private fun FavouritesRow(
    count: Int,
    open: Boolean,
    onToggle: () -> Unit,
    onPlay: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onToggle)
            .semantics {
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
            }.padding(end = 6.dp, bottom = ROW_GAP)
            .heightIn(min = LIBRARY_ROW),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(LIBRARY_ROW).background(MaterialTheme.colorScheme.surfaceContainer), contentAlignment = Alignment.Center) {
            LineIconArt(LineIcon.HEART, null, Modifier.size(24.dp), tint = MaterialTheme.colorScheme.primary, filled = true)
        }
        RowNames(stringResource(R.string.auto_favourites), trackCount(count))
        LineIconButton(LineIcon.PLAY, stringResource(R.string.action_play), onPlay, enabled = count > 0)
    }
}

@Composable
private fun PlaylistsTab(
    viewModel: LibraryViewModel,
    playerViewModel: PlayerViewModel,
    wide: Boolean = false,
) {
    val library by viewModel.library.collectAsStateWithLifecycle()
    val favourites by viewModel.favourites.collectAsStateWithLifecycle()
    val deviceTracks by viewModel.deviceTracks.collectAsStateWithLifecycle()
    val overrides by viewModel.trackOverrides.collectAsStateWithLifecycle()
    val favouriteTracks = remember(favourites, deviceTracks) { LibraryBrowse.favouriteTracks(favourites, deviceTracks) }
    val favouriteQueue = remember(favouriteTracks) { favouriteTracks.map(PlaybackQueue::queueTrack) }
    val playing = rememberPlayingUri(playerViewModel)
    var favouritesOpen by rememberSaveable { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    var expanded by rememberSaveable { mutableStateOf<String?>(null) }
    var renaming by remember { mutableStateOf<String?>(null) }
    var renameText by remember { mutableStateOf("") }
    var creating by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf<String?>(null) }
    var importResult by remember { mutableStateOf<PlaylistImportResult?>(null) }
    val openPlaylist = library.playlists.firstOrNull { it.name == expanded }
    val openKeys = remember(openPlaylist) { openPlaylist?.let { playlistRowKeys(it.name, it.trackUris) }.orEmpty() }
    // Named as the queue names them, so a song reads the same here and once it plays. None while nothing is open.
    val openTracks =
        remember(openPlaylist?.trackUris, library.tracks, deviceTracks) {
            openPlaylist?.let { PlaybackQueue.playlistTracks(it.trackUris, library.tracks, deviceTracks) }.orEmpty()
        }
    // Keyed by name, so another playlist never sees this one's drag.
    val drag = remember(openPlaylist?.name) { PlaylistDrag() }
    val openCount = openPlaylist?.trackUris?.size ?: 0
    // The offset changes on every pointer event; read through derivedStateOf, the rows recompose
    // only when the drop slot moves, while the lifted row follows the finger in graphicsLayer.
    val dropIndex =
        remember(drag, openCount) {
            derivedStateOf { playlistDropIndex(drag.from, drag.offset, drag.rowHeight, openCount) }
        }
    val listState = rememberLazyListState()
    KeepPlaceOnEdit(listState, openPlaylist)
    val context = LocalContext.current
    val importPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            if (uri != null) {
                scope.launch { importResult = viewModel.importPlaylistFile(uri) }
            }
        }
    Column {
        FlowRow(
            Modifier.padding(horizontal = ScreenMargin, vertical = 2.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            PanelButton(stringResource(R.string.playlist_new), onClick = { creating = true })
            PanelButton(stringResource(R.string.playlist_import_action), onClick = { importPicker.launchPicker(context, arrayOf("*/*")) })
        }
        // A wide pane puts the smart playlists beside the hand-made ones instead of on top of
        // them, so neither list is pushed below the fold of a short landscape screen.
        Row(Modifier.fillMaxSize()) {
            // Several kinds of item share this list, so each declares its type and lazy layout reuses
            // a playlist row's slot only for another playlist row. Playlist keys carry a prefix so a
            // playlist named like the fixed items cannot collide with them.
            LazyColumn(Modifier.weight(1f).fillMaxHeight(), state = listState) {
                if (!wide) item(key = "smart", contentType = "smart") { SmartPlaylistsSection(viewModel) }
                item(key = "favourites", contentType = "favourites") {
                    FavouritesRow(
                        count = favouriteTracks.size,
                        open = favouritesOpen,
                        onToggle = { favouritesOpen = !favouritesOpen },
                        onPlay = viewModel::playFavourites,
                    )
                }
                if (favouritesOpen) {
                    items(favouriteTracks, key = { "favourite:${it.uri}" }, contentType = { "track" }) { t ->
                        TrackRow(
                            t,
                            playerViewModel,
                            viewModel,
                            overrides[t.uri],
                            favourite = true,
                            playing = t.uri == playing.value,
                            queue = favouriteQueue,
                        )
                    }
                    if (favouriteTracks.isEmpty()) {
                        item(key = "favourites-empty", contentType = "empty") {
                            Text(
                                stringResource(R.string.library_favourites_empty),
                                Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
                library.playlists.forEach { pl ->
                    item(key = "playlist:${pl.name}", contentType = "playlist") {
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clickable { expanded = if (expanded == pl.name) null else pl.name }
                                .padding(end = 6.dp, bottom = ROW_GAP)
                                .heightIn(min = LIBRARY_ROW),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            TrackArtwork(
                                pl.trackUris.firstOrNull(),
                                Modifier.size(LIBRARY_ROW),
                                corner = 0.dp,
                                decodeSize = LIBRARY_ROW,
                            )
                            RowNames(pl.name, trackCount(pl.trackUris.size))
                            IconButton(onClick = {
                                renaming = pl.name
                                renameText = pl.name
                            }) { StoneIconArt(StoneIcon.EDIT, stringResource(R.string.action_rename)) }
                            LineIconButton(LineIcon.PLAY, stringResource(R.string.action_play), { viewModel.playPlaylist(pl.name) })
                            IconButton(onClick = { deleting = pl.name }) {
                                StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.playlist_delete_title))
                            }
                        }
                    }
                    if (pl.name == openPlaylist?.name) playlistTracks(pl, openKeys, openTracks, drag, dropIndex, viewModel)
                }
                if (library.playlists.isEmpty()) {
                    item(key = "empty", contentType = "empty") {
                        Text(
                            stringResource(R.string.playlist_none_yet),
                            Modifier.padding(ScreenMargin),
                        )
                    }
                }
            }
            if (wide) {
                Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState())) {
                    SmartPlaylistsSection(viewModel)
                }
            }
        }
    }
    if (creating) {
        PlaylistNameDialog(
            title = stringResource(R.string.playlist_new),
            confirmLabel = stringResource(R.string.action_create),
            taken = library.playlists.map { it.name }.toSet(),
            onName = { name -> viewModel.createMusicPlaylist(name) },
            onDismiss = { creating = false },
        )
    }
    deleting?.let { doomed ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text(stringResource(R.string.playlist_delete_title)) },
            text = { Text(stringResource(R.string.playlist_delete_body, doomed)) },
            confirmButton = {
                Button(onClick = {
                    viewModel.deleteMusicPlaylist(doomed)
                    deleting = null
                }) { Text(stringResource(R.string.action_delete)) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.action_cancel)) } },
        )
    }
    renaming?.let { old ->
        val proposed = renameText.trim()
        val otherNames =
            library.playlists
                .map { it.name }
                .filterNot { it == old }
                .toSet()
        val nameOk = playlistNameAccepted(proposed, otherNames)
        AlertDialog(
            onDismissRequest = { renaming = null },
            title = { Text(stringResource(R.string.playlist_rename_title)) },
            text = {
                val fieldName = stringResource(R.string.playlist_rename_title)
                Column {
                    OutlinedTextField(
                        value = renameText,
                        onValueChange = { renameText = it },
                        modifier = Modifier.semantics { contentDescription = fieldName },
                        singleLine = true,
                    )
                    if (!nameOk) {
                        Text(
                            if (proposed.isEmpty()) {
                                stringResource(R.string.playlist_name_required)
                            } else {
                                stringResource(R.string.playlist_name_taken, proposed)
                            },
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.error,
                        )
                    }
                }
            },
            confirmButton = {
                Button(enabled = nameOk, onClick = {
                    viewModel.renameMusicPlaylist(old, proposed)
                    renaming = null
                }) { Text(stringResource(R.string.action_rename)) }
            },
            dismissButton = { TextButton(onClick = { renaming = null }) { Text(stringResource(R.string.action_cancel)) } },
        )
    }
    importResult?.let { result ->
        AlertDialog(
            onDismissRequest = { importResult = null },
            title = {
                Text(
                    stringResource(
                        if (result is PlaylistImportResult.Imported) {
                            R.string.playlist_import_done_title
                        } else {
                            R.string.playlist_import_failed_title
                        },
                    ),
                )
            },
            text = {
                Text(
                    when (result) {
                        is PlaylistImportResult.Imported ->
                            stringResource(
                                R.string.playlist_import_summary,
                                result.name,
                                result.addedCount,
                                result.unresolvedCount,
                                result.ambiguousCount,
                            )
                        // result.why is a diagnostic detail, not user-facing text; the dialog always
                        // shows one generic, localized failure message instead.
                        is PlaylistImportResult.Failed -> stringResource(R.string.playlist_import_failed_body)
                    },
                )
            },
            confirmButton = { TextButton(onClick = { importResult = null }) { Text(stringResource(R.string.action_ok)) } },
        )
    }
}

internal fun playlistDropIndex(
    from: Int,
    offsetPx: Float,
    rowHeightPx: Int,
    count: Int,
): Int {
    if (count <= 0) return from
    if (rowHeightPx <= 0) return from.coerceIn(0, count - 1)
    return (from + (offsetPx / rowHeightPx).roundToInt()).coerceIn(0, count - 1)
}

internal fun playlistRowShift(
    index: Int,
    from: Int,
    to: Int,
): Int =
    when {
        index == from -> 0
        from < to && index in (from + 1)..to -> -1
        from > to && index in to until from -> 1
        else -> 0
    }

/**
 * A key for each row of an open playlist. The same track may be in a playlist twice, so its uri
 * alone is not unique: the nth copy of it is, and stays the same row when others move around it.
 */
internal fun playlistRowKeys(
    playlist: String,
    trackUris: List<String>,
): List<String> {
    val seen = HashMap<String, Int>()
    return trackUris.map { uri ->
        val copy = seen[uri] ?: 0
        seen[uri] = copy + 1
        "playlist-track:$playlist:$copy:$uri"
    }
}

/** The drag inside the open playlist, held above its rows, as each row is a lazy item of its own. */
@Stable
private class PlaylistDrag {
    /** The lifted row, or -1. */
    var from by mutableIntStateOf(-1)
        private set
    var offset by mutableFloatStateOf(0f)
        private set
    var rowHeight by mutableIntStateOf(0)
        private set

    fun start(
        index: Int,
        rowHeightPx: Int,
    ) {
        from = index
        offset = 0f
        rowHeight = rowHeightPx
    }

    fun moveBy(px: Float) {
        offset += px
    }

    fun stop() {
        from = -1
        offset = 0f
    }
}

/**
 * Keeps the list where it is when the open playlist is edited. A keyed list follows its first
 * visible row, so moving that row down the playlist would scroll the screen after it. Runs as the
 * edit is applied, before the list measures it.
 */
@Composable
private fun KeepPlaceOnEdit(
    listState: LazyListState,
    openPlaylist: MusicPlaylist?,
) {
    val shown = remember { arrayOfNulls<MusicPlaylist>(1) }
    SideEffect {
        val before = shown[0]
        shown[0] = openPlaylist
        // With no playlist open before or now, the names differ or the tracks do not.
        if (before?.name == openPlaylist?.name && before?.trackUris != openPlaylist?.trackUris) {
            listState.requestScrollToItem(listState.firstVisibleItemIndex, listState.firstVisibleItemScrollOffset)
        }
    }
}

/** The open playlist's tracks as items of the list itself, so only the rows on screen are composed. */
private fun LazyListScope.playlistTracks(
    playlist: MusicPlaylist,
    keys: List<String>,
    tracks: List<QueueTrack>,
    drag: PlaylistDrag,
    dropIndex: State<Int>,
    viewModel: LibraryViewModel,
) {
    itemsIndexed(
        playlist.trackUris,
        key = { i, _ -> keys[i] },
        contentType = { _, _ -> "playlist-track" },
    ) { i, uri ->
        PlaylistTrackRow(
            playlist = playlist.name,
            i = i,
            count = playlist.trackUris.size,
            uri = uri,
            title = tracks[i].title.ifBlank { stringResource(R.string.playlist_untitled_track, i + 1) },
            drag = drag,
            dropIndex = dropIndex,
            viewModel = viewModel,
        )
    }
}

/** Keeps the lazy item it is in composed, even scrolled out of view: disposing it would end its drag. */
@Composable
private fun PinLazyItem() {
    val container = LocalPinnableContainer.current
    DisposableEffect(container) {
        val pinned = container?.pin()
        onDispose { pinned?.release() }
    }
}

@Composable
private fun PlaylistTrackRow(
    playlist: String,
    i: Int,
    count: Int,
    uri: String,
    title: String,
    drag: PlaylistDrag,
    dropIndex: State<Int>,
    viewModel: LibraryViewModel,
) {
    val liftTint = MaterialTheme.colorScheme.primary.copy(alpha = 0.14f)
    // The neighbours slide aside on the motion scheme's fast spatial spring, so with the
    // system's "Remove animations" on they snap into place instead of springing.
    val motion = LocalGeodeMotion.current
    val dragging = i == drag.from
    if (dragging) PinLazyItem()
    // Keyed by slot: a row that a drop gave a new slot starts there at rest, and does not carry the
    // shift that made room for the lifted row over to it.
    val shift by key(i) {
        animateFloatAsState(
            if (drag.from < 0) 0f else (playlistRowShift(i, drag.from, dropIndex.value) * drag.rowHeight).toFloat(),
            motion.fastSpatialSpec(),
            label = "playlistRowShift",
        )
    }
    Row(
        Modifier
            .fillMaxWidth()
            .zIndex(if (dragging) 1f else 0f)
            .graphicsLayer { translationY = if (dragging) drag.offset else shift }
            .then(if (dragging) Modifier.background(liftTint) else Modifier)
            .pointerInput(drag, i, count) {
                detectDragGesturesAfterLongPress(
                    onDragStart = { drag.start(i, size.height) },
                    onDragEnd = {
                        val to = playlistDropIndex(i, drag.offset, drag.rowHeight, count)
                        if (to != i) viewModel.moveMusicPlaylistTrack(playlist, i, to)
                        drag.stop()
                    },
                    onDragCancel = { drag.stop() },
                ) { change, moved ->
                    change.consume()
                    drag.moveBy(moved.y)
                }
            }.padding(start = 28.dp, end = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            Icons.Filled.DragHandle,
            null,
            Modifier.size(18.dp).padding(end = 2.dp),
            tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f),
        )
        Text(
            title,
            Modifier.weight(1f).padding(start = 6.dp),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            style = MaterialTheme.typography.bodySmall,
        )
        // Named per track: a run of bare "Up" buttons tells a screen reader nothing about what moves.
        IconButton(
            onClick = { viewModel.moveMusicPlaylistTrack(playlist, i, i - 1) },
            enabled = i > 0,
        ) { Icon(Icons.Filled.KeyboardArrowUp, stringResource(R.string.library_move_track_up, title)) }
        IconButton(
            onClick = { viewModel.moveMusicPlaylistTrack(playlist, i, i + 1) },
            enabled = i < count - 1,
        ) { Icon(Icons.Filled.KeyboardArrowDown, stringResource(R.string.library_move_track_down, title)) }
        IconButton(onClick = { viewModel.removeTrackFromPlaylist(playlist, uri) }) {
            StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.action_remove_from_playlist), Modifier.size(18.dp))
        }
    }
}

@Composable
private fun FoldersTab(
    folders: Map<String, List<DeviceTrack>>,
    libraryViewModel: LibraryViewModel,
    wide: Boolean,
    onOpen: (String) -> Unit,
) {
    val deviceFolders: @Composable (Modifier) -> Unit = { modifier ->
        Column(modifier) {
            Text(
                stringResource(R.string.folders_device),
                Modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.S).semantics { heading() },
                style = MaterialTheme.typography.titleMedium,
            )
            GroupList(folders, columns = 1, icon = LineIcon.FOLDER, onOpen = onOpen)
        }
    }
    // The library folders are tools, the device folders are the content: the tools fold into one
    // card with a summary, so the content starts near the top, and a wide pane sets them side by side.
    if (wide) {
        Row(Modifier.fillMaxSize()) {
            Column(Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState())) {
                LibraryFoldersCard(libraryViewModel)
            }
            deviceFolders(Modifier.weight(1f).fillMaxHeight())
        }
    } else {
        Column {
            LibraryFoldersCard(libraryViewModel)
            deviceFolders(Modifier)
        }
    }
}

/**
 * Library › Folders' own tools as one collapsible card: the name, a one-line summary (the folders'
 * names, or Scanning… while a rescan runs) and a ▾ that turns when open. Collapsed by default,
 * like every V2 options card: the folder list and its buttons are needed now and then, the device
 * folders under it every time. TalkBack hears it as expandable through the expand and collapse
 * actions.
 */
@Composable
private fun LibraryFoldersCard(libraryViewModel: LibraryViewModel) {
    val roots by libraryViewModel.mediaRoots.collectAsStateWithLifecycle()
    val scanning by libraryViewModel.libraryScanning.collectAsStateWithLifecycle()
    val context = androidx.compose.ui.platform.LocalContext.current
    val folderPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            if (uri != null) libraryViewModel.importFolder(uri)
        }
    var open by rememberSaveable { mutableStateOf(false) }
    val motion = LocalGeodeMotion.current
    val chevron by animateFloatAsState(if (open) 180f else 0f, motion.defaultSpatialSpec(), label = "foldersChevron")
    val named =
        remember(roots) {
            roots.sorted().map { root ->
                root to
                    java.net.URLDecoder
                        .decode(root.substringAfterLast("%3A").substringAfterLast("/"), "UTF-8")
                        .ifBlank { root }
            }
        }
    val summary =
        when {
            scanning -> stringResource(R.string.folders_scanning)
            named.isEmpty() -> "0"
            else -> named.joinToString(", ") { it.second }
        }
    Card(Modifier.fillMaxWidth().padding(horizontal = ScreenMargin, vertical = 4.dp)) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .clickable(role = Role.Button) { open = !open }
                .semantics {
                    if (open) {
                        collapse {
                            open = false
                            true
                        }
                    } else {
                        expand {
                            open = true
                            true
                        }
                    }
                }.padding(start = 16.dp, end = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.folders_library),
                style = MaterialTheme.typography.titleSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                summary,
                Modifier.weight(1f),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.End,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Icon(Icons.Filled.KeyboardArrowDown, contentDescription = null, Modifier.graphicsLayer { rotationZ = chevron })
        }
        AnimatedVisibility(
            visible = open,
            enter = expandVertically(motion.defaultSpatialSpec()) + fadeIn(motion.defaultEffectsSpec()),
            exit = shrinkVertically(motion.defaultSpatialSpec()) + fadeOut(motion.defaultEffectsSpec()),
        ) {
            Column(Modifier.padding(bottom = 8.dp)) {
                named.forEach { (root, name) ->
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            name,
                            Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        IconButton(onClick = { libraryViewModel.removeMediaRoot(root) }) {
                            StoneIconArt(StoneIcon.CLOSE, stringResource(R.string.folders_remove))
                        }
                    }
                }
                FlowRow(
                    Modifier.padding(horizontal = 16.dp, vertical = 2.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    PanelButton(stringResource(R.string.folders_add), onClick = { folderPicker.launchPicker(context, null) })
                    PanelButton(
                        stringResource(if (scanning) R.string.folders_scanning else R.string.folders_rescan),
                        onClick = libraryViewModel::rescanMediaRoots,
                        enabled = roots.isNotEmpty() && !scanning,
                    )
                }
            }
        }
    }
}
