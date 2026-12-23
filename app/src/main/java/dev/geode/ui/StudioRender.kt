package dev.geode.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RangeSlider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.toMutableStateList
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.NavigationEventTransitionState
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.NavigationEventState
import androidx.navigationevent.compose.rememberNavigationEventState
import dev.geode.R
import dev.geode.data.BuiltInPresets
import dev.geode.data.ExportDefaults
import dev.geode.data.ExportDestination
import dev.geode.data.ExportFps
import dev.geode.data.ExportPrefsStore
import dev.geode.data.RenderListing
import dev.geode.data.RenderPlay
import dev.geode.data.StudioPrefsStore
import dev.geode.data.Take
import dev.geode.data.exportCodecLabel
import dev.geode.data.exportQualityLabel
import dev.geode.editor.TrackRef
import dev.geode.engine.bridge.ExportNative
import dev.geode.engine.bridge.RenderPlanNative
import dev.geode.export.ExportAspect
import dev.geode.export.ExportCodec
import dev.geode.export.ExportQuality
import dev.geode.export.ExportRange
import dev.geode.export.ExportRatio
import dev.geode.geodeContainer
import dev.geode.model.LoudnessTarget
import dev.geode.model.TourSpot
import dev.geode.pro.FeatureGate
import dev.geode.pro.PaywallTrigger
import dev.geode.pro.ProFeature
import dev.geode.stage.StageView
import dev.geode.ui.pro.PaywallViewModel
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.tour.tourTarget
import kotlinx.coroutines.launch

/**
 * The Studio destination: two tabs, in the order a first visit meets them.
 *
 * - Render makes a video of what is playing: its preview, what it covers, and its format, over
 *   the sticky [RenderBar]. Free users can set it up, and Render opens the paywall (exporting is Pro);
 *   the trial renders within its limits, enforced where each render starts, in `PlayerViewModel`.
 * - My videos ([MyVideosTab]) lists everything Studio made: finished renders and recorded takes.
 *
 * There is no Edit tab: the owner dropped video editing from the launch (#227). A take still
 * renders to a video in the background, through the project model, without an editor.
 *
 * The tab the user leaves Studio on is kept across restarts ([StudioPrefsStore]).
 */
@Composable
fun StudioHub(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    section: StudioSection,
    onSection: (StudioSection) -> Unit,
    onOpenSettings: () -> Unit,
    onOpenLibrary: () -> Unit,
) {
    val context = LocalContext.current
    val prefs = remember { StudioPrefsStore(context.geodeContainer.prefsFiles.general) }
    val paywall: PaywallViewModel = geodeViewModel()
    val studioViewModel: StudioViewModel = geodeViewModel()
    val gate by paywall.gate.collectAsStateWithLifecycle()
    val select: (StudioSection) -> Unit = { tab ->
        prefs.saveLastTab(tab.name)
        onSection(tab)
    }
    // The tabs taken through Studio, so back retraces them (the NavHistory pattern Visuals uses)
    // instead of leaving Studio from wherever the user is. A render keeps going either way: it runs
    // under ExportService.
    val route = rememberSaveable(saver = studioRouteSaver) { mutableStateListOf(section) }
    val history = remember(route) { NavHistory(route) }
    LaunchedEffect(section) { history.open(section) }

    // The back gesture's own state: while the user swipes it is InProgress, carrying the latest
    // event's progress (0 → 1 with the swipe); at rest, after a commit or a cancel, it is Idle.
    val backState = rememberNavigationEventState(NavigationEventInfo.None)
    // The fade after the finger lifts (the commit to 1, the settle back to 0), started from where
    // the gesture let go; 0 at rest. The gesture state is already Idle when the handler's
    // callbacks run, so this follows the swipe and keeps its last value as the starting point.
    val settle = remember { Animatable(0f) }
    val settleSpec = LocalGeodeMotion.current.defaultEffectsSpec<Float>()
    val settleScope = rememberCoroutineScope()
    // True while a commit or settle runs, so a second gesture cannot start on a half-faded tab.
    var settling by remember { mutableStateOf(false) }
    LaunchedEffect(backState) {
        snapshotFlow { backState.gestureProgress() }.collect { progress ->
            if (progress != null) settle.snapTo(progress)
        }
    }
    // How far the tab under this one shows: the live swipe while it lasts, then the settle. Read
    // only inside the layers' graphicsLayer, so the swipe redraws without recomposing.
    val backProgress = { backState.gestureProgress() ?: settle.value }
    // The tab back would land on, composed under this one only while a gesture previews it.
    val previous = history.keys.getOrNull(history.keys.lastIndex - 1)
    // The composition hears just "previewing or not".
    val previewing by remember { derivedStateOf { backProgress() > 0f } }

    /*
     * Predictive back over the tab history: the gesture cross-fades from this tab to the one before
     * it, so the user sees where back lands before letting go (#557). This is the NavigationEvent
     * shape SDK 36+ asks for (legacy BackHandler migrated to NavigationBackHandler with predictive
     * progress) in the guide, developer.android.com/guide/navigation/navigation-event/handle-back:
     * a `NavigationEventState` from `rememberNavigationEventState` whose `transitionState` is
     * `InProgress` with the latest event's `progress` during the swipe, and one
     * `NavigationBackHandler` that hears the commit (`onBackCompleted`) or the cancel
     * (`onBackCancelled`). The library ships with activity-compose and Navigation 3.
     *
     * On commit the fade is finished with the theme's effects spec before the route pops, so the
     * swap lands on a frame that already shows the old tab fully; on cancel it settles back to the
     * current tab. Only a fade is used, never a slide or a zoom: fades are what [LocalGeodeMotion]'s
     * reduced scheme keeps (WCAG 2.3.3), so the preview reads the same with "Remove animations" on
     * and nothing travels. A plain back press (three-button nav, no gesture) commits at once, so it
     * gets the same short commit fade from 0 and lands where the old `BackHandler` did.
     */
    NavigationBackHandler(
        state = backState,
        isBackEnabled = history.canPop && !settling,
        onBackCancelled = {
            settling = true
            settleScope.launch {
                settle.animateTo(0f, settleSpec)
                settling = false
            }
        },
        onBackCompleted = {
            settling = true
            settleScope.launch {
                settle.animateTo(1f, settleSpec)
                history.pop()
                select(history.top)
                settle.snapTo(0f)
                settling = false
            }
        },
    )
    val renderTake = rememberTakeRender(viewModel, visualizerView, studioViewModel) { select(StudioSection.RENDER) }
    Column(Modifier.fillMaxSize()) {
        ScreenHeading(stringResource(R.string.nav_studio)) {
            ScreenMenu { pick ->
                MenuLine(LineIcon.FOLDER.vector, stringResource(R.string.studio_open_folder)) { pick { context.showRendersFolder() } }
                MenuLine(Icons.Filled.Settings, stringResource(R.string.nav_settings)) { pick(onOpenSettings) }
            }
        }
        UnderlineTabs(
            titles =
                listOf(
                    stringResource(R.string.studio_render),
                    stringResource(R.string.studio_my_videos),
                ),
            selected = section.ordinal,
            onSelect = { select(StudioSection.entries[it]) },
            modifier = Modifier.tourTarget(TourSpot.STUDIO_MY_VIDEOS),
        )
        Box(Modifier.weight(1f).fillMaxWidth()) {
            // The previous tab (only mid-gesture) under the current one. Each tab is keyed by
            // itself, so on commit the previewed tab keeps the composition, scroll and state it
            // was drawn with instead of being rebuilt in the current tab's slot.
            val shown = if (previewing && previous != null) listOf(previous, section) else listOf(section)
            shown.forEach { tab ->
                key(tab) {
                    val isPreview = tab != section
                    Box(
                        Modifier.fillMaxSize().graphicsLayer {
                            val progress = backProgress()
                            alpha = if (isPreview) progress else 1f - progress
                        },
                    ) {
                        when (tab) {
                            StudioSection.RENDER -> StudioRenderTab(viewModel, visualizerView, gate, onOpenLibrary)
                            StudioSection.MY_VIDEOS -> MyVideosTab(studioViewModel, renderTake)
                        }
                    }
                }
            }
        }
    }
}

/**
 * My videos' "Render in 4K": the recording's take, played again over its song at the recording's own shape and frame
 * rate and listed in My videos when it is done. [onShown] opens the Render tab, whose bar shows the progress; a render
 * already running keeps going and is shown instead.
 */
@Composable
private fun rememberTakeRender(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    studioViewModel: StudioViewModel,
    onShown: () -> Unit,
): (Take, String) -> Unit {
    val context = LocalContext.current
    val start = rememberVisualizerExport(viewModel, visualizerView, studioViewModel::renderStartTried)
    return { take, title ->
        if (!studioViewModel.exportState.value.phase.isBusy) {
            val quality = ExportQuality.UHD4K
            val size = IntArray(2)
            ExportNative.exportFrameSize(quality.shortSide, take.width, take.height, size)
            studioViewModel.keepNextRenderAsProject(TrackRef(take.song, title, take.durationMs), take.sceneId)
            start(
                PendingExport(
                    aspect = ExportAspect(size[0], size[1], quality.bitRate),
                    fps = take.fps,
                    sceneId = take.sceneId,
                    rangeStartMs = take.startMs,
                    rangeDurationMs = take.durationMs,
                    codec = ExportPrefsStore(context.geodeContainer.prefsFiles.general).load().codec,
                    play = RenderPlay(takePath = take.path, song = take.song),
                ),
                false,
            )
        }
        onShown()
    }
}

/** The live back swipe's progress while one is in progress, else null. */
private fun NavigationEventState<*>.gestureProgress(): Float? =
    (transitionState as? NavigationEventTransitionState.InProgress)?.latestEvent?.progress

/** Studio's route saved by tab name, so a rotation or process death keeps back's history. */
private val studioRouteSaver =
    listSaver<SnapshotStateList<StudioSection>, String>(
        save = { route -> route.map { it.name } },
        // A route saved before Edit was removed may name it; those entries are dropped.
        restore = { names ->
            names
                .mapNotNull(StudioSection::fromName)
                .distinct()
                .ifEmpty { listOf(StudioSection.RENDER) }
                .toMutableStateList()
        },
    )

/**
 * Studio › Render: what the video will show, then the few choices a render asks.
 *
 * - The preview and, under it, what is rendered with which look ([RenderSourceSheet]): the song playing, the queue, a
 *   playlist or chosen tracks (the last three are a Pro batch), and the look on stage or a preset (for one song it is
 *   put on stage, so the video shows what the user sees; for a batch it is used for every track).
 * - Shape, size, frames and codec, one row each.
 * - More options, folded: a destination (TikTok, Shorts, …) that fills in its own defaults from Settings › Export, the
 *   loudness, the length and where the file goes.
 *
 * With nothing playing the source row offers the way to a song. In a window wider than tall the preview stands beside the
 * choices ([RenderLayout]).
 *
 * The Render button sits in [RenderBar] and names the size; ♛ on it says the choice is Pro. Pressing
 * it with a Pro choice by a free user offers the paywall or a free version of the
 * same video (the free limits, never a dead end). Every finished video is listed in My videos, unless Settings › Export
 * says never or to ask first ([RenderListing]).
 */
@Composable
internal fun StudioRenderTab(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    gate: FeatureGate,
    onOpenLibrary: () -> Unit,
) {
    val paywall: PaywallViewModel = geodeViewModel()
    val studioViewModel: StudioViewModel = geodeViewModel()
    val player by viewModel.uiState.collectAsStateWithLifecycle()
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    // Derived: the visual's params move without recomposing this tab.
    val presets by remember { derivedStateOf { vizState.value.presets } }
    val sceneOnStage by remember { derivedStateOf { vizState.value.sceneId } }
    val export = studioViewModel.exportState.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val store = remember { ExportPrefsStore(context.geodeContainer.prefsFiles.general) }
    val studioPrefs = remember { StudioPrefsStore(context.geodeContainer.prefsFiles.general) }
    var destinationName by rememberSaveable { mutableStateOf<String?>(null) }
    val destination = destinationName?.let { ExportDestination.byName(it) }
    var options by remember { mutableStateOf(store.load()) }
    val update: (ExportDefaults) -> Unit = {
        options = it
        if (destination == null) store.save(it) else store.saveFor(destination, it)
    }
    var length by rememberSaveable(stateSaver = RenderLengthSaver) { mutableStateOf(RenderLength()) }
    var askWhere by rememberSaveable { mutableStateOf(false) }
    var newSeed by rememberSaveable { mutableStateOf(false) }
    var choosing by rememberSaveable { mutableStateOf(false) }
    var moreOpen by rememberSaveable { mutableStateOf(false) }
    var loopOpen by rememberSaveable { mutableStateOf(false) }
    var keepAsk by remember { mutableStateOf<ExportDefaults?>(null) }
    val startExport = rememberVisualizerExport(viewModel, visualizerView, studioViewModel::renderStartTried)

    val libraryViewModel: LibraryViewModel = geodeViewModel()
    val queue by viewModel.queue.collectAsStateWithLifecycle()
    val deviceTracks by libraryViewModel.deviceTracks.collectAsStateWithLifecycle()
    val library by libraryViewModel.library.collectAsStateWithLifecycle()
    var selection by rememberSaveable(stateSaver = RenderSelectionSaver) { mutableStateOf(RenderSelection()) }
    var picking by rememberSaveable { mutableStateOf<RenderPick?>(null) }
    val libraryTracks = remember(deviceTracks) { deviceTracks.map { BatchTrack(it.uri, it.title) } }
    val titles = remember(libraryTracks) { libraryTracks.associate { it.uri to it.title } }
    // Playlists are listed only while their list can be seen or one of them is chosen. Null until then, and
    // until the smart ones are resolved, which walks the whole library and so happens off the main thread.
    val playlistsWanted = picking == RenderPick.PLAYLIST || selection.scope == RenderScope.PLAYLIST
    val playlists by produceState<List<RenderPlaylist>?>(null, playlistsWanted, library, deviceTracks) {
        value =
            if (!playlistsWanted) {
                null
            } else {
                library.playlists.map { p ->
                    RenderPlaylist(p.name, p.trackUris.map { BatchTrack(it, titles[it] ?: it.substringAfterLast('/')) })
                } +
                    library.smartPlaylists.map { p ->
                        RenderPlaylist(p.name, libraryViewModel.resolveSmartPlaylist(p).map { BatchTrack(it.uri, it.title) })
                    }
            }
    }
    // Remembered: the order is native and O(tracks).
    val batchTracks =
        remember(selection.scope, selection.playlistName, selection.chosenUris, queue.tracks, playlists, titles) {
            RenderScope.tracksFor(
                selection.scope,
                current = null,
                queue = queue.tracks.map { BatchTrack(it.uri, it.title.ifBlank { it.uri.substringAfterLast('/') }) },
                playlist = playlists?.firstOrNull { it.name == selection.playlistName }?.tracks.orEmpty(),
                chosen = selection.chosenUris.map { BatchTrack(it, titles[it] ?: it.substringAfterLast('/')) },
            )
        }
    // Presets that draw through a custom shader are left out: the offscreen export renders a scene id and its
    // parameters, and that needs the live view's own shader state.
    val lookPresets =
        remember(presets) {
            (presets + BuiltInPresets.ALL)
                .filter { it.customShader == null }
                .distinctBy { it.name }
        }

    // The single render itself, after the Pro question and, for those who chose it, My videos' own.
    val renderOne: (ExportDefaults, Boolean) -> Unit = { chosen, keep ->
        val track = studioViewModel.currentTrack(player.title)
        if (keep && track != null) {
            studioViewModel.keepNextRenderAsProject(track, vizState.value.sceneId)
        }
        val range = length.rangeFor(player.durationMs)
        startExport(
            PendingExport(
                aspect = ExportAspect.of(chosen.quality, chosen.ratio),
                fps = chosen.fps,
                sceneId = vizState.value.sceneId,
                rangeStartMs = range?.startMs ?: 0L,
                rangeDurationMs = range?.durationMs ?: 0L,
                codec = chosen.codec,
                play = RenderPlay(newSeed = newSeed),
            ),
            askWhere,
        )
    }
    val renderListed: (ExportDefaults) -> Unit = { chosen ->
        when (studioPrefs.renderListing()) {
            RenderListing.ASK -> keepAsk = chosen
            RenderListing.ALWAYS -> renderOne(chosen, true)
            RenderListing.NEVER -> renderOne(chosen, false)
        }
    }
    val askNotifications = rememberRenderNotificationAsk()

    val chosenAspect = ExportAspect.of(options.quality, options.ratio)
    val proChoice = gate.blockingExportFeature(minOf(chosenAspect.width, chosenAspect.height), options.fps) != null
    val lengthLabels = lengthLabels(loopLocked = !gate.allows(ProFeature.FULL_LENGTH_EXPORT))
    val saveLabels = listOf(stringResource(R.string.render_save_library), stringResource(R.string.render_save_ask))
    RenderLayout(
        preview = { RenderPreview(sceneOnStage, player.isPlaying, player.hasMedia, viewModel::togglePlayPause, it) },
        options = {
            Column(
                Modifier
                    .fillMaxWidth()
                    .wrapContentWidth(Alignment.CenterHorizontally)
                    .widthIn(max = OPTIONS_MAX)
                    .padding(vertical = GeodeSpacing.S),
                verticalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
            ) {
                RenderSourceRow(
                    title =
                        when (selection.scope) {
                            RenderScope.CURRENT_TRACK -> player.title ?: stringResource(R.string.render_nothing_playing)
                            RenderScope.PLAYLIST -> selection.playlistName ?: renderScopeLabel(selection.scope)
                            else -> renderScopeLabel(selection.scope)
                        },
                    subtitle =
                        listOfNotNull(
                            pluralStringResource(R.plurals.render_tracks_count, batchTracks.size, batchTracks.size)
                                .takeIf { selection.scope.isBatch },
                            selection.lookName?.let { name ->
                                presetLineLabel(name, lookPresets.firstOrNull { it.name == name }?.sceneId.orEmpty())
                            }
                                ?: stringResource(
                                    R.string.render_current_look_named,
                                    remember(sceneOnStage) { sceneDisplayLabel(sceneOnStage) },
                                ),
                        ).joinToString(" · "),
                    onClick = { choosing = true },
                    onChooseSong = onOpenLibrary.takeIf { selection.scope == RenderScope.CURRENT_TRACK && !player.hasMedia },
                )
                RenderVideoOptions(options, update, newSeed) { newSeed = it }
                FoldRow(
                    stringResource(R.string.render_more_options),
                    listOfNotNull(
                        lengthLabels[if (length.segment) 1 else 0].takeUnless { selection.scope.isBatch },
                        saveLabels[if (askWhere) 1 else 0].takeUnless { selection.scope.isBatch },
                    ).joinToString(" · "),
                    moreOpen,
                    onToggle = { moreOpen = !moreOpen },
                )
                if (moreOpen) {
                    RenderDestination(destination) { d ->
                        destinationName = d.name
                        options = store.loadFor(d)
                    }
                    RenderSoundOptions(options, update)
                    if (!selection.scope.isBatch) {
                        RenderLengthGroup(
                            length = length,
                            labels = lengthLabels,
                            onLength = { length = it },
                            trackDurationMs = player.durationMs,
                            onLoop = { loopOpen = true },
                        )
                        ChoiceRow(stringResource(R.string.render_group_save), saveLabels, if (askWhere) 1 else 0, { askWhere = it == 1 })
                    }
                }
            }
        },
        bar = {
            RenderBar(
                exportState = export,
                renderLabel =
                    stringResource(R.string.render_in, exportQualityLabel(options.quality)) +
                        if (proChoice) stringResource(R.string.render_pro_mark) else "",
                canRender = if (selection.scope.isBatch) batchTracks.isNotEmpty() else player.hasMedia,
                onRender = render@{
                    if (selection.scope.isBatch) {
                        val look = lookPresets.firstOrNull { it.name == selection.lookName }
                        val renderer = visualizerView.stage
                        val sceneId = look?.sceneId?.takeIf { it in renderer.availableSceneIds() } ?: vizState.value.sceneId
                        askNotifications()
                        viewModel.startBatch(
                            tracks = batchTracks,
                            aspect = ExportAspect.of(options.quality, options.ratio),
                            fps = options.fps,
                            sceneFactory = renderer.exportSceneFactory(sceneId, RenderPlay(newSeed = newSeed)),
                            sceneParams = look?.params,
                            codec = options.codec,
                        )
                        studioViewModel.batchStartTried(sceneId, listed = studioPrefs.renderListing() != RenderListing.NEVER)
                        return@render
                    }
                    val aspect = ExportAspect.of(options.quality, options.ratio)
                    val blocking = gate.blockingExportFeature(minOf(aspect.width, aspect.height), options.fps)
                    // No free version to offer: without Pro or the trial nothing renders, and the trial
                    // renders at any size.
                    if (blocking != null) paywall.open(PaywallTrigger.Feature(blocking)) else renderListed(options)
                },
                onCancel = studioViewModel::cancelExport,
                onClearResult = studioViewModel::resetExportState,
            )
        },
    )
    if (choosing) {
        RenderSourceSheet(
            scope = selection.scope,
            batchLocked = !gate.allows(ProFeature.FULL_LENGTH_EXPORT),
            presets = lookPresets,
            lookName = selection.lookName,
            onScope = { scope ->
                selection = selection.copy(scope = scope)
                choosing = false
                when (scope) {
                    RenderScope.PLAYLIST -> picking = RenderPick.PLAYLIST
                    RenderScope.CHOSEN_TRACKS -> picking = RenderPick.TRACKS
                    RenderScope.CURRENT_TRACK, RenderScope.PLAY_QUEUE -> Unit
                }
            },
            onLook = { name ->
                selection = selection.copy(lookName = name)
                // One song renders what is on stage, so the chosen preset goes on stage.
                if (!selection.scope.isBatch) lookPresets.firstOrNull { it.name == name }?.let(viewModel::applyPreset)
            },
            onDismiss = { choosing = false },
        )
    }
    if (loopOpen) ExportHost(viewModel, visualizerView) { loopOpen = false }
    keepAsk?.let { chosen ->
        RenderKeepProjectDialog(
            onAnswer = { keep, dontAskAgain ->
                keepAsk = null
                if (dontAskAgain) studioPrefs.saveRenderListing(if (keep) RenderListing.ALWAYS else RenderListing.NEVER)
                renderOne(chosen, keep)
            },
            onDismiss = { keepAsk = null },
        )
    }
    when (picking) {
        RenderPick.PLAYLIST ->
            // Opens once the list is ready: an empty one would say there are no playlists.
            playlists?.let { listed ->
                PlaylistPickerDialog(
                    playlists = listed,
                    onPick = { name ->
                        selection = selection.copy(scope = RenderScope.PLAYLIST, playlistName = name)
                        picking = null
                    },
                    onDismiss = { picking = null },
                )
            }
        RenderPick.TRACKS ->
            TrackChecklistDialog(
                tracks = libraryTracks,
                chosen = selection.chosenUris,
                onDone = { uris ->
                    selection = selection.copy(scope = RenderScope.CHOSEN_TRACKS, chosenUris = uris)
                    picking = null
                },
                onDismiss = { picking = null },
            )
        null -> Unit
    }
}

/**
 * "Add it to My videos?" before a single render starts, for whoever chose to be asked each time in Settings › Export.
 * My videos lists renders by the project that holds them, so a kept render becomes a project of the
 * song and the look (never edited: Studio has no editor); "don't ask again" stores the answer in
 * [StudioPrefsStore]. Dismissing the dialog renders nothing.
 */
@Composable
private fun RenderKeepProjectDialog(
    onAnswer: (keep: Boolean, remember: Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    var dontAsk by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.render_keep_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.render_keep_body))
                // The whole row toggles, so TalkBack reads the label with the box and the text is a target.
                Row(
                    Modifier
                        .fillMaxWidth()
                        .toggleable(value = dontAsk, role = Role.Checkbox, onValueChange = { dontAsk = it }),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Checkbox(checked = dontAsk, onCheckedChange = null)
                    Text(stringResource(R.string.render_keep_remember))
                }
            }
        },
        confirmButton = { TextButton(onClick = { onAnswer(true, dontAsk) }) { Text(stringResource(R.string.render_keep_yes)) } },
        dismissButton = { TextButton(onClick = { onAnswer(false, dontAsk) }) { Text(stringResource(R.string.render_keep_no)) } },
    )
}

/** What the video is for: each fills every option in with its own defaults from Settings › Export. */
@Composable
private fun RenderDestination(
    destination: ExportDestination?,
    onDestination: (ExportDestination) -> Unit,
) {
    ChoiceBand(
        stringResource(R.string.render_destination),
        ExportDestination.entries.map { d ->
            d.preset?.let { stringResource(it.nameRes) } ?: stringResource(R.string.render_destination_custom)
        },
        selected = ExportDestination.entries.indexOf(destination),
        onSelect = { onDestination(ExportDestination.entries[it]) },
    )
}

/** Which picker the source sheet has opened. */
private enum class RenderPick { PLAYLIST, TRACKS }

/**
 * What the Render button covers and with which look, kept for the life of the screen so a later
 * render reuses the same chosen tracks or playlist ("the choice is kept").
 */
private data class RenderSelection(
    val scope: RenderScope = RenderScope.CURRENT_TRACK,
    val playlistName: String? = null,
    val chosenUris: List<String> = emptyList(),
    /** A preset's name, or null for the current look. */
    val lookName: String? = null,
)

private val RenderSelectionSaver =
    listSaver<RenderSelection, Any>(
        save = { listOf(it.scope.name, it.playlistName.orEmpty(), it.lookName.orEmpty(), ArrayList(it.chosenUris)) },
        restore = { saved ->
            RenderSelection(
                scope = RenderScope.entries.firstOrNull { it.name == saved[0] } ?: RenderScope.CURRENT_TRACK,
                playlistName = (saved[1] as String).ifEmpty { null },
                lookName = (saved[2] as String).ifEmpty { null },
                chosenUris = (saved[3] as List<*>).filterIsInstance<String>(),
            )
        },
    )

/** Whole track, or a segment picked as fractions of the track (so it survives a track change). */
internal data class RenderLength(
    val segment: Boolean = false,
    val start: Float = 0f,
    val end: Float = 1f,
) {
    fun rangeFor(trackDurationMs: Long): ExportRange? {
        val out = LongArray(2)
        return if (segment && RenderPlanNative.exportRangeOf(start, end, trackDurationMs, out)) ExportRange(out[0], out[1]) else null
    }
}

private val RenderLengthSaver =
    listSaver<RenderLength, Any>(
        save = { listOf(it.segment, it.start, it.end) },
        restore = { RenderLength(it[0] as Boolean, it[1] as Float, it[2] as Float) },
    )

/** The picture: its shape, size, frame rate and codec. */
@Composable
private fun RenderVideoOptions(
    options: ExportDefaults,
    update: (ExportDefaults) -> Unit,
    newSeed: Boolean,
    onNewSeed: (Boolean) -> Unit,
) {
    ChoiceRow(
        stringResource(R.string.render_shape),
        ExportRatio.entries.map { it.label },
        options.ratio.ordinal,
        { update(options.copy(ratio = ExportRatio.entries[it])) },
    )
    ChoiceRow(
        stringResource(R.string.render_size),
        ExportQuality.entries.map { exportQualityLabel(it) },
        options.quality.ordinal,
        { update(options.copy(quality = ExportQuality.entries[it])) },
    )
    if (options.quality == ExportQuality.UHD4K) OptionHint(stringResource(R.string.export_4k_fallback))
    ChoiceRow(
        stringResource(R.string.render_frames),
        ExportFps.options.map { it.toString() },
        ExportFps.options.indexOf(options.fps),
        { update(options.copy(fps = ExportFps.options[it])) },
    )
    ChoiceRow(
        stringResource(R.string.render_group_play),
        listOf(stringResource(R.string.render_play_same), stringResource(R.string.render_play_new)),
        if (newSeed) 1 else 0,
        { onNewSeed(it == 1) },
    )
    ChoiceRow(
        stringResource(R.string.render_codec),
        ExportCodec.entries.map { exportCodecLabel(it) },
        options.codec.ordinal,
        { update(options.copy(codec = ExportCodec.entries[it])) },
    )
    val hevcEncoder = remember { ExportCodec.hasEncoder(ExportCodec.HEVC.mimeType) }
    if (!hevcEncoder) OptionHint(stringResource(R.string.export_codec_no_hevc))
}

@Composable
private fun RenderSoundOptions(
    options: ExportDefaults,
    update: (ExportDefaults) -> Unit,
) {
    ChoiceBand(
        stringResource(R.string.export_loudness_target),
        LoudnessTarget.entries.map { stringResource(it.labelRes) },
        LoudnessTarget.entries.indexOfFirst { it.id == options.loudnessTargetId },
        { update(options.copy(loudnessTargetId = LoudnessTarget.entries[it].id)) },
    )
}

/** Whole song, part, loop. The loop is Pro and says so. */
@Composable
private fun lengthLabels(loopLocked: Boolean): List<String> =
    listOf(
        stringResource(R.string.export_whole_track),
        stringResource(R.string.export_segment),
        stringResource(R.string.render_length_loop) + if (loopLocked) stringResource(R.string.render_pro_mark) else "",
    )

/**
 * Length: the whole song, a part of it, or a loop. Loop is the long-form render (a short seamless
 * loop repeated for up to hours), Pro, and keeps its own options in [LoopRenderSheet].
 */
@Composable
private fun RenderLengthGroup(
    length: RenderLength,
    labels: List<String>,
    onLength: (RenderLength) -> Unit,
    trackDurationMs: Long,
    onLoop: () -> Unit,
) {
    ChoiceRow(
        stringResource(R.string.export_length),
        labels,
        if (length.segment) 1 else 0,
        { if (it == LOOP) onLoop() else onLength(length.copy(segment = it == 1)) },
    )
    if (trackDurationMs > 0 && length.segment) {
        RangeSlider(
            value = length.start..length.end,
            onValueChange = { r -> onLength(length.copy(start = r.start, end = r.endInclusive)) },
            modifier = Modifier.padding(horizontal = ScreenMargin),
        )
        val part = LongArray(3)
        OptionHint(
            if (!RenderPlanNative.exportRangeOf(length.start, length.end, trackDurationMs, part)) {
                stringResource(R.string.export_segment_hint, (RenderPlanNative.exportRangeMinMs() / 1000).toInt())
            } else {
                stringResource(
                    R.string.export_segment_summary,
                    formatClock(part[0]),
                    formatClock(part[2]),
                    formatClock(part[1]),
                )
            },
        )
    }
}

/** Where [lengthLabels] puts the loop. */
private const val LOOP = 2

/** The options never stretch past this on a tablet, so a choice stays near its name. */
private val OPTIONS_MAX = 640.dp

/** A label that may carry ♛. TalkBack reads ♛ as "black chess queen", so it says "Pro" instead. */
@Composable
internal fun ProText(
    text: String,
    modifier: Modifier = Modifier,
    style: TextStyle = LocalTextStyle.current,
) {
    val pro = stringResource(R.string.studio_pro_spoken)
    val spoken = if ('♛' in text) modifier.semantics { contentDescription = text.replace("♛", pro) } else modifier
    Text(text, spoken, style = style)
}

@Composable
private fun OptionHint(text: String) {
    Text(
        text,
        Modifier.padding(horizontal = ScreenMargin),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}
