package dev.geode.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.data.BehaviourPrefs
import dev.geode.data.CanvasGesture
import dev.geode.data.GestureAction
import dev.geode.data.VizUiState
import dev.geode.engine.bridge.SoundNative
import dev.geode.model.StyleCatalogue
import dev.geode.pro.FeatureGate
import dev.geode.pro.ProFeature
import dev.geode.stage.StageView

/**
 * The stage: the live visual, in whatever part of the screen the caller gives it, and the gestures on it
 * ([visualGestures], ui/VisualGestures.kt), each doing what Settings › Gestures & controls' map gives it
 * ([BehaviourPrefs.actionFor]). A swipe that starts in the system's gesture strips is left to
 * Android (back, home, the shade), and TalkBack gets every gesture as a custom action.
 *
 * A tap on its upper half and one on its lower half are two gestures. [onPinch]
 * is Settings › Gestures & controls › Touch's pinch and twist (null while it is off).
 *
 * [remote] is given on a TV only ([stageRemote]): the stage then takes focus and the remote's keys.
 */
@Composable
internal fun BoxScope.VisualsStage(
    visualizerView: StageView,
    behaviour: BehaviourPrefs,
    actions: VisualActions,
    recording: Boolean,
    a11yTap: VisualTap,
    onTapDown: (Long) -> Unit,
    onPinch: ((zoomFactor: Float, degrees: Float) -> Unit)?,
    styleStepLabels: Pair<String, String>,
    remote: StageRemote? = null,
) {
    // The visual itself is not drawn here: the shell hosts the one StageView beneath every
    // screen (VisualizerCanvasHost) and shows it through this transparent stage.
    val ring = remember { HoldRingState() }
    val area = remember { mutableStateOf(IntSize.Zero) }
    val window = LocalWindowInfo.current
    val touch =
        remember(visualizerView, window) {
            { points: FloatArray, live: Int ->
                // The surface is the window's size, centred here (stageRect): the fingers' share of this part of the
                // screen becomes their share of the whole picture.
                val x =
                    area.value.width /
                        window.containerSize.width
                            .coerceAtLeast(1)
                            .toFloat()
                val y =
                    area.value.height /
                        window.containerSize.height
                            .coerceAtLeast(1)
                            .toFloat()
                for (i in 0 until live) {
                    points[i * 2] *= x
                    points[i * 2 + 1] *= y
                }
                visualizerView.stage.submitTouchPoints(points, live)
            }
        }
    Box(
        Modifier
            .matchParentSize()
            .onSizeChanged { area.value = it }
            .visualGestures(
                actionFor = behaviour::actionFor,
                ring = ring,
                tapSplitPx = { area.value.height / 2f },
                holdArmed = !(recording && behaviour.actionFor(CanvasGesture.LONG_PRESS) == GestureAction.RECORD),
                onGesture = { gesture, step -> actions.run(behaviour.actionFor(gesture), step) },
                onTouchPoints = touch,
                onPinch = onPinch,
                a11yActions = rememberVisualA11yActions(behaviour::actionFor, actions, recording, styleStepLabels),
                a11yTap = a11yTap,
                onTapDown = onTapDown,
            ).then(if (remote != null) Modifier.stageRemote(remote, behaviour, actions) else Modifier),
    )
    HoldRing(ring)
}

/**
 * What the stage needs to take a TV remote: [stage] is its own focus, [options] the options'
 * (a focus group the remote enters), [optionsShown] whether they are up and [side] whether they
 * are beside the visual, at the end, rather than around it.
 */
internal class StageRemote(
    val stage: FocusRequester,
    val options: FocusRequester,
    val optionsShown: Boolean,
    val side: Boolean,
)

/**
 * The stage as a focus target on a TV: the keys of [stageKeyGesture] run their gesture's action
 * from the map, first press only (a held key does not race through every style). While the
 * options are up the arrow toward them (the end side beside it, else down) is set to enter them, and
 * left still finds the rail beside the stage. Focused under the options it draws the accent's
 * hairline round the visual, so the remote's place is never invisible; full screen draws nothing.
 */
@Composable
private fun Modifier.stageRemote(
    remote: StageRemote,
    behaviour: BehaviourPrefs,
    actions: VisualActions,
): Modifier {
    var focused by remember { mutableStateOf(false) }
    val ring = MaterialTheme.colorScheme.primary
    return focusRequester(remote.stage)
        .focusProperties {
            if (remote.optionsShown) {
                if (remote.side) end = remote.options else down = remote.options
            }
        }.onFocusChanged { focused = it.isFocused }
        .onKeyEvent { event ->
            val key = event.nativeKeyEvent
            val gesture = stageKeyGesture(key.keyCode, remote.optionsShown)
            when {
                gesture == null -> false
                event.type != KeyEventType.KeyDown -> true
                else -> {
                    if (key.repeatCount == 0) actions.run(behaviour.actionFor(gesture.first), gesture.second)
                    true
                }
            }
        }.focusable()
        .then(if (focused && remote.optionsShown) Modifier.border(STAGE_FOCUS_RING, ring) else Modifier)
}

private val STAGE_FOCUS_RING = 2.dp

/**
 * What the visual's gestures can do here, for the gesture map to choose from ([VisualActions]).
 * Randomize everything is a new style, a preset for it and every Customize category rolled
 * (`randomizeEverything`, native core/viz/RandomizeAll). Everyone gets the style and preset among
 * what they may keep; without Pro the roll follows Customize's dice (native's `#PRO` lock): the free
 * Basics roll, the rest stays as the preset made it, and no paywall interrupts the gesture.
 */
@Composable
internal fun rememberStageActions(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    stepStyle: (Int) -> Unit,
    onShowControls: () -> Unit,
    onQuickSettings: () -> Unit,
    onToggleFullScreen: () -> Unit,
    onMacros: () -> Unit,
    onRecord: () -> Unit,
): VisualActions {
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val touchPulse = rememberTouchPulse(visualizerView.stage::submitTouchPoints)
    val gate = { viewModel.gate.value }
    // Kept across recompositions (the screen recomposes often); each lambda reads the latest one when invoked.
    val stepStyleNow by rememberUpdatedState(stepStyle)
    val showControlsNow by rememberUpdatedState(onShowControls)
    val quickSettingsNow by rememberUpdatedState(onQuickSettings)
    val toggleFullScreenNow by rememberUpdatedState(onToggleFullScreen)
    val macrosNow by rememberUpdatedState(onMacros)
    val recordNow by rememberUpdatedState(onRecord)
    val touchPulseNow by rememberUpdatedState(touchPulse)
    return remember(viewModel, visualsViewModel) {
        VisualActions(
            showControls = { showControlsNow() },
            quickSettings = { quickSettingsNow() },
            toggleFullScreen = { toggleFullScreenNow() },
            stepStyle = { step -> stepStyleNow(step) },
            stepPreset = { step -> stepPreset(viewModel, gate(), step) },
            // With fewer than two looks in the playlist, the styles step instead.
            stepPlaylist = { step -> if (!viewModel.stepVizPlaylist(step)) stepStyleNow(step) },
            macros = { macrosNow() },
            record = { recordNow() },
            randomizeAll = { visualsViewModel.randomizeEverything(basicsOnly = !gate().allows(ProFeature.ADVANCED_CUSTOMIZATION)) },
            touchPulse = { touchPulseNow() },
            playPause = viewModel::togglePlayPause,
        )
    }
}

/** The actions a sideways swipe, or its ‹ › twins, can step through. */
internal val STEP_ACTIONS = setOf(GestureAction.STEP_STYLE, GestureAction.STEP_PRESET, GestureAction.STEP_PLAYLIST)

/**
 * Every style the stage swipes through, in the native picker's order (its families one after
 * another; the Styles page shows the same order with the style on screen lifted to the top, which
 * would make a swipe walk a list that moves under it).
 */
internal fun stageStyleOrder(): List<String> = StyleCatalogue.picker.values.flatten()

/**
 * What the stage's "next / previous style" walks now (SoundNative.STAGE_STEP_*). Native decides
 * (`core/viz/StageStep`; owner, 2026-11-12: the open Visuals tab's list); this only gathers the facts.
 */
internal fun stageStepTarget(
    viz: VizUiState,
    gate: FeatureGate,
    page: VisualsPage,
    optionsShown: Boolean,
): Int {
    val looks = openLooks(viz, gate)
    var flags = 0
    if (optionsShown) flags = flags or SoundNative.STAGE_STEP_SHEET_SHOWN
    if (lookOnStage(viz, looks) >= 0) flags = flags or SoundNative.STAGE_STEP_ON_LOOK
    return SoundNative.stageStepTarget(page.stepPage, flags, looks.size)
}

/**
 * The stage's "next / previous style" ([GestureAction.STEP_STYLE]: whichever gesture the map gives it, ‹ ›,
 * TalkBack's action): loads what native picks from [stageStepTarget]'s list; [step] is +1 next, -1 previous.
 */
internal fun stepStage(
    viewModel: PlayerViewModel,
    gate: FeatureGate,
    page: VisualsPage,
    optionsShown: Boolean,
    step: Int,
) {
    val viz = viewModel.vizState.value
    when (stageStepTarget(viz, gate, page, optionsShown)) {
        SoundNative.STAGE_STEP_LOOKS -> stepPreset(viewModel, gate, step)
        else -> stepStageStyle(viewModel, gate, step)
    }
}

/**
 * The style [step] places from the one on screen in [stageStyleOrder], wrapping and skipping locked
 * ones (a swipe that opened the paywall would stop the browse dead); a style outside the order
 * starts from an end. Nothing when no other style is open to the user. The walk is native
 * (`geode_stage_step_index`).
 */
internal fun stepStageStyle(
    viewModel: PlayerViewModel,
    gate: FeatureGate,
    step: Int,
) {
    val order = stageStyleOrder()
    val here = order.indexOf(viewModel.vizState.value.sceneId)
    val next = SoundNative.stageStepIndex(BooleanArray(order.size) { gate.allowsStyle(order[it]) }, here, step)
    if (next >= 0) viewModel.selectScene(order[next])
}

/** The styles a swipe from [sceneId] can land on, for native to compile ahead: the next, the one after it and the previous. */
internal fun stylesAround(
    sceneId: String,
    allowsStyle: (String) -> Boolean,
): List<String> {
    val order = stageStyleOrder()
    val open = BooleanArray(order.size) { allowsStyle(order[it]) }
    val here = order.indexOf(sceneId)
    val next = SoundNative.stageStepIndex(open, here, 1)
    val after = if (next >= 0) SoundNative.stageStepIndex(open, next, 1) else -1
    val previous = SoundNative.stageStepIndex(open, here, -1)
    return listOf(next, after, previous).filter { it >= 0 && it != here }.distinct().map(order::get)
}

/** What the stage's next and previous name for [target] (SoundNative.STAGE_STEP_*), for ‹ › and TalkBack. */
@Composable
internal fun stageStepLabels(target: Int): Pair<String, String> =
    when (target) {
        SoundNative.STAGE_STEP_LOOKS ->
            stringResource(R.string.visuals_gesture_next_preset) to stringResource(R.string.visuals_gesture_previous_preset)
        else -> stringResource(R.string.a11y_next_style) to stringResource(R.string.a11y_previous_style)
    }

/** The open page as native's step rule numbers it. */
private val VisualsPage.stepPage: Int
    get() =
        when (this) {
            VisualsPage.STYLES -> SoundNative.STAGE_STEP_PAGE_STYLES
            VisualsPage.CUSTOMIZE -> SoundNative.STAGE_STEP_PAGE_CUSTOMIZE
            VisualsPage.PRESETS -> SoundNative.STAGE_STEP_PAGE_PRESETS
            VisualsPage.SETTINGS -> SoundNative.STAGE_STEP_PAGE_SETTINGS
        }
