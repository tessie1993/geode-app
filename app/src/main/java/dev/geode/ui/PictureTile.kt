@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.geode.ui.theme.GeodeSpacing

/** What a [PictureTile] says and shows of its state. */
internal class TileFace(
    val styleId: String,
    val title: String,
    /** A quieter second line. */
    val detail: String? = null,
    /** Framed in the accent: this is what the visual shows. */
    val chosen: Boolean = false,
    val locked: Boolean = false,
)

/**
 * A style's picture to the edges with a name over the foot of it: the tile Styles and Presets share, so a style and
 * a preset of it look alike. The caller's [modifier] makes it a control; [end] stands beside the name, and a 48 dp
 * button there keeps its whole target inside the tile.
 */
@Composable
internal fun PictureTile(
    face: TileFace,
    modifier: Modifier = Modifier,
    end: @Composable RowScope.() -> Unit = {},
) {
    val accent = MaterialTheme.colorScheme.primary
    Box(
        modifier.fillMaxWidth().aspectRatio(TILE_SHAPE).drawWithContent {
            drawContent()
            if (face.chosen) {
                val frame = FRAME.toPx()
                drawRect(accent, Offset(frame / 2f, frame / 2f), Size(size.width - frame, size.height - frame), style = Stroke(frame))
            }
        },
    ) {
        StylePicture(face.styleId, Modifier.matchParentSize())
        Box(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .fillMaxHeight(SCRIM_SHARE)
                .background(TILE_SCRIM),
        )
        // The app's one ♛ (shared with Customize), so Pro reads the same on every page.
        if (face.locked) {
            ProCrown(
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(6.dp)
                    .background(OverVisualPill, CircleShape)
                    .padding(vertical = 4.dp),
            )
        }
        Row(Modifier.align(Alignment.BottomStart).fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f).padding(start = 10.dp, end = GeodeSpacing.XS, bottom = GeodeSpacing.S)) {
                Text(
                    face.title,
                    style = MaterialTheme.typography.titleSmall,
                    color = Color.White,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                face.detail?.let {
                    Text(
                        it,
                        style = MaterialTheme.typography.bodySmall,
                        color = Color.White.copy(alpha = DETAIL_INK),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
            end()
        }
    }
}

/** The narrowest tile, and the gap between two. */
internal val TILE_MIN = 150.dp
internal val TILE_GAP = 2.dp
private val FRAME = 3.dp

/** A tile's width over its height. */
private const val TILE_SHAPE = 1.13f
private const val SCRIM_SHARE = 0.5f
private const val DETAIL_INK = 0.8f
private val TILE_SCRIM = Brush.verticalGradient(listOf(OverVisualDark.copy(alpha = 0f), OverVisualDark.copy(alpha = 0.85f)))
