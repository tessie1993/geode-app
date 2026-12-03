package dev.geode.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsDraggedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.PrimaryScrollableTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.model.GestureTip
import dev.geode.model.TourSpot
import dev.geode.stage.StageView
import dev.geode.ui.theme.GeodeRadius
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.StoneIcon
import dev.geode.ui.theme.StoneIconArt
import dev.geode.ui.theme.edgeFade
import dev.geode.ui.theme.floatingGlass
import dev.geode.ui.theme.performStoneHaptic
import dev.geode.ui.tour.LocalTourNudge
import dev.geode.ui.tour.tourTarget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The options over the full-screen visual: one glass surface, two layouts (V2 rule 5), one
 * [VisualsNavState] behind both.
 *
 * - Portrait ([side] false): a sheet at the bottom whose height is [heightPx], snapping between
 *   its tabs alone, half and tall ([sheetAnchors]). The header drags it, and so does a list that is
 *   already at its top: scrolling on down hands the drag to the sheet and the fling settles it
 *   ([SheetScrollConnection]), the way a Material bottom sheet behaves.
 * - Landscape ([side] true): a panel on the right, full height, [panelPx] wide (about 40 % of the
 *   width, 30–50 % by its leading edge). The visual stays full screen under it and shows through the
 *   glass; there is no scrim, so the visual keeps its gestures beside it. Dragging the edge far to
 *   the right, or flinging it there, hides the panel ([VisualsNavState.hideSheet]).
 *
 * Both sizes are read in the layout pass, so a drag or a settle never recomposes the page under it.
 * Both layouts keep the pages ([content]) at the same place in the tree, so turning the phone keeps
 * their scroll and state. TalkBack gets expand, collapse, wider, narrower and hide as custom actions,
 * since a drag is out of its reach.
 *
 * Over the visual the blur is the native one (see [UiBlurRegion]): [visualizerView] is told the
 * surface's bounds whenever they change, with [blurActive] false (hidden, PiP) turning it off.
 */
@Composable
internal fun VisualsOptions(
    nav: VisualsNavState,
    side: Boolean,
    heightPx: Animatable<Float, AnimationVector1D>,
    anchors: Map<SheetHeight, Float>,
    panelPx: Animatable<Float, AnimationVector1D>,
    panelRange: ClosedFloatingPointRange<Float>,
    opacity: Float,
    visualizerView: StageView,
    blurActive: Boolean,
    onSettle: (SheetHeight) -> Unit,
    onFree: (heightPx: Float) -> Unit,
    restPx: () -> Float,
    onPanelSettle: (widthPx: Float?) -> Unit,
    modifier: Modifier = Modifier,
    bottomBar: (@Composable () -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val maxPx = anchors.getValue(SheetHeight.TALL)
    // A drag never takes the sheet below its tabs (owner): hiding is the double tap, × and Fullscreen.
    val minPx = anchors.getValue(SheetHeight.PEEK)
    val currentAnchors by rememberUpdatedState(anchors)
    val currentFree by rememberUpdatedState(onFree)
    val currentRest by rememberUpdatedState(restPx)
    val listDrag =
        remember(heightPx) {
            SheetScrollConnection(
                heightPx = heightPx,
                scope = scope,
                restPx = { currentRest() },
                minPx = { currentAnchors.getValue(SheetHeight.PEEK) },
                maxPx = { currentAnchors.getValue(SheetHeight.TALL) },
                onRelease = { currentFree(heightPx.value) },
            )
        }
    // Read by the blur's effect, never in composition: a drag moves the bounds every frame.
    val bounds = remember { mutableStateOf<Rect?>(null) }
    UiBlurRegion(visualizerView, { bounds.value }, blurActive)
    // One glass slab: the sheet, and under it [bottomBar] when there is one (the docked mini
    // player and the tab bar's place). A hidden sheet lays out at zero height, which leaves those alone.
    Column(
        modifier
            .onGloballyPositioned { bounds.value = it.boundsInWindow() }
            .floatingGlass(RoundedCornerShape(GeodeRadius.Floating), fillAlpha = opacity.coerceAtLeast(SHEET_FILL_MIN)),
    ) {
        Box(
            Modifier
                .layout { measurable, constraints ->
                    if (side) {
                        val w = panelPx.value.roundToInt().coerceIn(0, constraints.maxWidth)
                        if (w == 0) {
                            layout(0, 0) {}
                        } else {
                            val placeable = measurable.measure(Constraints.fixed(w, constraints.maxHeight))
                            layout(w, placeable.height) { placeable.place(0, 0) }
                        }
                    } else {
                        val h = heightPx.value.roundToInt().coerceIn(0, constraints.maxHeight)
                        if (h == 0) {
                            layout(constraints.maxWidth, 0) {}
                        } else {
                            val placeable = measurable.measure(constraints.copy(minHeight = h, maxHeight = h))
                            layout(placeable.width, h) { placeable.place(0, 0) }
                        }
                    }
                },
        ) {
            Column(Modifier.fillMaxSize()) {
                OptionsHeader(
                    nav = nav,
                    side = side,
                    onDrag = { delta -> scope.launch { heightPx.snapTo((heightPx.value - delta).coerceIn(minPx, maxPx)) } },
                    onDragStopped = { onFree(heightPx.value) },
                    onSettle = onSettle,
                )
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .then(if (side) Modifier else Modifier.nestedScroll(listDrag)),
                ) { content() }
            }
            // After the pages, so they keep their place in the tree in both layouts.
            if (side) {
                PanelEdge(
                    panelPx = panelPx,
                    panelRange = panelRange,
                    onSettle = onPanelSettle,
                    modifier = Modifier.align(Alignment.CenterStart),
                )
            }
        }
        bottomBar?.invoke()
    }
}

/**
 * Tells the native blur where the options surface is ([bounds], in the window) so the live visual
 * frosts under it. Only a change of the bounds or of [active] calls through (one small command
 * to the stage each); strength is 1 while the surface is shown, 0 when it is hidden or has no
 * size, and 0 again on dispose so leaving Visuals clears it.
 */
@Composable
private fun UiBlurRegion(
    view: StageView,
    bounds: () -> Rect?,
    active: Boolean,
) {
    val cornerPx = with(LocalDensity.current) { GeodeRadius.Floating.toPx() }
    LaunchedEffect(view, active, cornerPx) {
        val loc = IntArray(2)
        snapshotFlow(bounds).collect { inWindow ->
            view.surfaceView.getLocationInWindow(loc)
            val w = view.width.toFloat()
            val h = view.height.toFloat()
            // A rect only once laid out and measured; anything else turns the blur off.
            val rect = inWindow?.takeIf { !it.isEmpty && w > 0f && h > 0f }
            if (rect == null || !active) {
                view.setUiBlurRegion(0f, 0f, 0f, 0f, 0f, cornerPx)
            } else {
                view.setUiBlurRegion(
                    (rect.left - loc[0]) / w,
                    (rect.top - loc[1]) / h,
                    (rect.right - loc[0]) / w,
                    (rect.bottom - loc[1]) / h,
                    1f,
                    cornerPx,
                )
            }
        }
    }
    DisposableEffect(view) {
        onDispose { view.setUiBlurRegion(0f, 0f, 0f, 0f, 0f, 0f) }
    }
}

/**
 * The surface's header: the grip (portrait), the page tabs and ×. In portrait it is the sheet's
 * drag handle. A tab tap on a sheet down to its tabs raises it to half ([VisualsNavState.openTab]).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun OptionsHeader(
    nav: VisualsNavState,
    side: Boolean,
    onDrag: (Float) -> Unit,
    onDragStopped: () -> Unit,
    onSettle: (SheetHeight) -> Unit,
) {
    val view = LocalView.current
    val nudge = LocalTourNudge.current
    val drag = rememberDraggableState(onDrag)
    val dragSource = remember { MutableInteractionSource() }
    val dragged by dragSource.collectIsDraggedAsState()
    JankState("SheetDrag", if (dragged) "dragging" else null)
    val handle = stringResource(R.string.visuals_sheet_handle)
    val expand = stringResource(R.string.visuals_sheet_expand)
    val collapse = stringResource(R.string.visuals_sheet_collapse)
    val close = stringResource(R.string.visuals_sheet_close)
    Column(
        Modifier
            .fillMaxWidth()
            .then(
                if (side) {
                    Modifier
                } else {
                    Modifier
                        .draggable(drag, Orientation.Vertical, interactionSource = dragSource, onDragStopped = { onDragStopped() })
                        .semantics {
                            contentDescription = handle
                            customActions =
                                listOf(
                                    CustomAccessibilityAction(expand) {
                                        onSettle(if (nav.sheet == SheetHeight.HALF) SheetHeight.TALL else SheetHeight.HALF)
                                        true
                                    },
                                    CustomAccessibilityAction(collapse) {
                                        onSettle(if (nav.sheet == SheetHeight.TALL) SheetHeight.HALF else SheetHeight.PEEK)
                                        true
                                    },
                                    CustomAccessibilityAction(close) {
                                        onSettle(SheetHeight.HIDDEN)
                                        true
                                    },
                                )
                        }
                },
            ),
    ) {
        if (!side) {
            Box(
                Modifier
                    .padding(top = GeodeSpacing.XS)
                    .size(width = GRIP_LENGTH, height = GRIP_THICKNESS)
                    .background(MaterialTheme.colorScheme.onSurfaceVariant, RoundedCornerShape(50))
                    .align(Alignment.CenterHorizontally),
            )
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            VisualsTabRow(
                selectedTab = nav.selectedTab,
                onSelect = { page ->
                    view.performStoneHaptic(StoneHapticCue.TAP)
                    nav.openTab(page)
                },
                modifier = Modifier.weight(1f).tourTarget(TourSpot.VISUALS_TABS),
            )
            IconButton(onClick = {
                view.performStoneHaptic(StoneHapticCue.TAP)
                nudge(GestureTip.DOUBLE_TAP_SHEET)
                onSettle(SheetHeight.HIDDEN)
            }) {
                StoneIconArt(StoneIcon.CLOSE, close)
            }
        }
    }
}

/**
 * The page tabs. Scrollable so a large font still reaches every page, but the side panel is kept
 * at least [PANEL_MIN] wide so the four labels fit beside × at the default font scale (#865);
 * where they still overflow, the cut ends fade.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun VisualsTabRow(
    selectedTab: Int,
    onSelect: (VisualsPage) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabScroll = rememberScrollState()
    PrimaryScrollableTabRow(
        selectedTabIndex = selectedTab,
        modifier = modifier.edgeFade(tabScroll, horizontal = true),
        scrollState = tabScroll,
        // Tabs as wide as their labels with no edge padding, so all three fit beside × on a
        // phone instead of reading "tyles" or "Customiz" at the scroll window's ends.
        edgePadding = 0.dp,
        minTabWidth = 0.dp,
        containerColor = Color.Transparent,
        contentColor = MaterialTheme.colorScheme.primary,
        // Plain glass: no hairline under the tabs, the indicator alone marks the page.
        divider = {},
    ) {
        VisualsTabs.forEachIndexed { i, page ->
            Tab(
                selected = i == selectedTab,
                onClick = { onSelect(page) },
                selectedContentColor = MaterialTheme.colorScheme.primary,
                unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
            ) {
                // The content overload: Material's text one pads 16 dp a side, more than four
                // labels and × have room for on a 400 dp phone.
                Box(Modifier.height(TAB_HEIGHT).padding(horizontal = TAB_TEXT_PADDING), contentAlignment = Alignment.Center) {
                    Text(stringResource(page.titleRes), style = MaterialTheme.typography.titleSmall, maxLines = 1)
                }
            }
        }
    }
}

/**
 * The side panel's leading edge: a grip that resizes the panel between [panelRange] (px) and hides
 * it past its narrow end. Kept short and in the middle of the edge, so the rows beside it stay
 * tappable. [onSettle] gets the width it came to rest at, or null for hidden.
 *
 * The touch area is [GeodeSpacing.TouchTarget] wide (48 dp, Material's minimum target) while the
 * grip stays where it was drawn, centred in the edge's first [GeodeSpacing.XL]: a 24 dp strip was
 * easy to miss with a thumb, and moving the grip would only shift the miss.
 */
@Composable
private fun PanelEdge(
    panelPx: Animatable<Float, AnimationVector1D>,
    panelRange: ClosedFloatingPointRange<Float>,
    onSettle: (Float?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val scope = rememberCoroutineScope()
    val drag =
        rememberDraggableState { delta ->
            // Rightward (positive) narrows a panel that grows from the right.
            scope.launch { panelPx.snapTo((panelPx.value - delta).coerceIn(panelRange)) }
        }
    val handle = stringResource(R.string.visuals_panel_handle)
    val wider = stringResource(R.string.visuals_panel_wider)
    val narrower = stringResource(R.string.visuals_panel_narrower)
    val close = stringResource(R.string.visuals_sheet_close)
    val step = (panelRange.endInclusive - panelRange.start) / 2f
    Box(
        modifier
            .size(width = GeodeSpacing.TouchTarget, height = EDGE_TOUCH_HEIGHT)
            .draggable(
                drag,
                Orientation.Horizontal,
                onDragStopped = {
                    // Like the sheet, the panel's edge resizes it but never drags it away (owner).
                    onSettle(panelPx.value.coerceIn(panelRange))
                },
            ).semantics {
                contentDescription = handle
                customActions =
                    listOf(
                        CustomAccessibilityAction(wider) {
                            onSettle((panelPx.value + step).coerceIn(panelRange))
                            true
                        },
                        CustomAccessibilityAction(narrower) {
                            onSettle((panelPx.value - step).coerceIn(panelRange))
                            true
                        },
                        CustomAccessibilityAction(close) {
                            onSettle(null)
                            true
                        },
                    )
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        Box(
            Modifier
                .padding(start = (GeodeSpacing.XL - GRIP_THICKNESS) / 2)
                .size(width = GRIP_THICKNESS, height = GRIP_LENGTH)
                .background(MaterialTheme.colorScheme.onSurfaceVariant, RoundedCornerShape(50)),
        )
    }
}

/**
 * Hands a list's drag to the sheet: a list at its top that is scrolled on down pulls the sheet
 * down with it, a finger going back up raises the sheet to where it rested before the list scrolls
 * again, and the release leaves the sheet where it is ([onRelease], its height in px).
 * Only the user's own drag moves it; a fling that runs into the top of the list stops there.
 */
private class SheetScrollConnection(
    private val heightPx: Animatable<Float, AnimationVector1D>,
    private val scope: CoroutineScope,
    private val restPx: () -> Float,
    private val minPx: () -> Float,
    private val maxPx: () -> Float,
    private val onRelease: (Float) -> Unit,
) : NestedScrollConnection {
    private var moved = false

    override fun onPreScroll(
        available: Offset,
        source: NestedScrollSource,
    ): Offset {
        if (source != NestedScrollSource.UserInput || available.y >= 0f) return Offset.Zero
        val below = restPx() - heightPx.value
        if (below <= 0f) return Offset.Zero
        val up = min(-available.y, below)
        raise(up)
        return Offset(0f, -up)
    }

    override fun onPostScroll(
        consumed: Offset,
        available: Offset,
        source: NestedScrollSource,
    ): Offset {
        if (source != NestedScrollSource.UserInput || available.y <= 0f) return Offset.Zero
        raise(-available.y)
        return Offset(0f, available.y)
    }

    override suspend fun onPreFling(available: Velocity): Velocity {
        if (!moved) return Velocity.Zero
        moved = false
        onRelease(heightPx.value)
        return available
    }

    private fun raise(px: Float) {
        moved = true
        scope.launch { heightPx.snapTo((heightPx.value + px).coerceIn(minPx(), maxPx())) }
    }
}

/** The sheet's resting heights in px for [roomPx] of room: its tabs alone, half, nearly all. */
internal fun sheetAnchors(
    roomPx: Float,
    peekPx: Float,
): Map<SheetHeight, Float> =
    mapOf(
        SheetHeight.HIDDEN to 0f,
        SheetHeight.PEEK to peekPx.coerceAtMost(roomPx),
        SheetHeight.HALF to (roomPx * HALF_FRACTION).coerceAtLeast(peekPx).coerceAtMost(roomPx),
        SheetHeight.TALL to roomPx,
    )

/**
 * Where a drag released at [px] comes to rest: the next height up or down on a fling, else the
 * nearest. [velocityUp] is px/s, positive upward. A drag or fling never hides the sheet: it rests at
 * its tabs at the lowest (owner), and only the double tap, × or Fullscreen hide it.
 */
internal fun settleHeight(
    px: Float,
    velocityUp: Float,
    anchors: Map<SheetHeight, Float>,
): SheetHeight {
    val ordered = SheetHeight.entries.filter { it != SheetHeight.HIDDEN }.sortedBy { anchors.getValue(it) }
    return when {
        velocityUp > FLING_PX_PER_S -> ordered.firstOrNull { anchors.getValue(it) > px + 1f } ?: ordered.last()
        velocityUp < -FLING_PX_PER_S -> ordered.lastOrNull { anchors.getValue(it) < px - 1f } ?: ordered.first()
        else -> ordered.minBy { abs(anchors.getValue(it) - px) }
    }
}

/**
 * The side panel's width range in px for [widthPx] of window: 30–50 % of it (the supporting-pane
 * split's "about a third" up to half), never narrower than [PANEL_MIN] (the cards stop reading)
 * nor wider than [PANEL_MAX], and never more than half the window.
 */
internal fun panelRange(
    widthPx: Float,
    minPx: Float,
    maxPx: Float,
): ClosedFloatingPointRange<Float> {
    val half = widthPx * PANEL_MAX_FRACTION
    val low = (widthPx * PANEL_MIN_FRACTION).coerceAtLeast(minPx).coerceAtMost(half)
    val high = half.coerceAtMost(maxPx).coerceAtLeast(low)
    return low..high
}

// Peek: the grip and the tabs row, the sheet's header alone.
internal val SHEET_PEEK = 60.dp

/**
 * The least fill the Visuals sheet draws, over the glass floor: its text sits on a busy, bright
 * visual, so the sheet is nearly opaque whatever the opacity setting.
 */
private const val SHEET_FILL_MIN = 0.9f

internal const val PANEL_DEFAULT_FRACTION = 0.4f
internal val PANEL_MIN = 360.dp
internal val PANEL_MAX = 480.dp

/** The portrait bottom sheet's widest body, the mini player's cap too: a tablet's sheet is not a full-width bar. */
internal val SHEET_MAX_WIDTH = 640.dp

/** The bottom sheet's width in dp in a window [windowDp] wide: the whole width up to [SHEET_MAX_WIDTH]. */
internal fun sheetWidthDp(windowDp: Float): Float = windowDp.coerceAtMost(SHEET_MAX_WIDTH.value)

private const val PANEL_MIN_FRACTION = 0.3f
private const val PANEL_MAX_FRACTION = 0.5f

private const val HALF_FRACTION = 0.5f

private const val FLING_PX_PER_S = 1200f

private val GRIP_LENGTH = 36.dp

private val GRIP_THICKNESS = 4.dp

private val EDGE_TOUCH_HEIGHT = 96.dp

/** A tab's height: Material's text-only tab, and the 48 dp touch target. */
private val TAB_HEIGHT = 48.dp

/** Each side of a tab's label. */
private val TAB_TEXT_PADDING = 8.dp
