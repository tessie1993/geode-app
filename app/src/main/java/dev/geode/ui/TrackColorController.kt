package dev.geode.ui

import android.app.Application
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import dev.geode.R
import dev.geode.engine.bridge.VizNative
import dev.geode.model.SceneParams
import dev.geode.playback.MediaArtwork
import dev.geode.util.setLocalSource
import dev.geode.viz.ArtPalette
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt

internal class TrackColorController(
    private val application: Application,
    private val scope: CoroutineScope,
    private val host: Host,
) {
    interface Host {
        val currentUri: Uri?
        val params: SceneParams

        /** A discrete edit: one undo step of its own. */
        fun commitSceneParams(params: SceneParams)
    }

    private val _artPaletteNote = MutableStateFlow<String?>(null)
    val artPaletteNote: StateFlow<String?> = _artPaletteNote

    fun applyArtworkPalette() {
        val uri =
            host.currentUri ?: run {
                _artPaletteNote.value = application.getString(R.string.palette_art_nothing_playing)
                return
            }
        scope.launch(Dispatchers.IO) {
            val pixels = artworkPixels(uri)
            val extracted = pixels?.let { ArtPalette.extract(it) }
            withContext(Dispatchers.Main) {
                if (host.currentUri != uri) return@withContext
                when {
                    pixels == null -> _artPaletteNote.value = application.getString(R.string.palette_art_no_artwork)
                    extracted == null ->
                        _artPaletteNote.value =
                            application.getString(R.string.palette_art_greyscale)
                    else -> {
                        host.commitSceneParams(
                            host.params.withGradient(extracted.baseHue, extracted.span),
                        )
                        _artPaletteNote.value =
                            application.getString(R.string.palette_art_taken, (extracted.confidence * 100).roundToInt())
                    }
                }
            }
        }
    }

    private fun artworkPixels(uri: Uri): IntArray? {
        val bmp = artwork(uri, ART_SAMPLE_SIZE) ?: return null
        val out = IntArray(bmp.width * bmp.height)
        bmp.getPixels(out, 0, bmp.width, 0, 0, bmp.width, bmp.height)
        bmp.recycle()
        return out
    }

    private fun artwork(
        uri: Uri,
        maxSide: Int,
    ): Bitmap? =
        runCatching {
            val retriever = MediaMetadataRetriever()
            val bytes =
                try {
                    retriever.setLocalSource(application, uri)
                    retriever.embeddedPicture
                } finally {
                    retriever.release()
                } ?: return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (MediaArtwork.artworkSampleSize(bytes.size, bounds.outWidth, bounds.outHeight, maxSide) == 0) return null
            val sample = VizNative.underlaySampleSize(bounds.outWidth, bounds.outHeight, maxSide, maxSide, fit = true)
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
        }.getOrNull()

    private companion object {
        const val ART_SAMPLE_SIZE = 128
    }
}
