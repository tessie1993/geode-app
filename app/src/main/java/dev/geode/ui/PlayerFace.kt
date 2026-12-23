package dev.geode.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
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
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.media3.common.Player
import dev.geode.R
import dev.geode.ui.theme.GeodeGlass
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.TABULAR_FIGURES
import dev.geode.ui.theme.performStoneHaptic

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
    val recording: Boolean = false,
    val shape: SongOutline? = null,
)

/** What the Player's controls do. */
@Immutable
internal class PlayerFaceActions(
    val onFullScreen: () -> Unit,
    val onStep: (Int) -> Unit,
    val onFavourite: () -> Unit,
    val onSeek: (Float) -> Unit,
    val onLoop: () -> Unit,
    val onShuffle: () -> Unit,
    val onPrevious: () -> Unit,
    val onPlayPause: () -> Unit,
    val onNext: () -> Unit,
    val onRepeat: () -> Unit,
    val onQueue: () -> Unit,
    val onRandomLook: () -> Unit,
    val onRecord: () -> Unit,
    val onDirector: (Boolean) -> Unit,
)

/**
 * The Player: the live visual on top, fading into the ground, and the song's controls under it. This draws nothing
 * where the visual goes: [stage] marks that part (the shell lays the app's one visual there, behind this screen).
 *
 * In one column everything under the title keeps its size and the visual takes what is left, never less than
 * [MIN_STAGE]; a window too short for both scrolls. [wide] puts the visual beside the controls instead (a tablet, a
 * phone on its side). [corner] is the button at the visual's top start, [menu] the one at its top end, and [notice]
 * what the state needs said or offered between the title and the wave. [director] is what the Auto Director is doing,
 * read only by its tile.
 */
@Composable
internal fun PlayerFace(
    state: PlayerFaceState,
    positionMs: () -> Long,
    actions: PlayerFaceActions,
    stage: Modifier,
    modifier: Modifier = Modifier,
    director: () -> DirectorStatus = { DirectorStatus.Off },
    wide: Boolean = false,
    corner: @Composable () -> Unit = {},
    menu: @Composable () -> Unit = {},
    notice: (@Composable () -> Unit)? = null,
) {
    val controls: @Composable (Modifier) -> Unit = { width ->
        PlayerControls(state, positionMs, director, actions, width)
    }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val pane = maxHeight
        if (wide) {
            Row(Modifier.fillMaxSize()) {
                Box(Modifier.weight(1.1f).fillMaxHeight().then(stage)) {
                    StageFade(Modifier.align(Alignment.BottomCenter).height(WIDE_FADE))
                    StageTap(actions.onFullScreen)
                    StageTop(actions, corner, menu)
                    StyleStepper(state.styleName, actions.onStep, Modifier.align(Alignment.BottomStart).padding(bottom = GeodeSpacing.S))
                }
                Column(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .verticalScroll(rememberScrollState())
                        .heightIn(min = pane)
                        .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.End))
                        .padding(vertical = GeodeSpacing.S),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    val column = Modifier.widthIn(max = COLUMN_MAX)
                    TitleRow(state, actions.onFavourite, column)
                    notice?.let { Box(column.fillMaxWidth()) { it() } }
                    Spacer(Modifier.height(GeodeSpacing.L))
                    controls(column)
                }
            }
        } else {
            StageOverControls(
                pane,
                Modifier.verticalScroll(rememberScrollState()),
                stage = {
                    Box(Modifier.fillMaxSize().then(stage)) {
                        StageFade(Modifier.align(Alignment.BottomCenter).height(FADE))
                        StageTap(actions.onFullScreen)
                        StageTop(actions, corner, menu)
                        Column(Modifier.align(Alignment.BottomCenter).widthIn(max = COLUMN_MAX).padding(bottom = GeodeSpacing.S)) {
                            StyleStepper(state.styleName, actions.onStep)
                            TitleRow(state, actions.onFavourite)
                        }
                    }
                },
                controls = {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
                        notice?.let { Box(Modifier.widthIn(max = COLUMN_MAX).fillMaxWidth()) { it() } }
                        controls(Modifier.widthIn(max = COLUMN_MAX))
                    }
                },
            )
        }
    }
}

/** The controls at their own height at the bottom, and the visual on what is left of [pane] above them. */
@Composable
private fun StageOverControls(
    pane: Dp,
    modifier: Modifier,
    stage: @Composable () -> Unit,
    controls: @Composable () -> Unit,
) {
    Layout(
        content = {
            Box { stage() }
            Box { controls() }
        },
        modifier = modifier,
    ) { (stageBox, controlsBox), constraints ->
        val loose = constraints.copy(minHeight = 0)
        val below = controlsBox.measure(loose)
        val room = maxOf(pane.roundToPx() - below.height, MIN_STAGE.roundToPx())
        val above = stageBox.measure(loose.copy(minHeight = room, maxHeight = room))
        layout(constraints.maxWidth, room + below.height) {
            above.place(0, 0)
            below.place(0, room)
        }
    }
}

/** The whole visual as a button to its full screen, under the controls that lie on it. */
@Composable
private fun BoxScope.StageTap(onFullScreen: () -> Unit) {
    val label = stringResource(R.string.player_full_screen)
    Box(
        Modifier
            .matchParentSize()
            .clickable(remember { MutableInteractionSource() }, indication = null, onClickLabel = label, onClick = onFullScreen),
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

/** The visual sinking into the ground, so the title on it reads over any frame. */
@Composable
private fun StageFade(modifier: Modifier) {
    val ground = MaterialTheme.colorScheme.background
    Box(
        modifier
            .fillMaxWidth()
            .background(Brush.verticalGradient(0f to ground.copy(alpha = 0f), 0.62f to ground.copy(alpha = 0.82f), 1f to ground)),
    )
}

/** ‹ The visual's name ›: the arrows step to the next or the previous style. */
@Composable
internal fun StyleStepper(
    name: String,
    onStep: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(modifier.padding(start = 5.dp), verticalAlignment = Alignment.CenterVertically) {
        LineIconButton(LineIcon.LEFT, stringResource(R.string.a11y_previous_style), { onStep(-1) }, tint = Color.White)
        Text(
            name,
            Modifier.weight(1f, fill = false),
            style = MaterialTheme.typography.titleSmall,
            color = Color.White,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        LineIconButton(LineIcon.RIGHT, stringResource(R.string.a11y_next_style), { onStep(1) }, tint = Color.White)
    }
}

@Composable
private fun TitleRow(
    state: PlayerFaceState,
    onFavourite: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    Row(modifier.fillMaxWidth().padding(start = ScreenMargin, end = GeodeSpacing.M), verticalAlignment = Alignment.Bottom) {
        Column(Modifier.weight(1f)) {
            // A title too long for one big line steps down in size before it is cut.
            var long by remember(state.title) { mutableStateOf(false) }
            Text(
                state.title,
                Modifier.semantics { heading() },
                style = if (long) MaterialTheme.typography.headlineMedium else MaterialTheme.typography.displaySmall,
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
                maxLines = if (state.tone == LineTone.QUIET) 1 else 3,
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

@Composable
private fun PlayerControls(
    state: PlayerFaceState,
    positionMs: () -> Long,
    director: () -> DirectorStatus,
    actions: PlayerFaceActions,
    modifier: Modifier = Modifier,
) {
    Column(modifier.fillMaxWidth()) {
        SectionNames(state.shape?.parts.orEmpty(), positionMs, state.durationMs)
        SongSeekBar(
            positionMs = positionMs,
            durationMs = state.durationMs,
            levels = state.shape?.levels,
            onSeek = actions.onSeek,
            modifier = Modifier.fillMaxWidth().padding(horizontal = ScreenMargin).height(66.dp),
            loopStartMs = state.loop?.startMs,
            loopEndMs = state.loop?.endMs,
        )
        ClockRow(state, positionMs, actions.onLoop)
        TransportRow(state, actions)
        ActionRow(state, director, actions)
    }
}

/** The song's parts by name over the wave, each where it starts and the one playing in the accent. */
@Composable
private fun SectionNames(
    parts: List<SongPart>,
    positionMs: () -> Long,
    durationMs: Long,
) {
    val names = parts.map { stringResource(it.name) }
    val measurer: TextMeasurer = rememberTextMeasurer()
    val quiet = MaterialTheme.typography.labelMedium.copy(color = MaterialTheme.colorScheme.onSurfaceVariant)
    val lit: TextStyle = quiet.copy(color = accentTextColor(), fontWeight = FontWeight.SemiBold)
    // Sixteen dp stays free without parts, so the wave does not move when a song's shape comes in.
    Canvas(Modifier.fillMaxWidth().padding(horizontal = ScreenMargin).height(SECTION_ROW)) {
        if (durationMs <= 0 || parts.isEmpty()) return@Canvas
        val now = parts.indexOfLast { it.startMs <= positionMs() }
        val gap = 5.dp.toPx()
        val places = parts.map { it.startMs / durationMs.toFloat() * size.width }
        val current = names.getOrNull(now)?.let { measurer.measure(it, lit, maxLines = 1) }
        val nowAt = if (current != null) places[now].coerceAtMost(size.width - current.size.width) else 0f
        var free = 0f
        parts.indices.forEach { i ->
            if (i == now) return@forEach
            val text = measurer.measure(names[i], quiet, maxLines = 1)
            val x = places[i]
            val end = x + text.size.width
            // The part playing always keeps its name; one with no room beside it goes without.
            val clashes = current != null && x < nowAt + current.size.width + gap && end + gap > nowAt
            if (x >= free && end <= size.width && !clashes) {
                drawText(text, topLeft = Offset(x, 0f))
                free = end + gap
            }
        }
        current?.let { drawText(it, topLeft = Offset(nowAt, 0f)) }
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
        } else {
            Spacer(Modifier.height(GeodeSpacing.TouchTarget))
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
            Modifier.size(64.dp),
            iconSize = 34.dp,
            enabled = state.canPrevious,
        )
        PlayButton(state.playing, state.canPlayPause, actions.onPlayPause)
        LineIconButton(
            LineIcon.NEXT,
            stringResource(R.string.action_next),
            actions.onNext,
            Modifier.size(64.dp),
            iconSize = 34.dp,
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

/** Play and pause, the one round filled button of the screen. */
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
            .alpha(if (enabled) 1f else GeodeGlass.DISABLED_CONTENT)
            .clip(CircleShape)
            .background(cs.primary)
            .clickable(enabled = enabled, role = Role.Button) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            },
        contentAlignment = Alignment.Center,
    ) {
        LineIconArt(
            if (playing) LineIcon.PAUSE else LineIcon.PLAY,
            stringResource(if (playing) R.string.action_pause else R.string.action_play),
            Modifier.size(38.dp),
            tint = cs.onPrimary,
        )
    }
}

@Composable
private fun ActionRow(
    state: PlayerFaceState,
    director: () -> DirectorStatus,
    actions: PlayerFaceActions,
) {
    val cs = MaterialTheme.colorScheme
    Row(Modifier.fillMaxWidth().padding(horizontal = GeodeSpacing.M).padding(top = GeodeSpacing.M, bottom = GeodeSpacing.S)) {
        ActionTile(stringResource(R.string.queue_up_next), actions.onQueue) {
            LineIconArt(LineIcon.QUEUE, null, tint = cs.onSurfaceVariant)
        }
        ActionTile(stringResource(R.string.player_random_look), actions.onRandomLook) {
            LineIconArt(LineIcon.DICE, null, tint = cs.onSurfaceVariant)
        }
        ActionTile(stringResource(if (state.recording) R.string.player_stop else R.string.player_record), actions.onRecord) {
            RecordMark(state.recording)
        }
        DirectorTile(director, actions.onDirector)
    }
}

@Composable
private fun RowScope.ActionTile(
    label: String,
    onClick: () -> Unit,
    icon: @Composable () -> Unit,
) {
    val view = LocalView.current
    ActionTileBody(
        label,
        MaterialTheme.colorScheme.onSurfaceVariant,
        Modifier.clickable(remember { MutableInteractionSource() }, ripple(bounded = false, radius = 40.dp), role = Role.Button) {
            view.performStoneHaptic(StoneHapticCue.TAP)
            onClick()
        },
        icon,
    )
}

/**
 * The Auto Director as a switch of its own: the app's brightest idea is one tap from the song. Under its name it says
 * what it is doing, and the switch is dimmed while it is on and cannot act; it still turns, being the user's to turn.
 * Two lines are always kept for the status, so a word that changes mid-song never moves the visual above.
 */
@Composable
private fun RowScope.DirectorTile(
    director: () -> DirectorStatus,
    onToggle: (Boolean) -> Unit,
) {
    val status = director()
    val on = status != DirectorStatus.Off
    val cs = MaterialTheme.colorScheme
    val view = LocalView.current
    ActionTileBody(
        stringResource(R.string.visuals_qs_auto),
        if (on) cs.onBackground else cs.onSurfaceVariant,
        Modifier.toggleable(on, remember { MutableInteractionSource() }, ripple(bounded = false, radius = 40.dp), role = Role.Switch) {
            view.performStoneHaptic(StoneHapticCue.TAP)
            onToggle(it)
        },
        weight = DIRECTOR_WEIGHT,
        under = {
            Text(
                directorStatusShort(status),
                style = MaterialTheme.typography.labelSmall,
                color = if (status.canAct) accentTextColor() else cs.onSurfaceVariant,
                textAlign = TextAlign.Center,
                minLines = 2,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        },
    ) { SmallSwitch(on, Modifier.alpha(if (status.canAct) 1f else GeodeGlass.DISABLED_CONTENT)) }
}

@Composable
private fun RowScope.ActionTileBody(
    label: String,
    ink: Color,
    press: Modifier,
    weight: Float = 1f,
    under: (@Composable () -> Unit)? = null,
    icon: @Composable () -> Unit,
) {
    Column(
        Modifier
            .weight(weight)
            .then(press)
            .heightIn(min = 56.dp)
            .padding(vertical = GeodeSpacing.XS),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Box(Modifier.height(24.dp), contentAlignment = Alignment.Center) { icon() }
        Text(label, style = MaterialTheme.typography.labelMedium, color = ink, textAlign = TextAlign.Center, maxLines = 2)
        under?.invoke()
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

/** The size of an icon, so the tile keeps its line: the tile around it is the switch TalkBack and a finger use. */
@Composable
private fun SmallSwitch(
    on: Boolean,
    modifier: Modifier = Modifier,
) {
    val cs = MaterialTheme.colorScheme
    Box(
        modifier.size(34.dp, 20.dp).background(if (on) cs.primary else cs.outline, CircleShape),
        contentAlignment = if (on) Alignment.CenterEnd else Alignment.CenterStart,
    ) {
        Box(Modifier.offset(x = if (on) (-3).dp else 3.dp).size(14.dp).background(if (on) cs.onPrimary else cs.background, CircleShape))
    }
}

private val COLUMN_MAX = 600.dp
private val MIN_STAGE = 260.dp
private val FADE = 224.dp
private val WIDE_FADE = 120.dp
private val PLAY = 80.dp
private val SECTION_ROW = 20.dp

/** The Auto Director's share of the row beside the other tiles' 1: room for its status in one line at the usual size. */
private const val DIRECTOR_WEIGHT = 1.3f
