package dev.geode.ui.theme

import androidx.compose.material3.Icon
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.unit.dp

/**
 * The app's own icons: one thin rounded line on a 24-unit grid, so a row of them stays quiet beside the
 * visual. The transport ([solid]) is filled, as every player draws it. [dots] are drawn with a heavier pen
 * (the three of "more", a die's pips). Each vector is built the first time it is drawn, then kept.
 */
enum class LineIcon(
    private val path: String,
    private val dots: String = "",
    private val solid: Boolean = false,
    private val mirrored: Boolean = false,
) {
    LIBRARY("M4 5v14M8.5 5v14M13 5.5l5.5 13"),
    LOOKS(
        "M2.5 12s3.5-6.5 9.5-6.5S21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z" +
            "M14.8 12a2.8 2.8 0 1 1-5.6 0a2.8 2.8 0 1 1 5.6 0z",
    ),
    SOUND("M6 4v16M12 4v16M18 4v16M3.5 9h5M9.5 15h5M15.5 8h5"),
    STUDIO("M3.5 6.5h17v12h-17zM10 9.8v5.4l4.6-2.7z"),
    MORE("", dots = "M12 5.5v.01M12 12v.01M12 18.5v.01"),
    FULL_SCREEN("M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"),
    LEAVE_FULL_SCREEN("M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"),
    LEFT("M14.5 5.5 8 12l6.5 6.5", mirrored = true),
    RIGHT("M9.5 5.5 16 12l-6.5 6.5", mirrored = true),
    DOWN("m6 9.5 6 6 6-6"),
    HEART("M12 19.5S4 15 4 9.4A4.2 4.2 0 0 1 12 7.6a4.2 4.2 0 0 1 8 1.8c0 5.6-8 10.1-8 10.1z"),
    SEARCH("M16.8 10.8a6 6 0 1 1-12 0a6 6 0 1 1 12 0zM15.3 15.3l4.7 4.7"),
    SHUFFLE(
        "M3.5 7h3.2c4.6 0 5.6 10 10.4 10h3M3.5 17h3.2c1.8 0 3-1.5 4-3.2M13.2 9.6c1-1.5 2.2-2.6 3.9-2.6h3" +
            "M17.8 4.4l2.7 2.6-2.7 2.6M17.8 14.4l2.7 2.6-2.7 2.6",
    ),
    REPEAT("M4 11.5V10a3 3 0 0 1 3-3h13M20 12.5V14a3 3 0 0 1-3 3H4M17.4 4.4l2.6 2.6-2.6 2.6M6.6 14.4 4 17l2.6 2.6"),
    REPEAT_ONE(
        "M4 11.5V10a3 3 0 0 1 3-3h13M20 12.5V14a3 3 0 0 1-3 3H4M17.4 4.4l2.6 2.6-2.6 2.6M6.6 14.4 4 17l2.6 2.6" +
            "M10.8 10.6l1.4-.9v4.7",
    ),
    QUEUE("M4 6.5h16M4 12h16M4 17.5h9", mirrored = true),
    DICE("M4.5 4.5h15v15h-15z", dots = "M9 9v.01M15 15v.01M15 9v.01M9 15v.01"),
    TRACK(
        "M9.5 17.5V6l9-1.5V16M9.5 17.5a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0zM18.5 16a2.5 2.5 0 1 1-5 0a2.5 2.5 0 1 1 5 0z",
    ),
    ALBUM("M20.2 12a8.2 8.2 0 1 1-16.4 0a8.2 8.2 0 1 1 16.4 0zM14.2 12a2.2 2.2 0 1 1-4.4 0a2.2 2.2 0 1 1 4.4 0z"),
    ARTIST("M15.8 8.3a3.8 3.8 0 1 1-7.6 0a3.8 3.8 0 1 1 7.6 0zM4.5 20c.8-4 3.8-5.8 7.5-5.8s6.7 1.8 7.5 5.8"),
    FOLDER("M3.5 6.5h6l2 2.3h9v10h-17z"),
    DUPLICATE("M8.5 8.5h11v11h-11zM15.5 8.5v-4h-11v11h4"),
    UNDO("M8.7 4.8 4.5 9l4.2 4.2M4.5 9h9.3a5 5 0 0 1 0 10H9.5", mirrored = true),
    CLOSE("M6 6l12 12M18 6 6 18"),
    BOOKMARK("M6.5 4h11v16L12 15.8 6.5 20z"),
    CHECK("M5 12.5l4.7 4.7L19 7.5"),
    PLAY("M7 4.5v15l12.5-7.5z", solid = true),
    PAUSE("M6.5 4.5h4v15h-4zM13.5 4.5h4v15h-4z", solid = true),
    NEXT("M5 5v14l10-7zM16.5 5h2.8v14h-2.8z", solid = true),
    PREVIOUS("M19 5v14L9 12zM4.7 5h2.8v14H4.7z", solid = true),
    STOP("M6 6h12v12H6z", solid = true),
    ;

    val vector: ImageVector by lazy { build(filled = solid) }

    /** The same outline filled in: a favourite that is on. */
    val filled: ImageVector by lazy { build(filled = true) }

    private fun build(filled: Boolean): ImageVector {
        val ink = SolidColor(Color.Black)
        val icon =
            ImageVector.Builder(
                name = name,
                defaultWidth = GRID.dp,
                defaultHeight = GRID.dp,
                viewportWidth = GRID,
                viewportHeight = GRID,
                autoMirror = mirrored,
            )
        if (path.isNotEmpty()) {
            icon.addPath(
                pathData = addPathNodes(path),
                fill = if (filled) ink else null,
                stroke = if (solid) null else ink,
                strokeLineWidth = LINE,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round,
            )
        }
        if (dots.isNotEmpty()) {
            icon.addPath(pathData = addPathNodes(dots), stroke = ink, strokeLineWidth = DOT, strokeLineCap = StrokeCap.Round)
        }
        return icon.build()
    }

    private companion object {
        const val GRID = 24f
        const val LINE = 1.7f
        const val DOT = 2.6f
    }
}

@Composable
fun LineIconArt(
    icon: LineIcon,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    tint: Color = LocalContentColor.current,
    filled: Boolean = false,
) {
    Icon(if (filled) icon.filled else icon.vector, contentDescription, modifier, tint = tint)
}
