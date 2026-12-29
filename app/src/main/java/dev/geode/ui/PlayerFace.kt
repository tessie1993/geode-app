package dev.geode.ui

import android.os.SystemClock
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.media3.common.Player
import dev.geode.R
import dev.geode.ui.theme.GeodeGlass
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.LocalSkin
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.TABULAR_FIGURES
import dev.geode.ui.theme.litPanel
import dev.geode.ui.theme.palette
import dev.geode.ui.theme.performStoneHaptic
import dev.geode.ui.theme.roundDial
import dev.geode.ui.theme.tray
import kotlin.math.abs

/** How the line under the title reads: a plain fact, something to act on, or a failure. */
internal enum class LineTone { QUIET, NOTICE, ERROR }

/** Everything the Player draws that is not a tick of the clock. */
@Immutable
internal data class PlayerFaceState(
    val styleName: String,
    val title: String,
    val subtitle: String,
    val tone: LineTone = LineTone.QUIET,
    /** Whether the song is a favourite; null when there is no song of ours to like. */
    val favourite: Boolean? = null,
    val playing: Boolean = false,
    val canPlayPause: Boolean = false,
    val canPrevious: Boolean = false,
    val canNext: Boolean = false,
    /** 0 when it cannot be sought: the bar then draws no playhead. */
    val durationMs: Long = 0,
    val shuffle: Boolean = false,
    val repeatMode: Int = Player.REPEAT_MODE_OFF,
    val loop: AbLoop? = null,
    val showLoop: Boolean = true,
    val canLoop: Boolean = false,
    val showTimeLeft: Boolean = false,
    /** When the running recording started (`SystemClock.elapsedRealtime`); null while none runs. */
    val recordingSince: Long? = null,
    /** Recording needs Pro here: the tile wears the crown and its tap opens the offer. */
    val recordLocked: Boolean = false,
    /** The song's parts in order; empty where it was never analysed. */
    val parts: List<SongPart> = emptyList(),
)

/** What the Player's controls do. */
@Immutable
internal class PlayerFaceActions(
    val onFullScreen: () -> Unit,
    /** A sideways swipe on the visual: +1 the next style, -1 the previous. */
    val onStep: (Int) -> Unit,
    val onFavourite: () -> Unit,
    val onSeek: (Float) -> Unit,
    val onLoop: () -> Unit,
    val onShuffle: () -> Unit,
    val onPrevious: () -> Unit,
    val onPlayPause: () -> Unit,
    val onNext: () -> Unit,
    val onRepeat: () -> Unit,
    val onRandomLook: () -> Unit,
    val onRecord: () -> Unit,
    val onDirector: (Boolean) -> Unit,
)

/**
 * The Player: the live visual on top and a tray of controls under it, with its pages side by side: the song, what is
 * [upNext] and the [sound]. This draws nothing where the visual goes: [stage] marks that part (the shell lays the app's
 * one visual there, behind this screen).
 *
 * The tray keeps one height on every page, so the visual never moves, and the visual takes what is left, never less
 * than [MIN_STAGE]. [wide] puts the visual beside the tray instead (a tablet, a phone on its side). [corner] is the
 * button at the visual's top start, [menu] the one at its top end, and [notice] what the state needs said or offered
 * between the title and the song's line. [director] is what the Auto Director is doing, read only by its key; [now] is
 * the clock a running recording is timed on.
 */
@Composable
internal fun PlayerFace(
    state: PlayerFaceState,
    positionMs: () -> Long,
    actions: PlayerFaceActions,
    stage: Modifier,
    modifier: Modifier = Modifier,
    page: PlayerPage = PlayerPage.NOW,
    onPage: (PlayerPage) -> Unit = {},
    upNext: @Composable () -> Unit = {},
    sound: @Composable () -> Unit = {},
    director: () -> DirectorStatus = { DirectorStatus.Off },
    now: () -> Long = SystemClock::elapsedRealtime,
    wide: Boolean = false,
    corner: @Composable () -> Unit = {},
    menu: @Composable () -> Unit = {},
    notice: (@Composable () -> Unit)? = null,
) {
    val picture: @Composable (Modifier) -> Unit = { place ->
        Box(place.then(stage)) {
            StageTouch(actions.onFullScreen, actions.onStep)
            StageTop(actions, corner, menu)
            StageFoot(state.styleName, actions, Modifier.align(Alignment.BottomCenter))
        }
    }
    val pages: @Composable (Modifier) -> Unit = { place ->
        PlayerPages(page, onPage, place) { shown ->
            when (shown) {
                PlayerPage.NOW -> NowPlaying(state, positionMs, actions, director, now, notice)
                PlayerPage.UP_NEXT -> upNext()
                PlayerPage.SOUND -> sound()
            }
        }
    }
    BoxWithConstraints(modifier.fillMaxSize()) {
        if (wide) {
            Row(Modifier.fillMaxSize()) {
                picture(Modifier.weight(1.1f).fillMaxHeight())
                pages(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.End)),
                )
            }
        } else {
            val tray = trayHeight(maxHeight)
            Column(Modifier.fillMaxSize()) {
                picture(Modifier.fillMaxWidth().weight(1f))
                pages(Modifier.fillMaxWidth().height(tray).tray())
            }
        }
    }
}

/** The tray's height in a pane [pane] tall: about half of it, room for every control, and the visual's least kept free. */
internal fun trayHeight(pane: Dp): Dp =
    (pane * TRAY_SHARE).coerceIn(TRAY_MIN, TRAY_MAX).coerceAtMost((pane - MIN_STAGE).coerceAtLeast(0.dp))

/** The names of the pages, and the pages under them, side by side. */
@Composable
private fun PlayerPages(
    page: PlayerPage,
    onPage: (PlayerPage) -> Unit,
    modifier: Modifier,
    content: @Composable (PlayerPage) -> Unit,
) {
    Column(modifier.padding(top = GeodeSpacing.S)) {
        UnderlineTabs(PlayerPage.entries.map { stringResource(it.labelRes) }, page.ordinal, { onPage(PlayerPage.entries[it]) })
        SidewaysPages(
            count = PlayerPage.entries.size,
            selected = page.ordinal,
            onSettled = { onPage(PlayerPage.entries[it]) },
            modifier = Modifier.fillMaxWidth().weight(1f),
        ) { content(PlayerPage.entries[it]) }
    }
}

/** The song and its controls, spread over the page's height; a page too short for them scrolls. */
@Composable
private fun NowPlaying(
    state: PlayerFaceState,
    positionMs: () -> Long,
    actions: PlayerFaceActions,
    director: () -> DirectorStatus,
    now: () -> Long,
    notice: (@Composable () -> Unit)?,
) {
    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier
                .verticalScroll(rememberScrollState())
                .heightIn(min = maxHeight)
                .widthIn(max = COLUMN_MAX)
                .fillMaxWidth()
                .padding(top = GeodeSpacing.S, bottom = GeodeSpacing.M),
            verticalArrangement = SpreadOut,
        ) {
            TitleRow(state, actions.onFavourite)
            notice?.invoke()
            // Without a song there is nothing to seek, and its row goes to the ways to a first sound.
            if (notice == null || state.durationMs > 0 || state.loop != null) SongLine(state, positionMs, actions)
            TransportRow(state, actions)
            KeyRow(state, director, now, actions)
        }
    }
}

/**
 * The whole visual, under the controls that lie on it: a tap opens its full screen, a sideways swipe steps the style, as
 * in Looks. For a finger only: the button at the top does the first and has a name, and the style's name offers the
 * second ([StageFoot]), so a screen reader and the remote are not given a second, nameless one.
 */
@Composable
private fun BoxScope.StageTouch(
    onFullScreen: () -> Unit,
    onStep: (Int) -> Unit,
) {
    val step by rememberUpdatedState(onStep)
    Box(
        Modifier
            .matchParentSize()
            .clearAndSetSemantics { }
            .pointerInput(Unit) {
                var across = 0f
                detectHorizontalDragGestures(
                    onDragStart = { across = 0f },
                    onDragEnd = { if (abs(across) >= SWIPE.toPx()) step(if (across < 0f) 1 else -1) },
                ) { _, by -> across += by }
            }.focusProperties { canFocus = false }
            .clickable(remember { MutableInteractionSource() }, indication = null, onClick = onFullScreen),
    )
}

@Composable
private fun BoxScope.StageTop(
    actions: PlayerFaceActions,
    corner: @Composable () -> Unit,
    menu: @Composable () -> Unit,
) {
    Row(
        Modifier
            .align(Alignment.TopCenter)
            .fillMaxWidth()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
            .padding(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.S),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
    ) {
        corner()
        Spacer(Modifier.weight(1f))
        OverVisualButton(LineIcon.FULL_SCREEN, stringResource(R.string.player_full_screen), actions.onFullScreen)
        menu()
    }
}

/**
 * At the visual's foot: the style by name, and a random look. Shaded, so the name reads over any frame. The style has no
 * buttons of its own, which would look like the song's: a swipe steps it ([StageTouch]), and TalkBack's actions here do.
 */
@Composable
private fun StageFoot(
    styleName: String,
    actions: PlayerFaceActions,
    modifier: Modifier,
) {
    val next = stringResource(R.string.a11y_next_style)
    val previous = stringResource(R.string.a11y_previous_style)
    Row(
        modifier
            .fillMaxWidth()
            .marksStageFoot()
            .background(FootShade)
            .padding(start = ScreenMargin, end = GeodeSpacing.M, top = GeodeSpacing.XL, bottom = GeodeSpacing.S),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            styleName,
            Modifier.weight(1f).semantics {
                customActions =
                    listOf(
                        CustomAccessibilityAction(next) {
                            actions.onStep(1)
                            true
                        },
                        CustomAccessibilityAction(previous) {
                            actions.onStep(-1)
                            true
                        },
                    )
            },
            style = MaterialTheme.typography.titleSmall,
            color = Color.White,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        OverVisualButton(LineIcon.DICE, stringResource(R.string.player_random_look), actions.onRandomLook)
    }
}

@Composable
private fun TitleRow(
    state: PlayerFaceState,
    onFavourite: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val type = MaterialTheme.typography
    Row(modifier.fillMaxWidth().padding(start = ScreenMargin, end = GeodeSpacing.M), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            // A title too long for one big line steps down in size before it is cut.
            var long by remember(state.title) { mutableStateOf(false) }
            Text(
                state.title,
                Modifier.semantics { heading() },
                style = if (long) type.titleLarge.copy(fontFamily = type.headlineMedium.fontFamily) else type.headlineMedium,
                color = cs.onBackground,
                maxLines = if (long) 2 else 1,
                overflow = TextOverflow.Ellipsis,
                onTextLayout = { if (it.hasVisualOverflow) long = true },
            )
            Text(
                state.subtitle,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Normal,
                color =
                    when (state.tone) {
                        LineTone.QUIET -> cs.onSurfaceVariant
                        LineTone.NOTICE -> accentTextColor()
                        LineTone.ERROR -> cs.error
                    },
                // Under a song this is its artist. Without one it says what can be played, and is read to its end.
                maxLines = if (state.tone == LineTone.QUIET && state.canPlayPause) 1 else 3,
                overflow = TextOverflow.Ellipsis,
            )
        }
        state.favourite?.let { on ->
            LineIconButton(
                LineIcon.HEART,
                stringResource(if (on) R.string.action_favourite_remove else R.string.action_favourite_add),
                onFavourite,
                tint = if (on) cs.primary else cs.onSurfaceVariant,
                iconSize = 26.dp,
                filled = on,
            )
        }
    }
}

/** Where the song is: the part playing, the line to seek on, and the clocks under it. */
@Composable
private fun SongLine(
    state: PlayerFaceState,
    positionMs: () -> Long,
    actions: PlayerFaceActions,
) {
    Column(Modifier.fillMaxWidth()) {
        val line = Modifier.fillMaxWidth().padding(horizontal = ScreenMargin)
        Box {
            // A name grown past the room over the line lifts itself, never the handle, out of the way.
            SongPartName(state.parts, positionMs, state.durationMs, line.padding(bottom = HANDLE_ROOM))
            SongSeekLine(
                positionMs = positionMs,
                durationMs = state.durationMs,
                parts = state.parts,
                onSeek = actions.onSeek,
                modifier = line.align(Alignment.BottomCenter),
                loopStartMs = state.loop?.startMs,
                loopEndMs = state.loop?.endMs,
            )
        }
        ClockRow(state, positionMs, actions.onLoop)
    }
}

@Composable
private fun ClockRow(
    state: PlayerFaceState,
    positionMs: () -> Long,
    onLoop: () -> Unit,
) {
    val clock = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = TABULAR_FIGURES)
    Row(Modifier.fillMaxWidth().padding(horizontal = ScreenMargin), verticalAlignment = Alignment.CenterVertically) {
        PositionClock(positionMs, Modifier.weight(1f), clock)
        // Hidden by Settings › Preferences, but never while a loop runs: it is the loop's only way out.
        if (state.showLoop || state.loop != null) {
            TextButton(onClick = onLoop, enabled = state.canLoop) {
                Text(
                    when {
                        state.loop == null -> stringResource(R.string.ab_loop_idle)
                        state.loop.endMs == null -> stringResource(R.string.ab_loop_set_b)
                        else -> stringResource(R.string.ab_loop_looping)
                    },
                    style = MaterialTheme.typography.labelMedium,
                    color = if (state.loop != null) accentTextColor() else MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        val end = clock.copy(textAlign = TextAlign.End)
        if (state.showTimeLeft) {
            PositionClock(positionMs, Modifier.weight(1f), end) { formatTimeLeft(it, state.durationMs) }
        } else {
            Text(formatClock(state.durationMs), Modifier.weight(1f), style = end)
        }
    }
}

@Composable
private fun TransportRow(
    state: PlayerFaceState,
    actions: PlayerFaceActions,
) {
    val cs = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().padding(horizontal = GeodeSpacing.M),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        // "On"/"Off" as the action tiles say it, so TalkBack does not leave it to the tint.
        val on = stringResource(R.string.a11y_state_on)
        val off = stringResource(R.string.a11y_state_off)
        LineIconButton(
            LineIcon.SHUFFLE,
            stringResource(R.string.action_shuffle),
            actions.onShuffle,
            Modifier.semantics { stateDescription = if (state.shuffle) on else off },
            tint = if (state.shuffle) cs.primary else cs.onSurfaceVariant,
            iconSize = 25.dp,
        )
        LineIconButton(
            LineIcon.PREVIOUS,
            stringResource(R.string.action_previous),
            actions.onPrevious,
            Modifier.size(SKIP).roundDial(enabled = state.canPrevious),
            tint = LocalSkin.current.finish.dialInk(palette(), main = false),
            iconSize = 28.dp,
            enabled = state.canPrevious,
        )
        PlayButton(state.playing, state.canPlayPause, actions.onPlayPause)
        LineIconButton(
            LineIcon.NEXT,
            stringResource(R.string.action_next),
            actions.onNext,
            Modifier.size(SKIP).roundDial(enabled = state.canNext),
            tint = LocalSkin.current.finish.dialInk(palette(), main = false),
            iconSize = 28.dp,
            enabled = state.canNext,
        )
        LineIconButton(
            if (state.repeatMode == Player.REPEAT_MODE_ONE) LineIcon.REPEAT_ONE else LineIcon.REPEAT,
            stringResource(
                when (state.repeatMode) {
                    Player.REPEAT_MODE_ALL -> R.string.action_repeat_all
                    Player.REPEAT_MODE_ONE -> R.string.action_repeat_one
                    else -> R.string.action_repeat_off
                },
            ),
            actions.onRepeat,
            tint = if (state.repeatMode != Player.REPEAT_MODE_OFF) cs.primary else cs.onSurfaceVariant,
            iconSize = 25.dp,
        )
    }
}

/** Play and pause: the one control the screen is about. */
@Composable
private fun PlayButton(
    playing: Boolean,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    val view = LocalView.current
    Box(
        Modifier
            .size(PLAY)
            .roundDial(main = true, enabled = enabled)
            .clip(CircleShape)
            .clickable(enabled = enabled, role = Role.Button) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) {
        LineIconArt(
            if (playing) LineIcon.PAUSE else LineIcon.PLAY,
            stringResource(if (playing) R.string.action_pause else R.string.action_play),
            Modifier.size(36.dp).alpha(if (enabled) 1f else GeodeGlass.DISABLED_CONTENT),
            tint = LocalSkin.current.finish.dialInk(palette(), main = true),
        )
    }
}

/** The two things the app does with a song: direct the visual, and record it. */
@Composable
private fun KeyRow(
    state: PlayerFaceState,
    director: () -> DirectorStatus,
    now: () -> Long,
    actions: PlayerFaceActions,
) {
    Row(
        Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(horizontal = ScreenMargin),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.M),
    ) {
        DirectorKey(director, actions.onDirector, Modifier.weight(DIRECTOR_WEIGHT).fillMaxHeight())
        RecordKey(state.recordingSince, state.recordLocked, now, actions.onRecord, Modifier.weight(1f).fillMaxHeight())
    }
}

/** Record, and while it runs its stop with the time so far: read here, so a second recomposes this key alone. */
@Composable
private fun RecordKey(
    since: Long?,
    locked: Boolean,
    now: () -> Long,
    onClick: () -> Unit,
    modifier: Modifier,
) {
    val recorded by rememberRecordedMs(since, now)
    val view = LocalView.current
    Row(
        modifier
            .litPanel(MaterialTheme.shapes.medium, lit = since != null)
            .clickable(role = Role.Button) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            }.heightIn(min = KEY)
            .padding(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.XS),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RecordMark(since != null)
        Text(
            if (since == null) stringResource(R.string.player_record) else stringResource(R.string.player_stop_at, formatClock(recorded)),
            Modifier.weight(1f, fill = false),
            // Figures of one width: a time counting up in the name does not shake it.
            style = MaterialTheme.typography.labelLarge.copy(fontFeatureSettings = TABULAR_FIGURES),
            maxLines = 2,
        )
        if (locked && since == null) ProCrown()
    }
}

/**
 * The Auto Director as a switch of its own: the app's brightest idea is one tap from the song. Under its name it says
 * what it is doing, and the switch is dimmed while it is on and cannot act; it still turns, being the user's to turn.
 */
@Composable
private fun DirectorKey(
    director: () -> DirectorStatus,
    onToggle: (Boolean) -> Unit,
    modifier: Modifier,
) {
    val status = director()
    val on = status != DirectorStatus.Off
    val cs = MaterialTheme.colorScheme
    val view = LocalView.current
    Row(
        modifier
            .litPanel(MaterialTheme.shapes.medium, lit = on && status.canAct)
            .toggleable(on, role = Role.Switch) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onToggle(it)
            }.heightIn(min = KEY)
            .padding(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.XS),
        horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                stringResource(R.string.visuals_qs_auto),
                style = MaterialTheme.typography.labelLarge,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (on) {
                Text(
                    directorStatusShort(status),
                    style = MaterialTheme.typography.labelSmall,
                    color = if (status.canAct) accentTextColor() else cs.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        SmallSwitch(on, Modifier.alpha(if (status.canAct || !on) 1f else GeodeGlass.DISABLED_CONTENT))
    }
}

/** Record's ring and dot, a square inside it while a recording runs. */
@Composable
private fun RecordMark(recording: Boolean) {
    val red = MaterialTheme.colorScheme.error
    Canvas(Modifier.size(20.dp)) {
        drawCircle(red, radius = size.minDimension / 2f - 1.dp.toPx(), style = Stroke(1.8.dp.toPx()))
        val r = 4.6.dp.toPx()
        if (recording) drawRect(red, center - Offset(r * 0.85f, r * 0.85f), Size(r * 1.7f, r * 1.7f)) else drawCircle(red, r)
    }
}

/** On is a lit track with its bead at the end, off a dark one: told by place and by light. The key around it is the switch. */
@Composable
private fun SmallSwitch(
    on: Boolean,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    val skin = LocalSkin.current
    val palette = palette()
    Box(
        modifier
            .size(44.dp, 24.dp)
            .background(cs.surfaceContainerLowest, CircleShape)
            .then(if (on) Modifier.background(skin.finish.played(palette), CircleShape) else Modifier)
            .border(1.dp, if (on) Color.Transparent else cs.outline, CircleShape),
        contentAlignment = if (on) Alignment.CenterEnd else Alignment.CenterStart,
    ) { Box(Modifier.padding(horizontal = 3.dp).size(18.dp).background(if (on) cs.background else cs.onSurfaceVariant, CircleShape)) }
}

/** The rows over the whole height, never closer than a gap: with the largest text they touched, and now the page scrolls. */
private object SpreadOut : Arrangement.Vertical {
    override val spacing = GeodeSpacing.S

    override fun Density.arrange(
        totalSize: Int,
        sizes: IntArray,
        outPositions: IntArray,
    ) = with(Arrangement.SpaceBetween) { arrange(totalSize, sizes, outPositions) }
}

private val COLUMN_MAX = 600.dp
private val MIN_STAGE = 180.dp
private const val TRAY_SHARE = 0.54f
private val TRAY_MIN = 400.dp
private val TRAY_MAX = 520.dp
private val PLAY = 76.dp
private val SKIP = 54.dp
private val KEY = 54.dp

/** How far a finger goes sideways over the visual before it steps the style. */
private val SWIPE = 48.dp

/** The Auto Director's share of the row beside Record's 1: room for its switch. */
private const val DIRECTOR_WEIGHT = 1.45f
