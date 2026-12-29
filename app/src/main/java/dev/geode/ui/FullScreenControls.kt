package dev.geode.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.performStoneHaptic

/** What the controls over the full-screen visual say. */
internal data class FullScreenState(
    val styleName: String,
    val song: String?,
    val playing: Boolean,
    val canPlayPause: Boolean,
    val canPrevious: Boolean = false,
    val canNext: Boolean = false,
    val durationMs: Long,
    val parts: List<SongPart> = emptyList(),
    /** When the running recording started (`SystemClock.elapsedRealtime`); null while none runs. */
    val recordingSince: Long? = null,
    /** Recording needs Pro here: the button wears the crown and its tap opens the offer. */
    val recordLocked: Boolean = false,
    /** Settings › Preferences' ‹ › and Record buttons. A running recording always shows its stop. */
    val showArrows: Boolean = true,
    val showRecord: Boolean = true,
    /** What ‹ › step through, for TalkBack: next, then previous. */
    val stepLabels: Pair<String, String> = "" to "",
)

@Stable
internal class FullScreenActions(
    val onStep: (Int) -> Unit,
    val onPlayPause: () -> Unit,
    val onPrevious: () -> Unit,
    val onNext: () -> Unit,
    val onRecord: () -> Unit,
    val onRandomLook: () -> Unit,
    val onLeave: () -> Unit,
    val onSeek: (Float) -> Unit,
)

/**
 * The controls over the full-screen visual: the look between its ‹ › and the song's name, then the song's own buttons
 * around Record and a random look at the bottom, over the song's line, the way out at the top right with [corner]
 * (Cast) before it. ‹ › belong to the look and |◀ ▶| to the song, as on the Player. They fade out while [awake] is
 * false and then leave the screen, so a tap there reaches the visual. A running recording keeps its time and its stop
 * where they were.
 */
@Composable
internal fun FullScreenControls(
    state: FullScreenState,
    awake: Boolean,
    positionMs: () -> Long,
    now: () -> Long,
    actions: FullScreenActions,
    modifier: Modifier = Modifier,
    corner: @Composable () -> Unit = {},
) {
    val fade = LocalGeodeMotion.current.defaultEffectsSpec<Float>()
    val alpha = animateFloatAsState(if (awake) 1f else 0f, fade, label = "full-screen-controls")
    val lit by remember { derivedStateOf { alpha.value > 0f } }
    // Out of the composition once faded, not only clear: a button that is there takes the touch meant for the visual.
    val shown = awake || lit
    val faded = Modifier.graphicsLayer { this.alpha = alpha.value }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val flat = maxWidth > maxHeight
        Row(
            Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
                .padding(horizontal = GeodeSpacing.M, vertical = GeodeSpacing.S),
            horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            state.recordingSince?.let { RecordingTime(it, now) }
            Spacer(Modifier.weight(1f))
            if (shown) {
                Box(faded) { corner() }
                OverVisualButton(
                    LineIcon.LEAVE_FULL_SCREEN,
                    stringResource(R.string.player_leave_full_screen),
                    actions.onLeave,
                    faded,
                )
            }
        }
        Column(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .marksStageFoot(awake = shown, layout = flat)
                .shadedBehind(OverVisualDark, SHADE_END) { alpha.value }
                .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))
                .then(if (flat) Modifier else Modifier.wrapContentWidth().widthIn(max = COLUMN_MAX)),
        ) {
            if (flat) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { if (shown) Names(state, faded, styleLines = 2) }
                    Buttons(state, actions, shown, faded, Modifier.width(FLAT_BUTTONS))
                    // Not around the name here: on a small phone on its side they would leave it no room.
                    Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                        if (shown && state.showArrows) {
                            Row(faded.padding(end = GeodeSpacing.S)) {
                                StyleArrow(state, actions, -1)
                                StyleArrow(state, actions, 1)
                            }
                        }
                    }
                }
            } else {
                if (shown) Names(state, faded, arrows = actions.takeIf { state.showArrows })
                Buttons(state, actions, shown, faded, Modifier.fillMaxWidth().padding(top = GeodeSpacing.S))
            }
            Box(
                Modifier.fillMaxWidth().padding(horizontal = ScreenMargin).heightIn(min = GeodeSpacing.TouchTarget),
                contentAlignment = Alignment.Center,
            ) {
                if (shown) {
                    SongSeekLine(
                        positionMs,
                        state.durationMs,
                        state.parts,
                        actions.onSeek,
                        faded.fillMaxWidth(),
                        unplayed = Color.White.copy(alpha = 0.4f),
                    )
                }
            }
        }
    }
}

/** One of the look's ‹ ›: what it steps is what the sideways swipe steps. */
@Composable
private fun StyleArrow(
    state: FullScreenState,
    actions: FullScreenActions,
    step: Int,
) = LineIconButton(
    if (step < 0) LineIcon.LEFT else LineIcon.RIGHT,
    if (step < 0) state.stepLabels.second else state.stepLabels.first,
    { actions.onStep(step) },
    tint = Color.White,
)

/** The look, between its ‹ › while [arrows] is given, over the song. */
@Composable
private fun Names(
    state: FullScreenState,
    modifier: Modifier,
    styleLines: Int = 1,
    arrows: FullScreenActions? = null,
) {
    // Under the style's first letter, past its arrow.
    val songStart = if (arrows == null) ScreenMargin else GeodeSpacing.S + GeodeSpacing.TouchTarget
    Column(modifier) {
        Row(
            Modifier.padding(horizontal = if (arrows == null) ScreenMargin else GeodeSpacing.S),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (arrows != null) StyleArrow(state, arrows, -1)
            Text(
                state.styleName,
                Modifier.weight(1f, fill = false),
                style = MaterialTheme.typography.headlineSmall,
                color = Color.White,
                maxLines = styleLines,
                overflow = TextOverflow.Ellipsis,
            )
            if (arrows != null) StyleArrow(state, arrows, 1)
        }
        state.song?.let {
            Text(
                it,
                Modifier.padding(start = songStart, end = ScreenMargin),
                style = MaterialTheme.typography.bodyMedium,
                color = Color.White.copy(alpha = 0.86f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun Buttons(
    state: FullScreenState,
    actions: FullScreenActions,
    shown: Boolean,
    faded: Modifier,
    modifier: Modifier,
) {
    val recording = state.recordingSince != null
    // Each button keeps its place while it is gone, so a recording's stop never moves.
    val place: @Composable (@Composable () -> Unit) -> Unit = { button ->
        Box(faded.size(GeodeSpacing.TouchTarget), contentAlignment = Alignment.Center) { if (shown) button() }
    }
    Row(
        modifier.padding(horizontal = GeodeSpacing.S).heightIn(min = RECORD),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        place {
            LineIconButton(
                LineIcon.PREVIOUS,
                stringResource(R.string.action_previous),
                actions.onPrevious,
                tint = Color.White,
                enabled = state.canPrevious,
            )
        }
        place {
            LineIconButton(
                if (state.playing) LineIcon.PAUSE else LineIcon.PLAY,
                stringResource(if (state.playing) R.string.action_pause else R.string.action_play),
                actions.onPlayPause,
                tint = Color.White,
                iconSize = 28.dp,
                enabled = state.canPlayPause,
            )
        }
        if (state.showRecord || recording) {
            Box((if (recording) Modifier else faded).size(RECORD)) {
                if (shown || recording) RecordButton(recording, actions.onRecord)
                if (shown && !recording && state.recordLocked) {
                    ProCrown(
                        Modifier
                            .align(
                                Alignment.TopEnd,
                            ).background(OverVisualPill, CircleShape)
                            .padding(vertical = 4.dp),
                    )
                }
            }
        }
        place {
            LineIconButton(
                LineIcon.NEXT,
                stringResource(R.string.action_next),
                actions.onNext,
                tint = Color.White,
                enabled = state.canNext,
            )
        }
        place { LineIconButton(LineIcon.DICE, stringResource(R.string.player_random_look), actions.onRandomLook, tint = Color.White) }
    }
}

/** Record: a red disc in a white ring, a square in it while it runs. */
@Composable
private fun RecordButton(
    recording: Boolean,
    onClick: () -> Unit,
) {
    val view = LocalView.current
    val label = stringResource(if (recording) R.string.player_stop else R.string.player_record)
    Box(
        Modifier
            .size(RECORD)
            .clip(CircleShape)
            .clickable(role = Role.Button) {
                view.performStoneHaptic(StoneHapticCue.TAP)
                onClick()
            }.semantics { contentDescription = label },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val ring = 3.dp.toPx()
            drawCircle(RECORD_RED, size.minDimension / 2f - ring / 2f)
            drawCircle(Color.White, size.minDimension / 2f - ring / 2f, style = Stroke(ring))
            val half = 7.5.dp.toPx()
            if (recording) {
                drawRect(Color.White, center - Offset(half, half), Size(half * 2f, half * 2f))
            } else {
                drawCircle(Color.White, half)
            }
        }
    }
}

/** How long the recording has run, in a dark pill with a red dot. */
@Composable
private fun RecordingTime(
    since: Long,
    now: () -> Long,
) {
    val elapsed by rememberRecordedMs(since, now)
    val time = formatClock(elapsed)
    val said = stringResource(R.string.player_recording_for, time)
    Row(
        Modifier
            .background(OverVisualPill, CircleShape)
            .heightIn(min = 40.dp)
            .padding(horizontal = GeodeSpacing.M)
            .clearAndSetSemantics { contentDescription = said },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Canvas(Modifier.size(11.dp)) { drawCircle(DOT_RED) }
        Text(time, style = MaterialTheme.typography.titleSmall, color = Color.White)
    }
}

/**
 * [color] behind this, so white text on it reads over any frame of the visual: dark enough already where this starts,
 * however tall its text makes it, [end] at its foot, and fading out above it so no edge shows. [strength] is read as it
 * draws. Tied to what lies on it and not a height of its own, which long names and large text used to outgrow.
 */
private fun Modifier.shadedBehind(
    color: Color,
    end: Float,
    strength: () -> Float,
): Modifier =
    drawWithCache {
        val rise = SHADE_RISE.toPx()
        val tall = size.height + rise
        val shade =
            Brush.verticalGradient(
                0f to color.copy(alpha = 0f),
                rise / tall to color.copy(alpha = SHADE_AT_TEXT),
                1f to color.copy(alpha = end),
                startY = -rise,
                endY = size.height,
            )
        onDrawBehind {
            val now = strength()
            if (now > 0f) drawRect(shade, Offset(0f, -rise), Size(size.width, tall), alpha = now)
        }
    }

/** Behind a word or two on the visual itself, with no shade under them: dark enough for small white text on a white frame. */
internal val OverVisualPill = OverVisualDark.copy(alpha = 0.68f)
private val SHADE_RISE = 96.dp
private const val SHADE_AT_TEXT = 0.62f
private const val SHADE_END = 0.86f
private val RECORD = 72.dp
private val COLUMN_MAX = 520.dp
private val FLAT_BUTTONS = 360.dp
private val RECORD_RED = Color(0xFFC8322B)
private val DOT_RED = Color(0xFFFF6257)
