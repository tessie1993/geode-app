@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import android.content.Context
import android.graphics.ImageDecoder
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import dev.geode.data.ByteBudgetCache
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.FileNotFoundException

/**
 * A picture of every style, one frame of its own shader (`assets/thumbs/<style id>.webp`). Decoded off the main
 * thread and kept while they fit in [MAX_BYTES]; a style with no picture is remembered as having none.
 */
internal object StylePictures {
    private const val MAX_BYTES = 12L * 1024 * 1024
    private const val MAX_MISSES = 500
    private val decode = Dispatchers.IO.limitedParallelism(2)
    private val cache = ByteBudgetCache<String, ImageBitmap>(MAX_BYTES, MAX_MISSES) { it.width.toLong() * it.height * 4 }

    fun peek(id: String): ImageBitmap? = cache.peek(id)

    fun clear() = cache.clear()

    suspend fun load(
        context: Context,
        id: String,
    ): ImageBitmap? = cache.get(id) { withContext(decode) { read(context, id) } }

    private fun read(
        context: Context,
        id: String,
    ): ImageBitmap? =
        try {
            // Hardware bitmaps live outside the heap and draw without an upload on the UI thread.
            ImageDecoder
                .decodeBitmap(ImageDecoder.createSource(context.assets, "thumbs/$id.webp")) { decoder, _, _ ->
                    decoder.allocator = ImageDecoder.ALLOCATOR_HARDWARE
                }.asImageBitmap()
        } catch (_: FileNotFoundException) {
            null
        }
}

/** Style [id]'s picture, filling its place; until it is read, or for a style with none, a quiet tile in its own colours. */
@Composable
internal fun StylePicture(
    id: String,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val picture by produceState(StylePictures.peek(id), id) {
        // Set first: the state outlives a change of [id], and would go on showing the style before it.
        value = StylePictures.peek(id)
        if (value == null) value = StylePictures.load(context, id)
    }
    Box(modifier) {
        val shown = picture
        if (shown != null) {
            Image(shown, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        } else {
            Box(Modifier.fillMaxSize().background(placeholderBrush(id)), contentAlignment = Alignment.Center) {
                LineIconArt(LineIcon.LOOKS, null, Modifier.size(40.dp), tint = Color.White.copy(alpha = 0.4f))
            }
        }
    }
}
