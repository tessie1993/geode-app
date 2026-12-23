@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import android.os.SystemClock
import androidx.annotation.StringRes
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.outlined.Computer
import androidx.compose.material3.DropdownMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.ui.NavDisplay
import dev.geode.R
import dev.geode.data.BehaviourPrefs
import dev.geode.data.CanvasGesture
import dev.geode.data.GestureAction
import dev.geode.engine.bridge.SoundNative
import dev.geode.geodeContainer
import dev.geode.model.GestureTip
import dev.geode.model.TourSpot
import dev.geode.pro.ProFeature
import dev.geode.stage.StageView
import dev.geode.ui.cast.CastButton
import dev.geode.ui.cast.ComputerLinkDoor
import dev.geode.ui.cast.LinkDoor
import dev.geode.ui.cast.running
import dev.geode.ui.theme.GeodeMotionScheme
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalTelevision
import dev.geode.ui.tour.LocalTourNudge
import dev.geode.ui.tour.fits
import dev.geode.ui.tour.tourTarget

/** Where Looks can send the user, and how it opens and leaves full screen. */
internal class LooksNav(
    val onFullScreen: () -> Unit,
    /** Out of full screen, back to the screen it was opened from. */
    val onLeaveFullScreen: () -> Unit,
    /** Out of full screen to the options here, wherever it was opened from. */
    val onShowOptions: () -> Unit,
    val onOpenSearch: () -> Unit,
    val onOpenSettings: () -> Unit,
    /** The style search was asked for. */
    val style: StyleRequest,
)

/**
 * Looks: the live visual and everything that changes it. The visual shows in a band under the family chips (beside
 * the options where the window is wide), so every change is seen as it is made, and the pages are Styles first, then
 * Customize and Presets, a Navigation 3 back stack ([VisualsNavState]).
 *
 * [fullScreen] is the same visual alone, with [FullScreenControls] over it that fade with [chrome]. It is part of
 * this screen so the gestures, the TV remote's focus and the recording go on through the change.
 *
 * By default a tap on the band opens full screen; there a tap shows or hides the controls. Everywhere a double tap
 * goes into and out of full screen, a sideways swipe steps the style, a swipe down pulls the Quick knobs drawer
 * ([MacrosDrawer]), a hold records a video, a swirl randomizes and two fingers play with the visual.
 *
 * Back leaves full screen first, then retraces the pages. No per-entry ViewModel decorator: every ViewModel here
 * stays in the Activity's store, which `PlayerSessionProvider` depends on.
 *
 * [stage] marks the part of the window the visual shows in, for the shell to leave open.
 */
@Composable
internal fun VisualsHub(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    chrome: ShellChromeState,
    fullScreen: Boolean,
    nav: LooksNav,
    stage: Modifier,
    pip: Boolean = false,
    requestedPage: VisualsPage? = null,
    onRequestedPageShown: () -> Unit = {},
) {
    val context = LocalContext.current
    val behaviour by context.geodeContainer.behaviour.value
        .collectAsStateWithLifecycle()
    // A gesture tip is said only while the user's gesture map still has that gesture do that thing.
    val nudge = LocalTourNudge.current
    val heard = remember(nudge, behaviour) { { tip: GestureTip -> if (tip.fits(behaviour)) nudge(tip) } }
    CompositionLocalProvider(LocalTourNudge provides heard) {
        LooksContent(viewModel, visualizerView, chrome, fullScreen, nav, stage, pip, requestedPage, onRequestedPageShown, behaviour)
    }
}

@Composable
private fun LooksContent(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    chrome: ShellChromeState,
    fullScreen: Boolean,
    nav: LooksNav,
    stage: Modifier,
    pip: Boolean,
    requestedPage: VisualsPage?,
    onRequestedPageShown: () -> Unit,
    behaviour: BehaviourPrefs,
) {
    // Held as a State and read only inside derived values: a slider tick or pinch moves vizState, and only what
    // actually changed (scene, shader error, step target) recomposes this screen.
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    val gate by viewModel.gate.collectAsStateWithLifecycle()
    // Every navigation decision lives in VisualsNavState (VisualsNavigation.kt); this only draws.
    val pages = rememberVisualsNavState()
    val customize = rememberCustomizeState()
    // A page asked for from outside (the tour's replay), as it is without a search over it.
    LaunchedEffect(requestedPage) {
        val page = requestedPage ?: return@LaunchedEffect
        customize.closeSearch()
        pages.openTab(page)
        onRequestedPageShown()
    }
    // A PiP window shows the visual alone.
    val optionsShown = !fullScreen && !pip
    val customizing = optionsShown && pages.top == VisualsPage.CUSTOMIZE
    val searching = customizing && customize.searching
    DisposableEffect(customizing) {
        viewModel.setCustomizing(customizing)
        onDispose { viewModel.setCustomizing(false) }
    }
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    // "Next / previous style" steps what the open tab lists (native core/viz/StageStep, owner 2026-11-12).
    val stepStyle: (Int) -> Unit = { step -> stepStage(viewModel, gate, pages.top, optionsShown, step) }
    val styleStepTarget by remember(visualizerView, optionsShown) {
        derivedStateOf { stageStepTarget(vizState.value, gate, pages.top, optionsShown) }
    }
    val styleStepLabels = stageStepLabels(styleStepTarget)
    val context = LocalContext.current
    val sceneId by remember { derivedStateOf { vizState.value.sceneId } }
    val shaderError by remember { derivedStateOf { vizState.value.shaderError } }
    StageBuildNote(shaderError, pip)
    // The hidden gestures (EasterEggs.kt): shake to screenshot, tap along for new Music reactions.
    ShakeToScreenshot(enabled = !pip, visualizerView = visualizerView, viewModel = visualsViewModel)
    val tapAlong = rememberTapAlong(visualizerView, visualsViewModel)
    val studioViewModel: StudioViewModel = geodeViewModel()
    val record by studioViewModel.recordState.collectAsStateWithLifecycle()
    // Settings › Displays & casting › Keep the screen on in Looks (#337): held while it shows and there is
    // something to watch, so a paused, silent visual lets the screen time out.
    val playerState = viewModel.uiState.collectAsStateWithLifecycle()
    val externalAudio = viewModel.externalAudio.collectAsStateWithLifecycle()
    val micState = viewModel.micState.collectAsStateWithLifecycle()
    val watching by remember {
        derivedStateOf { soundPlaying(playerState.value.isPlaying, externalAudio.value, micState.value) }
    }
    KeepScreenOnWhileShown(keepsVisualsAwake(behaviour.keepScreenOnVisuals, watching, record.recording))
    val settingsViewModel: SettingsViewModel = geodeViewModel()
    val visualsSettings by settingsViewModel.visuals.collectAsStateWithLifecycle()
    var macros by rememberSaveable { mutableStateOf(false) }
    val fullScreenNow = { if (fullScreen) nav.onLeaveFullScreen() else nav.onFullScreen() }
    val actions =
        rememberStageActions(
            viewModel = viewModel,
            visualizerView = visualizerView,
            stepStyle = stepStyle,
            onShowControls = {
                when {
                    !fullScreen -> nav.onFullScreen()
                    chrome.awake -> chrome.hide()
                    else -> chrome.wake()
                }
            },
            onQuickSettings = {
                nav.onShowOptions()
                pages.openTab(VisualsPage.SETTINGS)
            },
            onToggleFullScreen = fullScreenNow,
            onMacros = { macros = true },
            onRecord = { if (!record.recording) studioViewModel.startRecording() },
        )
    // A TV's remote: the stage takes focus in full screen, so the D-pad steps the visual at once, and enters the
    // options from the stage while they are up (StageRemote).
    val television = LocalTelevision.current
    val stageFocus = remember { FocusRequester() }
    val optionsFocus = remember { FocusRequester() }
    val families = rememberStyleFamilies(free = !gate.isPro)
    val shelf = rememberStyleShelf()
    // Keeps each page's place while full screen has the options away.
    val kept = rememberSaveableStateHolder()
    val randomLook = { visualsViewModel.randomizeEverything(basicsOnly = !gate.allows(ProFeature.ADVANCED_CUSTOMIZATION)) }
    val choose = { id: String ->
        viewModel.selectScene(id)
        context.geodeContainer.styleShelf.pushRecent(id)
    }
    val sideways = behaviour.actionFor(CanvasGesture.SWIPE_SIDEWAYS)
    Box(Modifier.fillMaxSize()) {
        LooksLayout(
            optionsShown = optionsShown,
            band = !searching,
            stage = { side ->
                Box(stage.fillMaxSize()) {
                    VisualsStage(
                        visualizerView = visualizerView,
                        behaviour = behaviour,
                        actions = actions,
                        recording = record.recording,
                        a11yTap =
                            VisualTap(
                                stringResource(if (fullScreen) R.string.visuals_gesture_show_mini_player else R.string.player_full_screen),
                            ) { if (fullScreen) chrome.wake() else nav.onFullScreen() },
                        onTapDown = tapAlong,
                        onPinch = viewModel::nudgeTransform.takeIf { visualsSettings.touchTransform },
                        styleStepLabels = styleStepLabels,
                        remote = if (television) StageRemote(stageFocus, optionsFocus, optionsShown, side) else null,
                    )
                    if (optionsShown && (side || !searching)) {
                        OnNow(
                            name = sceneDisplayLabel(sceneId),
                            favourite = shelf.isFavourite(sceneId),
                            onFavourite = { context.geodeContainer.styleShelf.toggleFavourite(sceneId) },
                            onFullScreen = nav.onFullScreen,
                            modifier =
                                if (side) {
                                    Modifier.windowInsetsPadding(
                                        WindowInsets.safeDrawing.only(
                                            WindowInsetsSides.Top + WindowInsetsSides.Start,
                                        ),
                                    )
                                } else {
                                    Modifier
                                },
                            line = {
                                if (customizing) ChangesOnBand(viewModel) else BandLine(stringResource(R.string.looks_on_now))
                            },
                        )
                    }
                }
            },
            header = {
                LooksHeader(
                    title =
                        stringResource(
                            if (pages.top == VisualsPage.SETTINGS) R.string.visuals_qs_title else R.string.nav_visuals,
                        ),
                    onBack = if (pages.top == VisualsPage.SETTINGS) ({ pages.pop() }) else null,
                    tabs = VisualsTabs.map { stringResource(it.titleRes) },
                    selectedTab = pages.selectedTab,
                    onTab = { pages.openTab(VisualsTabs[it]) },
                    families = families.takeIf { pages.top == VisualsPage.STYLES },
                    search =
                        when {
                            !customizing -> HeadingSearch(R.string.action_search, onClick = nav.onOpenSearch)
                            searching -> HeadingSearch(R.string.customize_a11y_close_search, open = true, customize::closeSearch)
                            else -> HeadingSearch(R.string.customize_a11y_search, onClick = customize::openSearch)
                        },
                    onRandomLook = randomLook,
                    menu = {
                        LooksMenu(
                            // The controls' own lines lead while they are what is on screen.
                            lead = { pick -> if (customizing) CustomizeMenuLines(viewModel, customize, sceneId, pick) },
                            onRandomStyle = { families.randomStyle(gate, sceneId)?.let(choose) },
                            onRandomFamily = { families.randomFamily(gate, sceneId)?.let(choose) },
                            onVisualSettings = { pages.openTab(VisualsPage.SETTINGS) },
                            onOpenSettings = nav.onOpenSettings,
                        )
                    },
                )
            },
            page = {
                kept.SaveableStateProvider("pages") {
                    val pageMotion = LocalGeodeMotion.current
                    NavDisplay(
                        backStack = pages.backStack,
                        onBack = { pages.pop() },
                        // On a TV the options are one focus group the remote enters from the stage (StageRemote).
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .then(if (television) Modifier.focusRequester(optionsFocus).focusGroup() else Modifier),
                        // All three on the theme's motion (#557), never Nav3's own 700 ms tweens and 0.7 scale.
                        transitionSpec = { pageCrossFade(pageMotion) },
                        popTransitionSpec = { pageCrossFade(pageMotion) },
                        predictivePopTransitionSpec = { _ -> pageCrossFade(pageMotion) },
                        entryProvider = { page ->
                            NavEntry(page) {
                                when (page) {
                                    VisualsPage.STYLES -> StylesTab(viewModel, families, nav.style)
                                    VisualsPage.CUSTOMIZE ->
                                        CompositionLocalProvider(LocalOptionsVisible provides !macros) {
                                            CustomizePanel(viewModel, visualizerView, customize)
                                        }
                                    VisualsPage.PRESETS -> PresetsTab(viewModel, visualizerView)
                                    VisualsPage.SETTINGS -> VisualsSettingsPage(viewModel)
                                }
                            }
                        },
                    )
                }
            },
        )
        // Beside the stage, so its requester is attached by the time the effect runs.
        LaunchedEffect(television, fullScreen, pip) {
            if (television && fullScreen && !pip) stageFocus.requestFocus()
        }
        if (fullScreen && !pip) {
            LooksFullScreen(
                viewModel = viewModel,
                chrome = chrome,
                styleName = sceneDisplayLabel(sceneId),
                record = record,
                // ‹ › are the sideways swipe's twin: they step what it steps, styles when it steps nothing.
                stepLabels =
                    stageStepLabels(
                        if (sideways in STEP_ACTIONS && sideways != GestureAction.STEP_STYLE) {
                            SoundNative.STAGE_STEP_STYLES
                        } else {
                            styleStepTarget
                        },
                    ),
                onStep = { step -> actions.run(if (sideways in STEP_ACTIONS) sideways else GestureAction.STEP_STYLE, step) },
                onRecord = { if (record.recording) studioViewModel.stopRecording() else studioViewModel.startRecording() },
                onRandomLook = randomLook,
                onLeave = nav.onLeaveFullScreen,
            )
        }
        // Composed after NavDisplay so it wins over the pages' own back. The drawer is composed later still, so Back
        // closes that before this.
        CloseOnBack(enabled = fullScreen && !pip, onBack = nav.onLeaveFullScreen)
        MacrosDrawer(
            visible = macros,
            sceneId = sceneId,
            onDismiss = { macros = false },
            onEdit = {
                macros = false
                nav.onShowOptions()
                pages.openTab(VisualsPage.CUSTOMIZE)
                // Customize on Quick knobs, its editor open: groups start folded, and this asked for the editor.
                context.geodeContainer.customizeGroups.run {
                    customize.closeSearch()
                    customize.modulation.close()
                    selectTab(CustomizeCategory.QUICK_KNOBS.name)
                    expand("${CustomizeCategory.QUICK_KNOBS.name}/knob_editor")
                }
            },
            modifier = Modifier.fillMaxSize(),
        )
    }
}

/** The full-screen controls with what they say read here, so a change of song never recomposes the rest of Looks. */
@Composable
private fun LooksFullScreen(
    viewModel: PlayerViewModel,
    chrome: ShellChromeState,
    styleName: String,
    record: RecordUiState,
    stepLabels: Pair<String, String>,
    onStep: (Int) -> Unit,
    onRecord: () -> Unit,
    onRandomLook: () -> Unit,
    onLeave: () -> Unit,
) {
    val settings: SettingsViewModel = geodeViewModel()
    val general by settings.general.collectAsStateWithLifecycle()
    val player by viewModel.uiState.collectAsStateWithLifecycle()
    val external by viewModel.externalAudio.collectAsStateWithLifecycle()
    val gate by viewModel.gate.collectAsStateWithLifecycle()
    val position = viewModel.positionMs.collectAsStateWithLifecycle()
    val nudge = LocalTourNudge.current
    val driven = external.driven
    val outline = rememberSongOutline(player.trackUri.takeUnless { external.active })
    FullScreenControls(
        state =
            FullScreenState(
                styleName = styleName,
                song = if (external.active) driven?.title?.ifBlank { null } else player.title.takeIf { player.hasMedia },
                playing = driven?.playing ?: player.isPlaying,
                canPlayPause = if (external.active) driven?.controls?.playPause == true else player.hasMedia,
                durationMs = if (external.active) driven?.durationMs ?: 0L else player.durationMs,
                parts = outline?.parts.orEmpty(),
                recordingSince = record.since,
                recordLocked = !gate.allows(ProFeature.STUDIO),
                showArrows = general.stageArrows,
                showRecord = general.stageRecord,
                stepLabels = stepLabels,
            ),
        awake = chrome.awake,
        positionMs = { position.value },
        now = SystemClock::elapsedRealtime,
        actions =
            FullScreenActions(
                onStep = {
                    nudge(GestureTip.SWIPE_STYLES)
                    onStep(it)
                },
                onPlayPause = viewModel::togglePlayPause,
                onRecord = {
                    if (!record.recording) nudge(GestureTip.HOLD_TO_RECORD)
                    onRecord()
                },
                onRandomLook = onRandomLook,
                onLeave = {
                    nudge(GestureTip.DOUBLE_TAP_SHEET)
                    onLeave()
                },
                onSeek = viewModel::seekTo,
            ),
        modifier = Modifier.restartsSleepTimer(chrome),
        corner = {
            Box(Modifier.size(GeodeSpacing.TouchTarget).background(OverVisualFill, CircleShape), contentAlignment = Alignment.Center) {
                CastButton()
            }
        },
    )
    FullScreenHint(chrome)
}

/** What the heading's magnifier does on this page, and what it is called; [open] shows the × that closes the search. */
internal class HeadingSearch(
    @param:StringRes val label: Int,
    val open: Boolean = false,
    val onClick: () -> Unit,
)

/**
 * The top of Looks: its name with undo, search, a random look and [menu], its pages, and on Styles the families. Undo
 * is here and not in Customize, so a random look or a preset is taken back from the page it was picked on.
 */
@Composable
internal fun LooksHeader(
    title: String,
    onBack: (() -> Unit)?,
    tabs: List<String>,
    selectedTab: Int,
    onTab: (Int) -> Unit,
    families: StyleFamilies?,
    search: HeadingSearch,
    onRandomLook: () -> Unit,
    menu: @Composable () -> Unit,
    undo: @Composable () -> Unit = { UndoLookButton() },
) {
    Column {
        ScreenHeading(title, onBack = onBack) {
            if (onBack == null) undo()
            LineIconButton(if (search.open) LineIcon.CLOSE else LineIcon.SEARCH, stringResource(search.label), search.onClick)
            LineIconButton(LineIcon.DICE, stringResource(R.string.player_random_look), onRandomLook)
            menu()
        }
        if (onBack != null) return@Column
        UnderlineTabs(tabs, selectedTab, onTab, Modifier.tourTarget(TourSpot.VISUALS_TABS))
        if (families != null) {
            ChoiceStrip(
                families.names.map { familyName(it) },
                families.names.indexOf(families.picked),
                { families.pick(families.names[it]) },
                Modifier.padding(vertical = GeodeSpacing.M),
            )
        } else {
            Box(Modifier.padding(top = GeodeSpacing.M))
        }
    }
}

/** The heading's undo: the last change to the look's controls, from any page of Looks. */
@Composable
internal fun UndoLookButton() {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val history by visualsViewModel.paramHistory.collectAsStateWithLifecycle()
    LineIconButton(LineIcon.UNDO, stringResource(R.string.action_undo), visualsViewModel::undoParams, enabled = history.canUndo)
}

/** Everything Looks can do that is not on it, after the lines the page adds ([lead]). */
@Composable
private fun LooksMenu(
    onRandomStyle: () -> Unit,
    onRandomFamily: () -> Unit,
    onVisualSettings: () -> Unit,
    onOpenSettings: () -> Unit,
    lead: @Composable (pick: (() -> Unit) -> Unit) -> Unit = {},
) {
    var open by remember { mutableStateOf(false) }
    val display = rememberConnectedDisplayControl()
    val pick = { action: () -> Unit ->
        open = false
        action()
    }
    // Outside the menu: the share's sheet stays up once the menu has closed.
    ComputerLinkDoor { door: LinkDoor ->
        Box {
            LineIconButton(LineIcon.MORE, stringResource(R.string.action_more), { open = true })
            DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                lead(pick)
                MenuLine(Icons.Filled.Tune, stringResource(R.string.visuals_qs_title)) { pick(onVisualSettings) }
                MenuLine(LineIcon.SHUFFLE.vector, stringResource(R.string.styles_random)) { pick(onRandomStyle) }
                MenuLine(LineIcon.SHUFFLE.vector, stringResource(R.string.styles_random_family)) { pick(onRandomFamily) }
                MenuLine(
                    if (door.link.running) Icons.Filled.Computer else Icons.Outlined.Computer,
                    stringResource(if (door.link.running) R.string.quick_pc_on else R.string.link_button),
                    on = door.link.running,
                ) { pick(door.tap) }
                display.display?.let { connected ->
                    MenuLine(Icons.Filled.Tv, stringResource(display.actionRes, connected.name), on = display.on) { pick(display.toggle) }
                }
                MenuLine(Icons.Filled.Settings, stringResource(R.string.nav_settings)) { pick(onOpenSettings) }
            }
        }
    }
}

/**
 * How the pages replace one another, forward, back and through a predictive back gesture:
 * a cross-fade on the theme's effects spring ([GeodeMotionScheme.defaultEffectsSpec]).
 *
 * Why not Nav3's defaults: they are fixed `tween(700)` fades and, on a predictive pop, a scale down
 * to 0.7 on its own spring, so neither the app's reduced-motion choice nor Android's "Remove
 * animations" reached them (#557). Why a fade and no slide or zoom: the pages are tabs of one
 * screen, not a drill-down, and a fade is the one transition the reduced scheme keeps (WCAG 2.3.3
 * allows fades; spatial specs become `snap`, which a seeked predictive transition would show as a
 * jump at the gesture's start). The predictive spec ignores the swipe edge for the same reason: a
 * fade has no side. NavDisplay seeks this same transform with the gesture's progress, so the page
 * underneath fades in as the finger travels and settles back on cancel.
 *
 * Followed: the navigation-3 skill's Animations recipe (`transitionSpec`, `popTransitionSpec`,
 * `predictivePopTransitionSpec` on `NavDisplay`), checked against the navigation3-ui 1.2.0 sources
 * (the predictive spec takes the `@NavigationEvent.SwipeEdge Int`; `NavDisplay`'s own
 * `sizeTransform`, null, replaces the transform's).
 */
internal fun pageCrossFade(motion: GeodeMotionScheme): ContentTransform =
    fadeIn(motion.defaultEffectsSpec()) togetherWith fadeOut(motion.defaultEffectsSpec())

/** Whether Customize is in view, for what it polls native for: not while the Quick knobs drawer is over it. */
internal val LocalOptionsVisible = compositionLocalOf { true }
