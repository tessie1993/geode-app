package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.geode.R
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon

/**
 * Where the parts of Looks go. Upright: [header], the visual in a band under it, then [page]. Wider than tall with
 * room for both ([sideBySide]): the visual at the start, header and page beside it. With the options hidden the
 * visual has the whole screen. Upright without [band], header and page have it all and the visual waits: a search's
 * results need the height the keyboard leaves.
 *
 * One layout and not three, so [stage] stays the same composable through all of them: a gesture, the TV remote's
 * focus and a running recording go on as full screen opens or the phone turns.
 */
@Composable
internal fun LooksLayout(
    optionsShown: Boolean,
    stage: @Composable (side: Boolean) -> Unit,
    header: @Composable () -> Unit,
    page: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    band: Boolean = true,
) {
    BoxWithConstraints(modifier.fillMaxSize()) {
        val side = optionsShown && sideBySide(maxWidth, maxHeight)
        Layout(
            content = {
                Box { stage(side) }
                if (optionsShown) {
                    val edge = WindowInsetsSides.Top + if (side) WindowInsetsSides.End else WindowInsetsSides.Horizontal
                    Box(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(edge))) { header() }
                    val foot = WindowInsetsSides.Bottom + if (side) WindowInsetsSides.End else WindowInsetsSides.Horizontal
                    Box(Modifier.windowInsetsPadding(WindowInsets.safeDrawing.only(foot))) { page() }
                }
            },
        ) { parts, constraints ->
            val w = constraints.maxWidth
            val h = constraints.maxHeight
            if (parts.size == 1) {
                val alone = parts[0].measure(Constraints.fixed(w, h))
                return@Layout layout(w, h) { alone.place(0, 0) }
            }
            val panel = if (side) panelWidth(w.toDp()).roundToPx() else w
            val head = parts[1].measure(Constraints(minWidth = panel, maxWidth = panel, maxHeight = h))
            val open =
                when {
                    side -> h
                    band -> bandHeight(h.toDp()).roundToPx().coerceAtMost((h - head.height).coerceAtLeast(0))
                    else -> 0
                }
            val live = parts[0].measure(Constraints.fixed(if (side) w - panel else w, open))
            val pageTop = if (side) head.height else head.height + open
            val body = parts[2].measure(Constraints.fixed(panel, (h - pageTop).coerceAtLeast(0)))
            layout(w, h) {
                live.placeRelative(0, if (side) 0 else head.height)
                head.placeRelative(w - panel, 0)
                body.placeRelative(w - panel, pageTop)
            }
        }
    }
}

/** Whether the visual and its options fit beside each other: wider than tall, with a usable half for each. */
internal fun sideBySide(
    width: Dp,
    height: Dp,
): Boolean = width > height && width >= SIDE_MIN_WIDTH

/** The options' width beside the visual in a window [width] wide: about two fifths of it, never too narrow for its rows. */
internal fun panelWidth(width: Dp): Dp = (width * PANEL_SHARE).coerceIn(PANEL_MIN, PANEL_MAX).coerceAtMost(width * PANEL_MOST)

/** The visual's band above the page in a window [height] tall. */
internal fun bandHeight(height: Dp): Dp = (height * BAND_SHARE).coerceIn(BAND_MIN, BAND_MAX)

/**
 * What the band says over the visual: the style's name, one [line] about it ([BandLine]), whether it is a favourite,
 * and the way to full screen. Everything but the two buttons lets the touch through to the visual.
 */
@Composable
internal fun OnNow(
    name: String,
    favourite: Boolean,
    onFavourite: () -> Unit,
    onFullScreen: () -> Unit,
    modifier: Modifier = Modifier,
    line: @Composable () -> Unit = { BandLine(stringResource(R.string.looks_on_now)) },
) {
    Box(Modifier.fillMaxSize()) {
        Box(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(SCRIM)
                .background(SCRIM_BRUSH),
        )
        Box(modifier.fillMaxSize()) {
            OverVisualButton(
                LineIcon.FULL_SCREEN,
                stringResource(R.string.player_full_screen),
                onFullScreen,
                Modifier.align(Alignment.TopEnd).padding(GeodeSpacing.S),
            )
            Row(
                Modifier.align(Alignment.BottomStart).padding(start = ScreenMargin, end = GeodeSpacing.S, bottom = GeodeSpacing.S),
                verticalAlignment = Alignment.Bottom,
            ) {
                Column(Modifier.weight(1f).padding(bottom = GeodeSpacing.XS).semantics(mergeDescendants = true) { }) {
                    Text(
                        name,
                        style = MaterialTheme.typography.headlineSmall,
                        color = Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    line()
                }
                LineIconButton(
                    LineIcon.HEART,
                    stringResource(if (favourite) R.string.styles_favourite_remove else R.string.styles_favourite_add),
                    onFavourite,
                    tint = if (favourite) MaterialTheme.colorScheme.primary else Color.White,
                    filled = favourite,
                )
            }
        }
    }
}

/** The small line under the band's name. */
@Composable
internal fun BandLine(text: String) {
    Text(text, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
}

private val SIDE_MIN_WIDTH = 520.dp
private const val PANEL_SHARE = 0.4f
private const val PANEL_MOST = 0.62f
internal val PANEL_MIN = 340.dp
internal val PANEL_MAX = 480.dp
private const val BAND_SHARE = 0.26f
private val BAND_MIN = 120.dp
private val BAND_MAX = 280.dp
private val SCRIM = 110.dp

/** Dark enough where the two lines of text start that they read over a white frame. */
private val SCRIM_BRUSH =
    Brush.verticalGradient(
        0f to OverVisualDark.copy(alpha = 0f),
        0.4f to OverVisualDark.copy(alpha = 0.62f),
        1f to OverVisualDark.copy(alpha = 0.86f),
    )
