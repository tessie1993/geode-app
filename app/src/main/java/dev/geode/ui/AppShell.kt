package dev.geode.ui

import androidx.activity.compose.ReportDrawnWhen
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.VerticalDivider
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.unit.roundToIntRect
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.NavigationEventTransitionState
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import androidx.window.core.layout.WindowSizeClass
import dev.geode.R
import dev.geode.audio.CaptureFailure
import dev.geode.cast.CastMirror
import dev.geode.data.BootAnimationStore
import dev.geode.diag.ExitKind
import dev.geode.diag.ExitReasons
import dev.geode.engine.bridge.PaletteNative
import dev.geode.geodeContainer
import dev.geode.model.TabLabels
import dev.geode.model.TourChapter
import dev.geode.model.TourCover
import dev.geode.model.TourPlace
import dev.geode.model.TourSpot
import dev.geode.pro.PaywallTrigger
import dev.geode.pro.ProFeature
import dev.geode.stage.StageSurfaceController
import dev.geode.ui.cast.CastHost
import dev.geode.ui.pro.PaywallHost
import dev.geode.ui.pro.PaywallViewModel
import dev.geode.ui.pro.ProNoticeChip
import dev.geode.ui.theme.GeodeMotionScheme
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.theme.StoneIconArt
import dev.geode.ui.theme.TelevisionSafeArea
import dev.geode.ui.theme.VisualAccent
import dev.geode.ui.theme.floatingGlass
import dev.geode.ui.theme.geodeMotionScheme
import dev.geode.ui.theme.isTelevision
import dev.geode.ui.theme.rememberSystemReducedMotion
import dev.geode.ui.tour.LocalTourNudge
import dev.geode.ui.tour.TourHost
import dev.geode.ui.tour.TourNav
import dev.geode.ui.tour.TourViewModel
import dev.geode.ui.tour.tourTarget
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.withContext

private const val CRASH_REPORT_MAX_BYTES = 64 * 1024

/** How far a tab fades at the end of a back gesture's travel: still legible, clearly leaving. */
private const val BACK_TO_PLAYER_FADE = 0.5f

/**
 * Back from any tab but Player goes to Player, the app's home (#557 point 6), and the gesture
 * previews it: the returned provider reads how far the back gesture has travelled (0..1), which the
 * shell turns into the tab's fade. While the finger moves the value follows it exactly; on completion
 * [GeodeAppState.resetToPlayer] commits, and on completion or cancel the value eases back to 0 on the
 * theme's effects spring ([GeodeMotionScheme.fastEffectsSpec]), so Player fades in from where the
 * gesture left it and a cancel settles rather than jumps.
 *
 * Why a provider and an effect, not a value: the gesture changes the transition state every frame,
 * and this is a non-restartable composable (it returns a value), so a state read here would
 * invalidate the caller's scope and recompose the whole shell per frame. Instead a [snapshotFlow] in
 * a [LaunchedEffect] watches it and drives an [Animatable], and the caller reads the Animatable only
 * inside `graphicsLayer {}`, in the draw phase (jetpack-compose-performance skill, "Phase Deferral";
 * compose-performance skill, deferred reads). `collectLatest`, so a new gesture cuts a settle short
 * instead of queueing behind it. A fade and no slide or scale, so the reduced-motion scheme keeps it
 * as it is (spatial specs would snap there).
 *
 * The API: NavigationEvent's [NavigationBackHandler] with its [rememberNavigationEventState], whose
 * [NavigationEventTransitionState.InProgress] carries the progress. The navigation-event skill (and
 * its "Handle back gestures and predictive back animations" guide) names it for Compose on SDK 36+
 * in place of activity's `BackHandler`/`PredictiveBackHandler`: no Flow to collect and no
 * CancellationException to tell a cancel apart; the progress is snapshot state, watched above. It
 * shares the activity's one dispatcher with every `BackHandler` and Nav3's `NavDisplay`, and the
 * last registered enabled handler wins, which is why the caller composes this before every screen:
 * a screen's own back (Visuals' pages, Studio's tabs, a sheet) comes first. It is disabled on
 * Player, so Back there is the system's back-to-home, with the system's own preview.
 */
@Composable
private fun rememberBackToPlayer(
    appState: GeodeAppState,
    motion: GeodeMotionScheme,
): () -> Float {
    val backState = rememberNavigationEventState(currentInfo = NavigationEventInfo.None)
    NavigationBackHandler(
        state = backState,
        isBackEnabled = !appState.onPlayer,
        onBackCompleted = appState::resetToPlayer,
    )
    val fade = remember { Animatable(0f) }
    LaunchedEffect(backState, motion) {
        snapshotFlow { (backState.transitionState as? NavigationEventTransitionState.InProgress)?.latestEvent?.progress }
            .collectLatest { travel ->
                if (travel != null) fade.snapTo(travel) else fade.animateTo(0f, motion.fastEffectsSpec())
            }
    }
    return remember(fade) { { fade.value } }
}

/**
 * A destination paired with the resolved label and icon the navigation surfaces draw for it.
 *
 * Built from [GeodeDestination.entries], so the bar and the rail cannot drift out of step with
 * the screens they switch between, and selection compares destinations rather than positions.
 */
private data class NavEntry(
    val destination: GeodeDestination,
    val item: DockItem,
)

@Composable
fun AppRoot(stageSurface: StageSurfaceController) {
    val tourViewModel: TourViewModel = geodeViewModel()
    val nudge = remember(tourViewModel) { tourViewModel::nudge }
    val context = LocalContext.current
    val television = remember(context) { context.isTelevision() }
    CompositionLocalProvider(LocalTourNudge provides nudge, LocalTelevision provides television) {
        AppContent(tourViewModel, stageSurface)
    }
}

@Composable
private fun CrashReportDialog() {
    val context = LocalContext.current
    var crashText by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        // The last exit's report lands in the same file at start; read the file after it.
        context.geodeContainer.lastExit.await()
        crashText =
            withContext(Dispatchers.IO) {
                val file = java.io.File(context.filesDir, ExitReasons.CRASH_FILE)
                if (file.exists()) {
                    file.inputStream().use { stream ->
                        val buf = ByteArray(CRASH_REPORT_MAX_BYTES)
                        var read = 0
                        while (read < buf.size) {
                            val n = stream.read(buf, read, buf.size - read)
                            if (n < 0) break
                            read += n
                        }
                        String(buf, 0, read, Charsets.UTF_8)
                    }
                } else {
                    null
                }
            }
    }
    val clipLabel = stringResource(R.string.crash_clip_label)
    crashText?.let { text ->
        val kind = remember(text) { ExitKind.of(text) }
        androidx.compose.material3.AlertDialog(
            onDismissRequest = {},
            title = { Text(stringResource(kind?.title ?: R.string.crash_dialog_title)) },
            text = {
                Text(
                    stringResource(kind?.body ?: R.string.crash_dialog_body, text.take(600)),
                    style = MaterialTheme.typography.bodySmall,
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val cm = context.getSystemService(android.content.ClipboardManager::class.java)
                    cm.setPrimaryClip(android.content.ClipData.newPlainText(clipLabel, text))
                }) { Text(stringResource(R.string.action_copy)) }
            },
            dismissButton = {
                TextButton(onClick = {
                    java.io.File(context.filesDir, ExitReasons.CRASH_FILE).delete()
                    crashText = null
                }) { Text(stringResource(R.string.action_dismiss)) }
            },
        )
    }
}

private val ExitKind.title: Int
    get() =
        when (this) {
            ExitKind.DRIVER_CRASH -> R.string.exit_driver_crash_title
            ExitKind.NATIVE_CRASH -> R.string.exit_native_crash_title
            ExitKind.NOT_RESPONDING -> R.string.exit_not_responding_title
            ExitKind.LOW_MEMORY -> R.string.exit_low_memory_title
            ExitKind.SYSTEM_KILL -> R.string.exit_system_kill_title
        }

private val ExitKind.body: Int
    get() =
        when (this) {
            ExitKind.DRIVER_CRASH -> R.string.exit_driver_crash_body
            ExitKind.NATIVE_CRASH -> R.string.exit_native_crash_body
            ExitKind.NOT_RESPONDING -> R.string.exit_not_responding_body
            ExitKind.LOW_MEMORY -> R.string.exit_low_memory_body
            ExitKind.SYSTEM_KILL -> R.string.exit_system_kill_body
        }

@Composable
private fun AppContent(
    tourViewModel: TourViewModel,
    stageSurface: StageSurfaceController,
) {
    val viewModel: PlayerViewModel = geodeViewModel()
    val settingsViewModel: SettingsViewModel = geodeViewModel()
    val paywallViewModel: PaywallViewModel = geodeViewModel()
    val context = LocalContext.current
    // A cast to a TV or a browser carries this stage's own frames (core/viz/frame/CastTee), not a second render;
    // Record copies them too. Attach synchronously before any binding reads controller.stage; the native host has
    // already replayed any window callback that arrived while this retained Stage was being created.
    val liveStage = rememberLiveStage(geodeViewModel<StudioViewModel>()::attachRecordStage)
    remember(stageSurface, liveStage) {
        stageSurface.attach(liveStage)
        liveStage
    }
    DisposableEffect(stageSurface, liveStage) {
        onDispose { stageSurface.detach(liveStage) }
    }
    val visualizerView = stageSurface
    val general by settingsViewModel.general.collectAsStateWithLifecycle()
    val onboarding by settingsViewModel.appState.collectAsStateWithLifecycle()
    val visualsSettings by settingsViewModel.visuals.collectAsStateWithLifecycle()
    ConnectedDisplayWatch()
    val appState = rememberGeodeAppState()
    // Read on IO: at cold start this is the first touch of the general prefs file, and a
    // SharedPreferences read blocks until the whole file has been parsed. Null until it lands,
    // and nothing below that depends on it (the notice, setup, the intro) draws until then.
    val bootAnimEnabled by produceState<Boolean?>(null) {
        value = withContext(Dispatchers.IO) { BootAnimationStore(context.geodeContainer.prefsFiles.general).load() }
    }
    ReportDrawnWhen { bootAnimEnabled != null && settingsViewModel.userDataLoaded.value }
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    val external by viewModel.externalAudio.collectAsStateWithLifecycle()
    val playing = external.driven?.playing ?: state.isPlaying
    PaywallTasteSignals(
        paywallViewModel,
        onVisuals = appState.dest == GeodeDestination.VISUALS,
        playing = playing,
        trackUri = state.trackUri,
    )
    // While another app is the source, the mini player names its track (its session's), not the paused player's.
    val foreign = external.active
    val foreignArt = external.driven?.art
    val foreignArtwork = remember(foreignArt) { foreignArt?.asImageBitmap() }
    val miniTitle =
        if (foreign) {
            external.driven?.title?.ifBlank { null } ?: stringResource(R.string.title_whatever_is_playing)
        } else {
            state.title
        }
    val miniArtist = if (foreign) external.driven?.artist else state.artist
    val miniDurationMs = if (foreign) external.driven?.durationMs ?: 0L else state.durationMs
    // Not delegated: only the mini player's seek bar and progress line read .value, in their own scope.
    val position = viewModel.positionMs.collectAsStateWithLifecycle()
    // PiP is the user-enabled background window and takes precedence over a connected-display Presentation.
    val inPip = VisualizerPipCoordinator.inPictureInPicture || VisualizerPipCoordinator.transitioningToPip
    val proGate by paywallViewModel.gate.collectAsStateWithLifecycle()
    val secondScreen =
        if (inPip) {
            null
        } else {
            ConnectedDisplays.target(wanted = visualsSettings.secondScreen, entitled = proGate.allows(ProFeature.CAST))
        }
    val onSecondScreen = secondScreen != null
    secondScreen?.let { SecondScreenCanvas(it, visualizerView) }
    StageRunEffect(visualizerView, onSecondScreen, viewModel::onDirectorStyleMoment)
    // The Visuals screen's bounds, in root pixels. The one StageView is hosted once below and
    // laid out there, so leaving Visuals hides it rather than detaching it (VisualizerCanvasHost).
    val visualsBounds = remember { mutableStateOf(IntRect.Zero) }

    // The stage's surface casts the app's one frame-rate vote; the window and Compose cast none.
    VisualizerEngineBindings(viewModel, visualizerView)
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    // The accent follows the visual: the middle of its palette's hues.
    // Derived, so the root recomposes when the accent changes, not on every Customize slider tick.
    val accentTarget by remember {
        derivedStateOf {
            val viz = vizState.value
            paletteAccent(viz.params.paletteBase, viz.params.paletteRange)
        }
    }
    // Outside the theme, so the motion scheme is built here from the same switches the theme reads.
    // Android's "Remove animations" alone (data/SystemMotion, #336); the paywall below reads it too.
    val reducedMotion = rememberSystemReducedMotion()
    val motion = geodeMotionScheme(reducedMotion)
    // Player is home: Back from any other tab goes there, previewed by the gesture (#557). Composed
    // before the theme and every screen, so their own back handlers, registered later, win first.
    val backToPlayer = rememberBackToPlayer(appState, motion)
    // The mini player (and on Visuals the tab bar and stage icons) wakes on a new screen or track.
    // A PiP window shows the visual alone (the sheet and the chrome hidden) until it closes.
    val tour by tourViewModel.uiState.collectAsStateWithLifecycle()
    // A pointer lights real controls, so the ones that fade stay lit while it is up.
    // Its sleep timer waits while the boot intro or a first-run page covers the shell.
    val shellCovered = (bootAnimEnabled != false && !appState.bootDone) || !onboarding.safetyAcknowledged || !onboarding.setupDone
    val chrome = rememberShellChrome(general.miniPlayerFadeSeconds, inPip, tour.step != null, shellCovered, appState.dest, miniTitle)
    JankState("Tab", appState.dest.name)
    JankState("Playing", if (playing) "playing" else null)
    val dockHeight = remember { mutableStateOf(0.dp) }
    val visualsReserve = remember { Animatable(0.dp, Dp.VectorConverter) }
    LaunchedEffect(motion) {
        val spec = motion.defaultSpatialSpec<Dp>()
        snapshotFlow { dockHeight.value }.collectLatest { visualsReserve.animateTo(it, spec) }
    }
    CrystalMaterialTheme(general = general, accentSource = accentTarget) {
        val miniPlayer: @Composable (Modifier) -> Unit = { modifier ->
            FloatingMiniPlayer(
                title = miniTitle,
                artist = miniArtist,
                artworkUri = if (foreign) null else viewModel.currentTrackUri(),
                artwork = foreignArtwork,
                isPlaying = playing,
                positionMs = { position.value },
                durationMs = miniDurationMs,
                onSeek = viewModel::seekTo,
                onOpenLibrary = { appState.navigateTo(GeodeDestination.LIBRARY) },
                onOpenPlayer = { appState.navigateTo(GeodeDestination.PLAYER) },
                onHide = chrome::hide,
                onPlayPause = viewModel::togglePlayPause,
                onNext = viewModel::next,
                onPrevious = if (general.miniPlayerPrevious) viewModel::previous else null,
                modifier = modifier,
            )
        }
        val dockedPlayer: @Composable (Modifier) -> Unit = { modifier ->
            DockedMiniPlayer(
                title = miniTitle,
                isPlaying = playing,
                progress = { if (miniDurationMs > 0) position.value / miniDurationMs.toFloat() else 0f },
                onOpenLibrary = { appState.navigateTo(GeodeDestination.LIBRARY) },
                onOpenPlayer = { appState.navigateTo(GeodeDestination.PLAYER) },
                onHide = chrome::hide,
                onPrevious = viewModel::previous,
                onPlayPause = viewModel::togglePlayPause,
                onNext = viewModel::next,
                modifier = modifier,
            )
        }
        // Remembered: a fresh list each recomposition would recompose the tab bar and rail with it.
        val navLabels = GeodeDestination.entries.map { stringResource(it.labelRes) }
        val navEntries =
            remember(navLabels) {
                GeodeDestination.entries.mapIndexed { i, destination ->
                    NavEntry(destination, DockItem(navLabels[i], destination.icon, destination.tourSpot))
                }
            }
        // Keyed by destination, not by position: rotating swaps the bar layout for the rail
        // layout, which would otherwise drop every screen's saved tab and scroll state.
        val destinationState = rememberSaveableStateHolder()
        val destinationContent: @Composable (twoPane: Boolean) -> Unit = { twoPane ->
            // The tab fades toward Player as a back gesture travels (rememberBackToPlayer); the banner
            // stays lit, since it belongs to playback, not to the tab.
            if (!inPip) {
                Column {
                    PlaybackNoticeBanner(viewModel)
                    CaptureNoticeBanner(viewModel)
                }
            }
            Box(Modifier.graphicsLayer { alpha = 1f - BACK_TO_PLAYER_FADE * backToPlayer() }) {
                destinationState.SaveableStateProvider(appState.dest.name) {
                    when (appState.dest) {
                        GeodeDestination.PLAYER ->
                            PlayerScreen(
                                viewModel,
                                onOpenSearch = appState::openSearch,
                                // The old live view is gone (owner): this opens Visuals, whose full screen is the sheet hidden.
                                onExpand = { appState.navigateTo(GeodeDestination.VISUALS) },
                                onOpenLibrary = { appState.navigateTo(GeodeDestination.LIBRARY) },
                                showTimeLeft = general.showTimeLeft,
                                showAbLoop = general.showAbLoop,
                            )
                        GeodeDestination.LIBRARY ->
                            if (twoPane) {
                                Row(Modifier.fillMaxSize()) {
                                    Box(Modifier.weight(1f)) {
                                        LibraryScreen(
                                            onOpenFolders = appState::openSettingsFolders,
                                            onOpenVisuals = { appState.navigateTo(GeodeDestination.VISUALS) },
                                        )
                                    }
                                    VerticalDivider()
                                    Box(Modifier.weight(1f)) {
                                        PlayerScreen(
                                            viewModel,
                                            onOpenSearch = appState::openSearch,
                                            onExpand = { appState.navigateTo(GeodeDestination.VISUALS) },
                                            onOpenLibrary = null,
                                            showTimeLeft = general.showTimeLeft,
                                            showAbLoop = general.showAbLoop,
                                        )
                                    }
                                }
                            } else {
                                LibraryScreen(
                                    onOpenFolders = appState::openSettingsFolders,
                                    onOpenVisuals = { appState.navigateTo(GeodeDestination.VISUALS) },
                                )
                            }
                        GeodeDestination.VISUALS ->
                            // The visual fills Visuals, so these bounds are the PiP window's source rect and aspect,
                            // and where the shell lays the visual out.
                            Box(
                                Modifier.fillMaxSize().onGloballyPositioned {
                                    VisualizerPipCoordinator.canvasBoundsPx = it.windowRect()
                                    visualsBounds.value = it.boundsInRoot().roundToIntRect()
                                },
                            ) {
                                VisualsHub(
                                    viewModel,
                                    visualizerView,
                                    chrome = chrome,
                                    bottomReserve = { visualsReserve.value },
                                    // The glass slider (Visuals quick settings) tunes only the sheet over the visual, so the change shows.
                                    sheetOpacity = general.barOpacity,
                                    onOpenStudioRender = appState::openStudioRender,
                                    pip = inPip,
                                    requestedPage = appState.visualsPageRequest,
                                    onRequestedPageShown = { appState.visualsPageRequest = null },
                                )
                            }
                        GeodeDestination.STUDIO ->
                            StudioHub(
                                viewModel,
                                visualizerView,
                                appState.studioSection,
                                onSection = { appState.studioSection = it },
                            )
                        GeodeDestination.SETTINGS ->
                            SettingsScreen(
                                viewModel,
                                requestedGroup = appState.settingsGroupRequest,
                                onRequestedGroupShown = { appState.settingsGroupRequest = null },
                                onOpenStudioRender = appState::openStudioRender,
                                onPlayTutorial = tourViewModel::replay,
                                onResetTutorials = tourViewModel::reset,
                            )
                    }
                }
            }
        }
        // Transparent wherever Visuals draws nothing: GameActivity's native surface supplies the picture.
        Box(Modifier.fillMaxSize()) {
            val sizeClass = currentWindowAdaptiveInfo().windowSizeClass
            // Two panes only where both get a usable width and the Player pane can show more than
            // its artwork: from 840dp, and not on a short landscape phone. A foldable or a phone on
            // its side (600-839dp) gets the rail with one pane.
            val twoPane =
                sizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND) &&
                    sizeClass.isHeightAtLeastBreakpoint(WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND)
            // Onboarding and the safety notice draw in this window, over the shell. Hiding the shell
            // from accessibility keeps TalkBack from swiping into the app beneath. (The tour is a
            // Dialog, a window of its own, so it needs no such help.)
            val overlayUp = (bootAnimEnabled == false || appState.bootDone) && (!onboarding.safetyAcknowledged || !onboarding.setupDone)
            val television = LocalTelevision.current
            Box(
                Modifier
                    .fillMaxSize()
                    .then(if (overlayUp) Modifier.clearAndSetSemantics { } else Modifier)
                    .then(if (television) Modifier.remoteKeepsChromeAwake(chrome, appState) else Modifier),
            ) {
                // Drawn first, so every screen draws over it; Visuals draws nothing behind its stage,
                // so the visual shows there. The one StageView has one parent: the second screen
                // holds it while it is on, and this host steps aside.
                if (!onSecondScreen) {
                    // While a cast streams, the stage keeps drawing on every tab: the stream is its frames.
                    val casting by CastMirror.streaming.collectAsStateWithLifecycle()
                    VisualizerCanvasHost(
                        visualizerView,
                        shown = appState.dest == GeodeDestination.VISUALS,
                        bounds = visualsBounds,
                        keepDrawing = casting,
                    )
                }
                // A TV always gets the rail: the bar's swipes and floating dock are a phone's.
                if (!television && !sizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)) {
                    AppShellCompact(
                        navEntries = navEntries,
                        appState = appState,
                        chrome = chrome,
                        hasMedia = state.hasMedia,
                        pip = inPip,
                        miniPlayer = miniPlayer,
                        dockedPlayer = dockedPlayer,
                        onDock = { dockHeight.value = it },
                        tabLabels = general.tabLabels,
                        content = { destinationContent(false) },
                    )
                } else {
                    // The Player pane beside Library already has the transport.
                    val playerPaneShown = twoPane && appState.dest == GeodeDestination.LIBRARY
                    AppShellExpanded(
                        navEntries = navEntries,
                        appState = appState,
                        chrome = chrome,
                        showMiniPlayer = state.hasMedia && !appState.onPlayer && !playerPaneShown,
                        pip = inPip,
                        centerRail = sizeClass.isHeightAtLeastBreakpoint(WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND),
                        television = television,
                        miniPlayer = miniPlayer,
                        onDock = { dockHeight.value = it },
                        content = { destinationContent(twoPane) },
                    )
                }
                if (appState.searching) {
                    SearchScreen(viewModel, onClose = appState::closeSearch)
                }
            }
            CrashReportDialog()
            // Read by GeodeGameActivity to decide whether leaving the app should be treated as "enter
            // PiP" at all: only Visuals shows the visual, and every other screen has nothing worth
            // shrinking into a window. Not while a connected display holds the visual either: this
            // phone then shows Visuals without it, and a PiP window of that would carry nothing.
            val visualShowing = appState.dest == GeodeDestination.VISUALS && !onSecondScreen
            LaunchedEffect(visualShowing) {
                VisualizerPipCoordinator.visualizerShowing = visualShowing
            }
            // Keeps the platform's own auto-enter flag (API 31+) and the PiP window's play/pause
            // remote action in step with what is actually true.
            LaunchedEffect(general.autoEnterPip, state.isPlaying, visualShowing, ConnectedDisplays.presenting) {
                context.findGeodeGameActivity()?.refreshPipParams()
            }
            // The aspect ratio and the source rect hint follow the canvas: after first layout, a
            // rotation or a window resize (a snapshotFlow, so a bounds change never recomposes AppRoot).
            LaunchedEffect(Unit) {
                snapshotFlow { VisualizerPipCoordinator.canvasBoundsPx }
                    .collect { context.findGeodeGameActivity()?.refreshPipParams() }
            }
            if ((bootAnimEnabled == false || appState.bootDone) && !onboarding.safetyAcknowledged) {
                SafetyConsent(
                    onAcknowledge = { settingsViewModel.updateAppState { s -> s.copy(safetyAcknowledged = true) } },
                )
            } else if ((bootAnimEnabled == false || appState.bootDone) && !onboarding.setupDone) {
                // Setup runs only after the notice is acknowledged, and only until it is done.
                FirstRunGate(
                    onDone = {
                        settingsViewModel.updateAppState { s -> s.copy(setupDone = true) }
                        appState.navigateTo(GeodeDestination.PLAYER)
                        // No Pro offer here: it waits for a taste of the app (pro/PaywallPrompts).
                    },
                )
            }
            // Held back while the boot intro, the notice, setup, the paywall or a PiP window is up;
            // TourHost adds a permission rationale or a system dialog over the app.
            val paywall by paywallViewModel.uiState.collectAsStateWithLifecycle()
            TourHost(
                viewModel = tourViewModel,
                state = tour,
                place = appState.dest.tourPlace,
                playing = state.isPlaying,
                cover =
                    TourCover(
                        firstRun = overlayUp || (bootAnimEnabled != false && !appState.bootDone),
                        paywall = paywall.visible,
                        pip = inPip,
                    ),
                onNavigate = { showTourScreen(it, appState) },
            )
            AutoModeProChip(paywallViewModel, onVisuals = appState.dest == GeodeDestination.VISUALS)
            // Drawn while the pref is still loading too (null): BootIntro opens on the splash's
            // last frame, so it covers that gap instead of letting the app flash through. If the
            // pref then lands false, it ends there, just as the splash would have.
            if (bootAnimEnabled != false && !appState.bootDone) {
                BootIntro(onDone = { appState.bootDone = true })
            }
            RecordSaveHost()
            PaywallHost(reducedMotion = reducedMotion)
            AccountHost()
            CastHost()
            SharedLinkConfirm()
            AudioFileOpened(appState)
        }
    }
}

/**
 * The phone shell. Every screen fills the window; the mini player and the tab bar float over the
 * bottom of it as one slab of matte glass ([DockSlab] around [FloatingMiniPlayer] and
 * [FloatingTabBar]), inset from the edges.
 *
 * The mini player fades on every screen ([ShellChromeState]); asleep, a small handle pill keeps
 * its place. On Visuals the visual takes the whole window: the tab bar fades with the mini player
 * there and no handle stays, since a tap at the bottom of the visual brings both back. The other
 * screens keep the tab bar and are padded above it, so a list never ends under the glass.
 * [onDock] reports the tab bar's place in the dock, which the Visuals options stand on; on Visuals
 * the mini player is docked to those options instead ([LocalDockedMiniPlayer]).
 */
@Composable
private fun AppShellCompact(
    navEntries: List<NavEntry>,
    appState: GeodeAppState,
    chrome: ShellChromeState,
    hasMedia: Boolean,
    pip: Boolean,
    miniPlayer: @Composable (Modifier) -> Unit,
    dockedPlayer: @Composable (Modifier) -> Unit,
    onDock: (Dp) -> Unit,
    tabLabels: TabLabels,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    // From the motion scheme, so "Remove animations" makes the dock appear without moving.
    val dockFade = LocalGeodeMotion.current.defaultEffectsSpec<Float>()
    val dockSize = LocalGeodeMotion.current.defaultSpatialSpec<IntSize>()
    val onVisuals = appState.dest == GeodeDestination.VISUALS
    val showsPlayer = hasMedia && !appState.onPlayer
    var barHeight by remember { mutableStateOf(0.dp) }
    val tabItems = remember(navEntries) { navEntries.map { it.item } }
    var dockDrawn by remember { mutableStateOf(0.dp) }
    Box(Modifier.fillMaxSize()) {
        val navInset = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
        // The dock as drawn (the tab bar, and the mini player or its handle above it), measured
        // every frame of their expand and shrink: the screen above moves up with the mini player
        // instead of being covered by it (owner: no overlap), and never jumps. Never less than the
        // bar's own place, so the first frame, before the dock is measured, is not padded short.
        // A provider, not a value: dockDrawn changes every frame of the mini player's expand and
        // shrink, so it is read in the layout phase only (dockBottomPadding, DockInsets, and Player
        // through LocalDockReserve).
        val bottom: () -> Dp = { maxOf(dockDrawn, navInset + barHeight + DOCK_GAP) + DOCK_GAP }
        val latestBottom by rememberUpdatedState(bottom)
        val dockInsets = remember { DockInsets { latestBottom() } }
        // What the Visuals options stand on: the tab bar's place, whether or not the bar is showing,
        // so the sheet never slides as the dock fades (owner: less twitchy). The mini player is not
        // in it there: Visuals docks it to the options (LocalDockedMiniPlayer).
        val dock = navInset + barHeight + DOCK_GAP
        LaunchedEffect(dock) { onDock(dock) }
        // Player scrolls under the glass and takes the reserve as content padding
        // (LocalDockReserve), so its transport is never cut hard above the bar; the other screens
        // are padded above it. The reserve is consumed as an inset, so imePadding below adds only
        // what the keyboard rises past it instead of counting the bottom twice.
        val padsItself = appState.onPlayer
        Box(
            Modifier
                .fillMaxSize()
                .then(
                    if (onVisuals) {
                        Modifier
                    } else {
                        Modifier
                            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
                            .dockBottomPadding { if (padsItself) 0.dp else latestBottom() }
                            .consumeWindowInsets(dockInsets)
                            .imePadding()
                    },
                ),
        ) {
            CompositionLocalProvider(
                LocalDockReserve provides { if (padsItself) latestBottom() else 0.dp },
                LocalDockedMiniPlayer provides if (onVisuals && showsPlayer && !pip) dockedPlayer else null,
            ) { content() }
        }
        // A PiP window is the visual alone.
        if (pip) return@Box
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                // Any touch in the dock restarts its sleep timer, so it never fades under a
                // finger on its way to a tab (it used to vanish before a second tap could land).
                .restartsSleepTimer(chrome)
                .onSizeChanged { dockDrawn = with(density) { it.height.toDp() } }
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                .navigationBarsPadding()
                .padding(horizontal = GeodeSpacing.EdgeInset)
                .padding(bottom = DOCK_GAP),
        ) {
            // Asleep, the player leaves a handle above the slab. It and the card trade places on one
            // spring, so the dock's height (and the screen's padding) moves once, smoothly.
            AnimatedVisibility(!onVisuals, enter = fadeIn(dockFade), exit = fadeOut(dockFade)) {
                AnimatedVisibility(
                    showsPlayer && !chrome.awake,
                    enter = fadeIn(dockFade) + expandVertically(dockSize),
                    exit = fadeOut(dockFade) + shrinkVertically(dockSize),
                ) {
                    Box(Modifier.padding(bottom = GeodeSpacing.S)) { MiniPlayerHandle(onWake = chrome::wake) }
                }
            }
            // With the player docked on Visuals the options' glass runs down behind the bar
            // (VisualsHub), so sheet, player and tabs are one slab there too.
            val onOptionsGlass = onVisuals && showsPlayer
            // The slab only ever fades in place: on Visuals it stays while the options are up (they
            // stand on it, the player docked to them) and otherwise fades with the docked player;
            // on the options' glass it also goes when a drop-in fades them out. Elsewhere it is
            // always there.
            val slabShown =
                when {
                    !onVisuals -> true
                    onOptionsGlass && chrome.optionsHidden -> false
                    else -> chrome.awake || chrome.docked
                }
            AnimatedVisibility(
                slabShown,
                enter = fadeIn(dockFade),
                exit = fadeOut(dockFade),
            ) {
                DockSlab(
                    joined = !onVisuals && showsPlayer && chrome.awake,
                    barHeight = barHeight,
                    glass = !onOptionsGlass,
                ) {
                    // Into and out of Visuals the floating player only fades, at its full size and in
                    // place, while the docked one fades in over the same spot: one player changing
                    // shape, not a card that shrinks into the tab bar (owner: it read as loose).
                    AnimatedVisibility(!onVisuals, enter = fadeIn(dockFade), exit = fadeOut(dockFade)) {
                        AnimatedVisibility(
                            showsPlayer && chrome.awake,
                            enter = fadeIn(dockFade) + expandVertically(dockSize),
                            exit = fadeOut(dockFade) + shrinkVertically(dockSize),
                        ) {
                            miniPlayer(Modifier)
                        }
                    }
                    FloatingTabBar(
                        items = tabItems,
                        // A destination can be hidden while still being the current one — reaching
                        // Studio from a track menu, say. Fall back to the first tab rather than -1.
                        selected = navEntries.indexOfFirst { it.destination == appState.dest }.coerceAtLeast(0),
                        onSelect = { appState.navigateTo(navEntries[it].destination) },
                        labels = tabLabels,
                        modifier =
                            Modifier.onSizeChanged {
                                if (it.height > 0) {
                                    barHeight = with(density) { it.height.toDp() }
                                    chrome.tabBarHeightPx = it.height
                                }
                            },
                    )
                }
            }
        }
    }
}

/**
 * The wide shell: the navigation rail at the side, the screen beside it, and the floating mini
 * player over the bottom of the screen, fading like the phone's ([AppShellCompact]).
 */
@Composable
private fun AppShellExpanded(
    navEntries: List<NavEntry>,
    appState: GeodeAppState,
    chrome: ShellChromeState,
    showMiniPlayer: Boolean,
    pip: Boolean,
    centerRail: Boolean,
    television: Boolean,
    miniPlayer: @Composable (Modifier) -> Unit,
    onDock: (Dp) -> Unit,
    content: @Composable () -> Unit,
) {
    val density = LocalDensity.current
    // From the motion scheme, so "Remove animations" makes the dock appear without moving.
    val dockFade = LocalGeodeMotion.current.defaultEffectsSpec<Float>()
    val dockSize = LocalGeodeMotion.current.defaultSpatialSpec<IntSize>()
    val onVisuals = appState.dest == GeodeDestination.VISUALS
    // safeDrawing rather than the status and navigation bars alone: in landscape the display
    // cutout sits on a side edge, where it would cover the rail or the content's far edge. It
    // includes the keyboard too, so a focused field stays above it. Visuals is the exception: its
    // canvas draws edge to edge behind the bars and the cutout, and only the rail, the stage
    // controls, the options and the dock take the insets themselves (#864).
    val railInsets = WindowInsets.safeDrawing.only(WindowInsetsSides.Start + WindowInsetsSides.Vertical)
    // On a TV the rail and every screen but Visuals keep inside the overscan margins (TV-OV).
    val overscan = Modifier.padding(horizontal = TelevisionSafeArea.Horizontal, vertical = TelevisionSafeArea.Vertical)
    Row(
        Modifier
            .fillMaxSize()
            .then(if (onVisuals) Modifier else Modifier.safeDrawingPadding())
            .then(if (television && !onVisuals) overscan else Modifier),
    ) {
        // A PiP window is the visual alone, with no rail beside it.
        if (!pip) {
            Box(
                if (onVisuals) {
                    Modifier
                        .windowInsetsPadding(railInsets)
                        .then(
                            if (television) {
                                Modifier.padding(
                                    start = TelevisionSafeArea.Horizontal,
                                    top = TelevisionSafeArea.Vertical,
                                    bottom = TelevisionSafeArea.Vertical,
                                )
                            } else {
                                Modifier
                            },
                        )
                } else {
                    Modifier
                },
            ) {
                NavRail(navEntries, appState, centerRail)
            }
        }
        // The rail took the start edge's inset, so the controls beside it must not take it again.
        val besideRail =
            if (onVisuals && !pip) Modifier.consumeWindowInsets(WindowInsets.safeDrawing.only(WindowInsetsSides.Start)) else Modifier
        Box(Modifier.weight(1f).fillMaxHeight().then(besideRail)) {
            var dockDrawn by remember { mutableStateOf(0.dp) }
            // Visuals is the visual under its own options; every other screen ends above the player.
            Box(Modifier.fillMaxSize().dockBottomPadding { if (onVisuals) 0.dp else dockDrawn }) { content() }
            Column(
                Modifier
                    .align(Alignment.BottomCenter)
                    .widthIn(max = MINI_PLAYER_MAX_WIDTH)
                    .fillMaxWidth()
                    .onSizeChanged {
                        dockDrawn = with(density) { it.height.toDp() }
                        onDock(dockDrawn)
                    }.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.End + WindowInsetsSides.Bottom))
                    .padding(GeodeSpacing.EdgeInset),
            ) {
                AnimatedVisibility(
                    showMiniPlayer && chrome.awake,
                    enter = fadeIn(dockFade) + expandVertically(dockSize),
                    exit = fadeOut(dockFade) + shrinkVertically(dockSize),
                ) {
                    // No tab bar under it here (the rail has the tabs), so it is a card of its own.
                    miniPlayer(Modifier.floatingGlass())
                }
                AnimatedVisibility(
                    showMiniPlayer && !chrome.awake && !onVisuals,
                    enter = fadeIn(dockFade) + expandVertically(dockSize),
                    exit = fadeOut(dockFade) + shrinkVertically(dockSize),
                ) {
                    MiniPlayerHandle(onWake = chrome::wake)
                }
            }
        }
    }
}

/** The standard M3 navigation rail, on the plain canvas: no glass, no glow. */
@Composable
private fun NavRail(
    navEntries: List<NavEntry>,
    appState: GeodeAppState,
    centerRail: Boolean,
) {
    NavigationRail(containerColor = Color.Transparent) {
        if (centerRail) Spacer(Modifier.weight(1f))
        navEntries.forEach { (destination, item) ->
            val selected = appState.dest == destination
            NavigationRailItem(
                selected = selected,
                modifier = item.tour?.let { Modifier.tourTarget(it) } ?: Modifier,
                onClick = { appState.navigateTo(destination) },
                // The label below names the item; a description on the icon reads it twice.
                icon = { StoneIconArt(item.icon, null, selected = selected) },
                label = { Text(item.label, style = MaterialTheme.typography.labelSmall) },
            )
        }
        if (centerRail) Spacer(Modifier.weight(1f))
    }
}

/** The accent a palette gives, from native (`geode_colour_palette_accent`); [VisualAccent.Fallback] when it gives no colour. */
private fun paletteAccent(
    base: Float,
    range: Float,
): Color {
    val rgb = PaletteNative.colourPaletteAccent(base, range)
    return if (rgb < 0) VisualAccent.Fallback else Color(0xFF000000.toInt() or rgb)
}

/** Bottom padding whose size is read when the layout runs, so a value that changes every frame never recomposes. */
internal fun Modifier.dockBottomPadding(bottom: () -> Dp): Modifier =
    layout { measurable, constraints ->
        val pad = bottom().roundToPx()
        val placeable = measurable.measure(constraints.offset(vertical = -pad))
        layout(placeable.width, constraints.constrainHeight(placeable.height + pad)) { placeable.place(0, 0) }
    }

/** The dock's bottom as window insets to consume, read lazily so its changes stay out of composition. */
private class DockInsets(
    private val bottom: () -> Dp,
) : WindowInsets {
    override fun getLeft(
        density: Density,
        layoutDirection: LayoutDirection,
    ) = 0

    override fun getTop(density: Density) = 0

    override fun getRight(
        density: Density,
        layoutDirection: LayoutDirection,
    ) = 0

    override fun getBottom(density: Density) = with(density) { bottom().roundToPx() }
}

/**
 * On a TV the remote is the only touch the chrome gets, so a key press counts as one: off Visuals
 * it wakes the mini player (a focused button inside it would otherwise vanish under the remote);
 * on Visuals it only keeps an awake chrome awake, as a touch in the dock does, so stepping styles
 * with the remote never brings the stage icons back unasked. Watched on the preview pass and never
 * consumed, so the key still reaches whatever has focus.
 */
private fun Modifier.remoteKeepsChromeAwake(
    chrome: ShellChromeState,
    appState: GeodeAppState,
): Modifier =
    onPreviewKeyEvent { event ->
        if (event.type == KeyEventType.KeyDown) {
            if (appState.dest == GeodeDestination.VISUALS) chrome.touched() else chrome.wake()
        }
        false
    }

/** The gap between the floating dock and the screen's bottom edge, and between the screen and the dock. */
private val DOCK_GAP = 8.dp

/**
 * The bottom of a screen the floating dock covers, for a screen that scrolls under the glass and
 * pads its own content (Player); 0 for a screen the shell already pads above the dock. A provider
 * read in layout ([dockBottomPadding]): it changes every frame of the dock's expand and shrink.
 */
val LocalDockReserve = compositionLocalOf<() -> Dp> { { 0.dp } }

/**
 * The mini player docked to the Visuals options, provided by the phone shell while something is
 * playing; null elsewhere (the wide shell keeps its floating player), and Visuals then shows its
 * options alone.
 */
val LocalDockedMiniPlayer = compositionLocalOf<(@Composable (Modifier) -> Unit)?> { null }

/** How wide the floating mini player grows on a tablet before it stops. */
private val MINI_PLAYER_MAX_WIDTH = 640.dp

/**
 * Window-space bounds, not local: PictureInPictureParams.setSourceRectHint wants the same
 * coordinate space the platform draws the Activity's window in.
 */
private fun LayoutCoordinates.windowRect(): android.graphics.Rect {
    val bounds = boundsInWindow()
    return android.graphics.Rect(bounds.left.toInt(), bounds.top.toInt(), bounds.right.toInt(), bounds.bottom.toInt())
}

@Composable
fun SettingsScreen(
    viewModel: PlayerViewModel,
    requestedGroup: SettingsGroupKey? = null,
    onRequestedGroupShown: () -> Unit = {},
    onOpenStudioRender: () -> Unit,
    onPlayTutorial: (List<TourChapter>) -> Unit,
    onResetTutorials: () -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
        Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
            Text(
                stringResource(R.string.app_name),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            // Every top-level screen opens with its heading, the one TalkBack users jump between.
            Text(
                stringResource(R.string.nav_settings),
                Modifier.semantics { heading() },
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onBackground,
            )
        }
        AppSettingsTab(
            viewModel,
            requestedGroup = requestedGroup,
            onRequestedGroupShown = onRequestedGroupShown,
            onOpenStudioRender = onOpenStudioRender,
            onPlayTutorial = onPlayTutorial,
            onResetTutorials = onResetTutorials,
        )
    }
}

private fun showTourScreen(
    screen: TourNav,
    appState: GeodeAppState,
) {
    when (screen) {
        TourNav.LIBRARY -> appState.navigateTo(GeodeDestination.LIBRARY)
        TourNav.VISUALS -> appState.openVisualsPage(VisualsPage.STYLES)
        TourNav.CUSTOMIZE -> appState.openVisualsPage(VisualsPage.CUSTOMIZE)
        TourNav.STUDIO -> appState.openStudioRender()
    }
}

private val GeodeDestination.tourSpot: TourSpot?
    get() =
        when (this) {
            GeodeDestination.LIBRARY -> TourSpot.NAV_LIBRARY
            GeodeDestination.VISUALS -> TourSpot.NAV_VISUALS
            else -> null
        }

private val GeodeDestination.tourPlace: TourPlace
    get() =
        when (this) {
            GeodeDestination.LIBRARY -> TourPlace.LIBRARY
            GeodeDestination.VISUALS -> TourPlace.VISUALS
            else -> TourPlace.ELSEWHERE
        }

@Composable
private fun PlaybackNoticeBanner(viewModel: PlayerViewModel) {
    val notice by viewModel.playbackNotice.collectAsStateWithLifecycle()
    val message = notice ?: return
    NoticeBanner(
        message,
        action = stringResource(R.string.notice_dismiss),
        actionDescription = stringResource(R.string.notice_dismiss_description),
        onAction = viewModel::clearPlaybackNotice,
        onDismiss = viewModel::clearPlaybackNotice,
    )
}

/** What became of listening to other apps, said on whichever screen is open, with the tap that answers it. */
@Composable
private fun CaptureNoticeBanner(viewModel: PlayerViewModel) {
    val context = LocalContext.current
    // Composed with or without a notice: Android's consent answers this launcher after the banner is gone.
    val capture = rememberExternalCaptureLauncher(viewModel)
    val notice by viewModel.captureNotice.collectAsStateWithLifecycle()
    val shown = notice ?: return
    val settings = shown == CaptureNotice.Failed(CaptureFailure.PERMISSION)
    val message =
        when (shown) {
            is CaptureNotice.Ended -> captureEndedText(shown.reason)
            is CaptureNotice.Failed -> captureFailureText(shown.failure)
        }
    val action =
        when {
            shown is CaptureNotice.Ended -> R.string.capture_resume
            settings -> R.string.permission_open_settings
            else -> R.string.capture_try_again
        }
    NoticeBanner(
        stringResource(message),
        action = stringResource(action),
        actionDescription = null,
        onAction = {
            viewModel.clearCaptureNotice()
            if (settings) context.openAppSettings() else capture.start()
        },
        onDismiss = viewModel::clearCaptureNotice,
        dismissDescription = stringResource(R.string.capture_notice_dismiss_description),
    )
}

/** A message over the open tab that goes by itself once seen for a while, on a tap, or through its one [action]. */
@Composable
internal fun NoticeBanner(
    message: String,
    action: String,
    actionDescription: String?,
    onAction: () -> Unit,
    onDismiss: () -> Unit,
    dismissDescription: String? = null,
) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val currentOnDismiss by rememberUpdatedState(onDismiss)
    // Counted only while the app is in front: a notice raised behind the lock waits for the person to come back.
    LaunchedEffect(message, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            delay(NOTICE_VISIBLE_MS)
            currentOnDismiss()
        }
    }

    Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp)) {
        Row(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(MaterialTheme.colorScheme.errorContainer)
                    .clickable(onClickLabel = dismissDescription, onClick = onDismiss)
                    .semantics { liveRegion = LiveRegionMode.Polite }
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = message,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onErrorContainer,
                modifier = Modifier.weight(1f),
            )
            Spacer(Modifier.width(8.dp))
            Text(
                text = action,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onErrorContainer,
                modifier =
                    Modifier
                        .minimumInteractiveComponentSize()
                        .clickable(onClick = onAction)
                        .semantics { actionDescription?.let { contentDescription = it } }
                        .padding(8.dp),
            )
        }
    }
}

internal const val NOTICE_VISIBLE_MS = 8_000L

/**
 * What the taste milestone counts and waits for (`pro/PaywallPrompts`): time with Visuals on screen
 * and music playing while the app is in front, and the breaks in the music (a pause, the track
 * changing), where the one-time offer may open instead of mid-song.
 */
@Composable
private fun PaywallTasteSignals(
    viewModel: PaywallViewModel,
    onVisuals: Boolean,
    playing: Boolean,
    trackUri: String?,
) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val counting = onVisuals && playing
    LaunchedEffect(viewModel, counting) {
        while (counting) {
            delay(VISUALS_TICK_MS)
            if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) viewModel.onVisualsTime(VISUALS_TICK_MS)
        }
    }
    val playingNow by rememberUpdatedState(playing)
    val trackNow by rememberUpdatedState(trackUri)
    LaunchedEffect(viewModel) {
        var before: Pair<Boolean, String?>? = null
        snapshotFlow { playingNow to trackNow }.collect { now ->
            val prev = before
            before = now
            val paused = prev != null && prev.first && !now.first
            val changed = prev?.second != null && prev.second != now.second
            if (paused || changed) viewModel.onMusicBreak()
        }
    }
}

private const val VISUALS_TICK_MS = 1_000L

/**
 * Auto mode's free minute ran out on this song (`AutoDirectorStore.freeTasteEnded`): a chip on Visuals
 * says it goes on with Pro, and fades after [PRO_CHIP_MS] unless tapped, which opens the paywall.
 */
@Composable
private fun AutoModeProChip(
    paywallViewModel: PaywallViewModel,
    onVisuals: Boolean,
) {
    val context = LocalContext.current
    val director = remember { context.geodeContainer.autoDirector }
    val tasteEnded by director.freeTasteEnded.collectAsStateWithLifecycle()
    var shown by remember { mutableStateOf(false) }
    // Once per song: on the rise, not again on every visit to Visuals while it stays ended.
    LaunchedEffect(tasteEnded) {
        shown = tasteEnded
        if (shown) {
            delay(PRO_CHIP_MS)
            shown = false
        }
    }
    ProNoticeChip(
        visible = shown && onVisuals,
        text = stringResource(R.string.pro_chip_auto_mode),
        onClick = {
            shown = false
            paywallViewModel.open(PaywallTrigger.Feature(ProFeature.AUTO_DIRECTOR))
        },
    )
}

private const val PRO_CHIP_MS = 6_000L
