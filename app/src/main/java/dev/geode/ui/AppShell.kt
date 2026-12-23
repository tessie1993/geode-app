package dev.geode.ui

import androidx.activity.compose.ReportDrawnWhen
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.IntState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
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
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.theme.TelevisionSafeArea
import dev.geode.ui.theme.VisualAccent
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

/** How far a screen fades at the end of a back gesture's travel: still legible, clearly leaving. */
private const val BACK_FADE = 0.5f

/**
 * Back from any screen but Player goes to Player, the app's home (#557 point 6), or from Settings to the screen it
 * was opened from ([GeodeAppState.back]), and the gesture
 * previews it: the returned provider reads how far the back gesture has travelled (0..1), which the
 * shell turns into the screen's fade. While the finger moves the value follows it exactly; on completion
 * or cancel the value eases back to 0 on the
 * theme's effects spring ([GeodeMotionScheme.fastEffectsSpec]), so the next screen fades in from where the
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
 * a screen's own back (Looks' pages and full screen, Studio's tabs, a sheet) comes first. It is disabled on
 * Player, so Back there is the system's back-to-home, with the system's own preview.
 */
@Composable
private fun rememberBack(
    appState: GeodeAppState,
    motion: GeodeMotionScheme,
): () -> Float {
    val backState = rememberNavigationEventState(currentInfo = NavigationEventInfo.None)
    NavigationBackHandler(
        state = backState,
        isBackEnabled = !appState.onPlayer,
        onBackCompleted = appState::back,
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
        watching = appState.dest.showsVisual,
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
    val miniDurationMs = if (foreign) external.driven?.durationMs ?: 0L else state.durationMs
    // Not delegated: only the mini player's progress reads .value, where it is drawn.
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
    // The part of the window the screen on show leaves open for the visual, in root pixels: the Player's upper part,
    // Looks' band, all of it in full screen. The one StageView is hosted once below, behind it, so a screen
    // without one hides it rather than detaching it (VisualizerCanvasHost).
    val stageBounds = remember { mutableStateOf(IntRect.Zero) }
    val markStage =
        remember {
            Modifier.onGloballyPositioned { at ->
                stageBounds.value = at.boundsInRoot().roundToIntRect()
                VisualizerPipCoordinator.canvasBoundsPx = at.windowRect()
            }
        }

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
    // Composed before the theme and every screen, so their own back handlers, registered later, win first.
    val back = rememberBack(appState, motion)
    // The controls over the full-screen visual wake on entering it and on a new track.
    // A PiP window shows the visual alone until it closes.
    val tour by tourViewModel.uiState.collectAsStateWithLifecycle()
    // A pointer lights real controls, so the ones that fade stay lit while it is up.
    // Their sleep timer waits while the boot intro or a first-run page covers the shell.
    val shellCovered = (bootAnimEnabled != false && !appState.bootDone) || !onboarding.safetyAcknowledged || !onboarding.setupDone
    val chrome = rememberShellChrome(general.miniPlayerFadeSeconds, inPip, tour.step != null, shellCovered, appState.fullScreen, miniTitle)
    JankState("Tab", appState.dest.name)
    JankState("Playing", if (playing) "playing" else null)
    val sizeClass = currentWindowAdaptiveInfo().windowSizeClass
    // Two panes only where both get a usable width and the Player pane can show more than
    // its controls: from 840dp, and not on a short landscape phone. A foldable or a phone on
    // its side (600-839dp) gets the rail with one pane.
    val twoPane =
        sizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_EXPANDED_LOWER_BOUND) &&
            sizeClass.isHeightAtLeastBreakpoint(WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND)
    val television = LocalTelevision.current
    // A TV always gets the rail: a bar along the bottom is a phone's.
    val expanded = television || sizeClass.isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)
    val playerPane = expanded && twoPane && appState.dest == GeodeDestination.LIBRARY
    val stageShown = appState.dest.showsVisual || playerPane
    CrystalMaterialTheme(general = general, accentSource = accentTarget) {
        val sceneId by remember { derivedStateOf { vizState.value.sceneId } }
        val miniPlayer: @Composable (Modifier) -> Unit = { modifier ->
            MiniPlayer(
                title = miniTitle,
                subtitle = remember(sceneId) { sceneDisplayLabel(sceneId) },
                artworkUri = if (foreign) null else viewModel.currentTrackUri(),
                artwork = foreignArtwork,
                isPlaying = playing,
                positionMs = { position.value },
                durationMs = miniDurationMs,
                onOpenPlayer = { appState.navigateTo(GeodeDestination.PLAYER) },
                onPlayPause = viewModel::togglePlayPause,
                onNext = viewModel::next,
                onPrevious = if (general.miniPlayerPrevious) viewModel::previous else null,
                modifier = modifier.tourTarget(TourSpot.NAV_PLAYER),
            )
        }
        // Remembered: a fresh list each recomposition would recompose the tab bar and rail with it.
        val tabNames = GeodeTabs.map { stringResource(it.labelRes) }
        val tabs = remember(tabNames) { GeodeTabs.mapIndexed { i, dest -> ShellTab(tabNames[i], checkNotNull(dest.tab), dest.tourSpot) } }
        val looksNav =
            remember(appState) {
                LooksNav(
                    onFullScreen = appState::openFullScreen,
                    onLeaveFullScreen = appState::leaveFullScreen,
                    onShowOptions = appState::showLooks,
                    onOpenSearch = appState::openSearch,
                    onOpenSettings = appState::openSettings,
                )
            }
        val player: @Composable (besideLibrary: Boolean) -> Unit = { besideLibrary ->
            PlayerScreen(
                viewModel,
                stage = markStage,
                onOpenSearch = appState::openSearch,
                onFullScreen = appState::openFullScreen,
                onOpenSettings = appState::openSettings,
                onOpenLibrary = if (besideLibrary) null else ({ appState.navigateTo(GeodeDestination.LIBRARY) }),
                showTimeLeft = general.showTimeLeft,
                showAbLoop = general.showAbLoop,
            )
        }
        val library: @Composable () -> Unit = {
            LibraryScreen(
                onOpenFolders = appState::openSettingsFolders,
                onOpenVisuals = { appState.navigateTo(GeodeDestination.VISUALS) },
                onOpenSettings = appState::openSettings,
            )
        }
        // Keyed by destination, not by position: rotating swaps the bar layout for the rail
        // layout, which would otherwise drop every screen's saved tab and scroll state.
        val destinationState = rememberSaveableStateHolder()
        val destinationContent: @Composable () -> Unit = {
            // The screen fades as a back gesture travels (rememberBack); the notices stay lit, since they
            // belong to playback, not to the screen.
            Box(Modifier.graphicsLayer { alpha = 1f - BACK_FADE * back() }) {
                destinationState.SaveableStateProvider(appState.dest.name) {
                    when (appState.dest) {
                        GeodeDestination.PLAYER -> player(false)
                        GeodeDestination.LIBRARY ->
                            if (playerPane) {
                                Row(Modifier.fillMaxSize()) {
                                    Box(
                                        Modifier
                                            .weight(1f)
                                            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Vertical)),
                                    ) { library() }
                                    Box(Modifier.weight(1f)) { player(true) }
                                }
                            } else {
                                library()
                            }
                        GeodeDestination.VISUALS ->
                            VisualsHub(
                                viewModel,
                                visualizerView,
                                chrome = chrome,
                                fullScreen = appState.fullScreen,
                                nav = looksNav,
                                stage = markStage,
                                pip = inPip,
                                requestedPage = appState.visualsPageRequest,
                                onRequestedPageShown = { appState.visualsPageRequest = null },
                            )
                        GeodeDestination.SOUND -> SoundScreen(onOpenSettings = appState::openSettings)
                        GeodeDestination.STUDIO ->
                            StudioHub(
                                viewModel,
                                visualizerView,
                                appState.studioSection,
                                onSection = { appState.studioSection = it },
                                onOpenSettings = appState::openSettings,
                            )
                        GeodeDestination.SETTINGS ->
                            SettingsScreen(
                                viewModel,
                                onBack = appState::back,
                                requestedGroup = appState.settingsGroupRequest,
                                onRequestedGroupShown = { appState.settingsGroupRequest = null },
                                onOpenStudioRender = appState::openStudioRender,
                                onPlayTutorial = tourViewModel::replay,
                                onResetTutorials = tourViewModel::reset,
                            )
                    }
                }
            }
            if (!inPip) {
                Column(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))) {
                    PlaybackNoticeBanner(viewModel)
                    CaptureNoticeBanner(viewModel)
                }
                AppNotesHost(context.geodeContainer.notes, top = appState.fullScreen)
            }
            RecordNotes(onOpenMyVideos = appState::openMyVideos)
        }
        // Transparent where a screen leaves the visual open: GameActivity's native surface supplies the picture.
        Box(Modifier.fillMaxSize()) {
            // Onboarding and the safety notice draw in this window, over the shell. Hiding the shell
            // from accessibility keeps TalkBack from swiping into the app beneath. (The tour is a
            // Dialog, a window of its own, so it needs no such help.)
            val overlayUp = (bootAnimEnabled == false || appState.bootDone) && (!onboarding.safetyAcknowledged || !onboarding.setupDone)
            val ground = MaterialTheme.colorScheme.background
            Box(
                Modifier
                    .fillMaxSize()
                    .then(if (overlayUp) Modifier.clearAndSetSemantics { } else Modifier)
                    .then(if (television) Modifier.remoteKeepsChromeAwake(chrome) else Modifier),
            ) {
                // Drawn first, so every screen draws over it, and only its open part shows the visual.
                // The one StageView has one parent: the second screen
                // holds it while it is on, and this host steps aside.
                if (!onSecondScreen) {
                    // While a cast streams or a recording runs, the stage keeps drawing on every screen: both are
                    // made of its frames, so a hidden one would freeze the picture while the sound went on.
                    val casting by CastMirror.streaming.collectAsStateWithLifecycle()
                    val record by geodeViewModel<StudioViewModel>().recordState.collectAsStateWithLifecycle()
                    VisualizerCanvasHost(
                        visualizerView,
                        shown = stageShown,
                        bounds = stageBounds,
                        keepDrawing = casting || record.recording,
                    )
                }
                Box(Modifier.fillMaxSize().groundAround(ground, stageBounds, open = stageShown && !onSecondScreen)) {
                    // Full screen and a PiP window are the visual alone. The Player has its own transport.
                    val alone = appState.fullScreen || inPip
                    // So do the Player beside Library and Studio's preview.
                    val transport = appState.onPlayer || playerPane || appState.showsRender
                    val showMini = !alone && (state.hasMedia || foreign) && !transport
                    val edgeToEdge = stageShown
                    if (expanded) {
                        AppShellExpanded(
                            tabs = tabs,
                            appState = appState,
                            showTabs = !alone,
                            miniPlayer = miniPlayer.takeIf { showMini },
                            edgeToEdge = edgeToEdge,
                            centerRail = sizeClass.isHeightAtLeastBreakpoint(WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND),
                            television = television,
                            // On a TV the rail and every screen but Looks keep inside the overscan margins (TV-OV).
                            overscan = television && appState.dest != GeodeDestination.VISUALS,
                            tabLabels = general.tabLabels,
                            content = destinationContent,
                        )
                    } else {
                        AppShellCompact(
                            tabs = tabs,
                            appState = appState,
                            showTabs = !alone,
                            miniPlayer = miniPlayer.takeIf { showMini },
                            edgeToEdge = edgeToEdge,
                            tabLabels = general.tabLabels,
                            content = destinationContent,
                        )
                    }
                }
                if (appState.searching) {
                    SearchScreen(viewModel, onClose = appState::closeSearch)
                }
            }
            CrashReportDialog()
            // Read by GeodeGameActivity to decide whether leaving the app should be treated as "enter
            // PiP" at all: only Looks is the visual's own screen, and the others have nothing worth
            // shrinking into a window. Not while a connected display holds the visual either: this
            // phone then shows Looks without it, and a PiP window of that would carry nothing.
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
            AutoModeProChip(paywallViewModel, watching = appState.dest.showsVisual)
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
 * The phone shell: the screen, and under it the mini player ([MiniPlayer]) and the tab bar ([TabBar]) as two flat strips
 * down to the window's edge. A screen that shows the visual ([edgeToEdge]) runs up behind the status bar; the others
 * start under it. What the strips cover is consumed as insets, so a screen's own bottom padding and the keyboard's
 * never count it twice.
 */
@Composable
private fun AppShellCompact(
    tabs: List<ShellTab>,
    appState: GeodeAppState,
    showTabs: Boolean,
    miniPlayer: (@Composable (Modifier) -> Unit)?,
    edgeToEdge: Boolean,
    tabLabels: TabLabels,
    content: @Composable () -> Unit,
) {
    val strips = remember { mutableIntStateOf(0) }
    val covered = remember { BottomInset(strips) }
    Column(Modifier.fillMaxSize()) {
        Box(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .consumeWindowInsets(covered)
                .then(
                    if (edgeToEdge) {
                        Modifier
                    } else {
                        Modifier
                            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
                            .imePadding()
                    },
                ),
        ) { content() }
        Column(Modifier.fillMaxWidth().onSizeChanged { strips.intValue = it.height }) {
            miniPlayer?.invoke(Modifier)
            if (showTabs) {
                TabBar(
                    tabs,
                    selected = GeodeTabs.indexOf(appState.dest),
                    onSelect = { appState.navigateTo(GeodeTabs[it]) },
                    Modifier
                        .background(MaterialTheme.colorScheme.surfaceContainerLowest)
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))
                        .navigationBarsPadding(),
                    labels = tabLabels,
                )
            }
        }
    }
}

/**
 * The wide shell: the tabs down the side as a rail, the screen beside it, and the mini player along the bottom of the
 * screen. A screen that shows the visual ([edgeToEdge]) runs behind the bars and the display cutout (#864) and pads
 * its own controls.
 */
@Composable
private fun AppShellExpanded(
    tabs: List<ShellTab>,
    appState: GeodeAppState,
    showTabs: Boolean,
    miniPlayer: (@Composable (Modifier) -> Unit)?,
    edgeToEdge: Boolean,
    centerRail: Boolean,
    television: Boolean,
    overscan: Boolean,
    tabLabels: TabLabels,
    content: @Composable () -> Unit,
) {
    val strip = remember { mutableIntStateOf(0) }
    val covered = remember { BottomInset(strip) }
    // safeDrawing rather than the status and navigation bars alone: in landscape the display
    // cutout sits on a side edge, where it would cover the rail or the content's far edge.
    val railInsets = WindowInsets.safeDrawing.only(WindowInsetsSides.Start + WindowInsetsSides.Vertical)
    val farInsets = WindowInsets.safeDrawing.only(WindowInsetsSides.End + WindowInsetsSides.Bottom)
    Row(Modifier.fillMaxSize()) {
        if (showTabs) {
            Rail(
                tabs,
                appState,
                centerRail,
                tabLabels,
                Modifier
                    .background(MaterialTheme.colorScheme.surfaceContainerLowest)
                    .windowInsetsPadding(railInsets)
                    .then(
                        if (television) {
                            Modifier.padding(start = TelevisionSafeArea.Horizontal).padding(vertical = TelevisionSafeArea.Vertical)
                        } else {
                            Modifier
                        },
                    ),
            )
        }
        // The rail took the start edge's inset, so what is beside it must not take it again.
        Column(
            Modifier
                .weight(1f)
                .fillMaxHeight()
                .then(
                    if (showTabs) Modifier.consumeWindowInsets(WindowInsets.safeDrawing.only(WindowInsetsSides.Start)) else Modifier,
                ),
        ) {
            Box(
                Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .consumeWindowInsets(covered)
                    .then(if (edgeToEdge) Modifier else Modifier.safeDrawingPadding())
                    .then(
                        if (overscan) {
                            Modifier.padding(horizontal = TelevisionSafeArea.Horizontal, vertical = TelevisionSafeArea.Vertical)
                        } else {
                            Modifier
                        },
                    ),
            ) { content() }
            Box(
                Modifier
                    .fillMaxWidth()
                    .onSizeChanged { strip.intValue = it.height }
                    .background(MaterialTheme.colorScheme.surfaceContainer),
            ) {
                miniPlayer?.invoke(
                    Modifier
                        .windowInsetsPadding(farInsets)
                        .then(
                            if (television) {
                                Modifier.padding(end = TelevisionSafeArea.Horizontal, bottom = TelevisionSafeArea.Vertical)
                            } else {
                                Modifier
                            },
                        ),
                )
            }
        }
    }
}

/** The tabs down the side of a wide window. */
@Composable
private fun Rail(
    tabs: List<ShellTab>,
    appState: GeodeAppState,
    center: Boolean,
    labels: TabLabels,
    modifier: Modifier = Modifier,
) {
    val line = MaterialTheme.colorScheme.outlineVariant
    Column(
        modifier
            .width(RAIL_WIDTH)
            .fillMaxHeight()
            .drawBehind {
                val hair = 1.dp.toPx()
                val x = if (layoutDirection == LayoutDirection.Ltr) size.width - hair else 0f
                drawRect(line, Offset(x, 0f), Size(hair, size.height))
            }.verticalScroll(rememberScrollState())
            .selectableGroup(),
        verticalArrangement = if (center) Arrangement.Center else Arrangement.Top,
    ) {
        tabs.forEachIndexed { i, tab ->
            val on = GeodeTabs[i] == appState.dest
            ShellTabItem(
                tab,
                on,
                labels.shows(on, roomIsShort = false),
                { appState.navigateTo(GeodeTabs[i]) },
                Modifier.fillMaxWidth().padding(vertical = GeodeSpacing.XS),
            )
        }
    }
}

/**
 * The app's ground, painted everywhere but over [stage] while it is [open]: the native visual is behind this window
 * and shows through what is left unpainted. The bounds are read in the draw pass, so a stage that moves repaints
 * this and recomposes nothing.
 */
private fun Modifier.groundAround(
    ground: Color,
    stage: State<IntRect>,
    open: Boolean,
): Modifier =
    drawBehind {
        val hole = if (open) stage.value else IntRect.Zero
        if (hole.isEmpty) {
            drawRect(ground)
            return@drawBehind
        }
        val left = hole.left.toFloat()
        val top = hole.top.toFloat()
        val right = hole.right.toFloat()
        val bottom = hole.bottom.toFloat()
        drawRect(ground, Offset.Zero, Size(size.width, top.coerceAtLeast(0f)))
        drawRect(ground, Offset(0f, bottom), Size(size.width, (size.height - bottom).coerceAtLeast(0f)))
        drawRect(ground, Offset(0f, top), Size(left.coerceAtLeast(0f), bottom - top))
        drawRect(ground, Offset(right, top), Size((size.width - right).coerceAtLeast(0f), bottom - top))
    }

/** The accent a palette gives, from native (`geode_colour_palette_accent`); [VisualAccent.Fallback] when it gives no colour. */
private fun paletteAccent(
    base: Float,
    range: Float,
): Color {
    val rgb = PaletteNative.colourPaletteAccent(base, range)
    return if (rgb < 0) VisualAccent.Fallback else Color(0xFF000000.toInt() or rgb)
}

/** What the shell's strips cover at the bottom, as window insets to consume, read in layout so a change never recomposes. */
private class BottomInset(
    private val px: IntState,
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

    override fun getBottom(density: Density) = px.intValue
}

/**
 * On a TV the remote is the only touch the full-screen controls get, so a key press counts as one: it keeps awake
 * ones awake, as a touch on them does, and never brings sleeping ones back unasked, so stepping styles leaves the
 * visual alone. Watched on the preview pass and never consumed, so the key still reaches whatever has focus.
 */
private fun Modifier.remoteKeepsChromeAwake(chrome: ShellChromeState): Modifier =
    onPreviewKeyEvent { event ->
        if (event.type == KeyEventType.KeyDown) chrome.touched()
        false
    }

private val RAIL_WIDTH = 84.dp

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
    onBack: () -> Unit,
    requestedGroup: SettingsGroupKey? = null,
    onRequestedGroupShown: () -> Unit = {},
    onOpenStudioRender: () -> Unit,
    onPlayTutorial: (List<TourChapter>) -> Unit,
    onResetTutorials: () -> Unit,
) {
    Column(Modifier.fillMaxSize()) {
        ScreenHeading(stringResource(R.string.nav_settings), onBack = onBack)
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
        TourNav.PLAYER -> appState.navigateTo(GeodeDestination.PLAYER)
        TourNav.VISUALS -> appState.openVisualsPage(VisualsPage.STYLES)
        TourNav.CUSTOMIZE -> appState.openVisualsPage(VisualsPage.CUSTOMIZE)
        TourNav.STUDIO -> appState.openStudioRender()
    }
}

/** The screens the visual is part of, where the native surface shows. */
private val GeodeDestination.showsVisual: Boolean
    get() = this == GeodeDestination.PLAYER || this == GeodeDestination.VISUALS

private val GeodeDestination.tourSpot: TourSpot?
    get() =
        when (this) {
            GeodeDestination.LIBRARY -> TourSpot.NAV_LIBRARY
            else -> null
        }

private val GeodeDestination.tourPlace: TourPlace
    get() =
        when (this) {
            GeodeDestination.LIBRARY -> TourPlace.LIBRARY
            GeodeDestination.VISUALS -> TourPlace.VISUALS
            GeodeDestination.PLAYER -> TourPlace.PLAYER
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
 * What the taste milestone counts and waits for (`pro/PaywallPrompts`): time with the visual on screen
 * and music playing while the app is in front, and the breaks in the music (a pause, the track
 * changing), where the one-time offer may open instead of mid-song.
 */
@Composable
private fun PaywallTasteSignals(
    viewModel: PaywallViewModel,
    watching: Boolean,
    playing: Boolean,
    trackUri: String?,
) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val counting = watching && playing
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
 * The Auto Director's free minute ran out on this song (`AutoDirectorStore.freeTasteEnded`): a chip over the visual
 * says it goes on with Pro, and fades after [PRO_CHIP_MS] unless tapped, which opens the paywall.
 */
@Composable
private fun AutoModeProChip(
    paywallViewModel: PaywallViewModel,
    watching: Boolean,
) {
    val context = LocalContext.current
    val director = remember { context.geodeContainer.autoDirector }
    val tasteEnded by director.freeTasteEnded.collectAsStateWithLifecycle()
    var shown by remember { mutableStateOf(false) }
    // Once per song: on the rise, not again on every visit while it stays ended.
    LaunchedEffect(tasteEnded) {
        shown = tasteEnded
        if (shown) {
            delay(PRO_CHIP_MS)
            shown = false
        }
    }
    ProNoticeChip(
        visible = shown && watching,
        text = stringResource(R.string.pro_chip_auto_mode),
        onClick = {
            shown = false
            paywallViewModel.open(PaywallTrigger.Feature(ProFeature.AUTO_DIRECTOR))
        },
    )
}

private const val PRO_CHIP_MS = 6_000L
