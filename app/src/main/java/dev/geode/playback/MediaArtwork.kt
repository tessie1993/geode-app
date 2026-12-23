package dev.geode.playback

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import androidx.core.net.toUri
import dev.geode.util.setLocalSource

object MediaArtwork {
    /**
     * Media-item extras key carrying the track's own content URI, so [SessionBitmapLoader] can
     * pull artwork out of the file's embedded picture.
     *
     * The obvious encoding — `setArtworkUri(trackUri)` — is wrong: media3 republishes
     * `artworkUri` to the platform session as `METADATA_KEY_ALBUM_ART_URI`, and every
     * out-of-process consumer (system media controls, AVRCP) then tries to image-decode an
     * audio file. On the OPPO CPH2797 that produced a steady stream of SystemUI
     * `ImageDecoder.DecodeException: 'unimplemented'` failures — ~60 in one short session.
     * Keeping the URI in extras keeps it private to our own loader; media3 still hands the
     * decoded bitmap to the platform as `METADATA_KEY_ALBUM_ART`.
     */
    const val EXTRA_EMBEDDED_ART_URI: String = "dev.geode.playback.EMBEDDED_ART_URI"

    /** Extras announcing that [uri]'s embedded picture is this item's artwork source. */
    fun embeddedArtExtras(uri: String): Bundle = Bundle(1).apply { putString(EXTRA_EMBEDDED_ART_URI, uri) }

    fun decodeEmbedded(
        context: Context,
        uri: String,
        maxPx: Int = DEFAULT_MAX_PX,
    ): Bitmap? = runCatching { decodeEmbeddedOrThrow(context, uri, maxPx) }.getOrNull()

    /**
     * Null when the file has no picture, or one past the limits of [artworkSampleSize]; a file that
     * cannot be read, or a decode that fails, throws.
     */
    fun decodeEmbeddedOrThrow(
        context: Context,
        uri: String,
        maxPx: Int = DEFAULT_MAX_PX,
    ): Bitmap? {
        val retriever = android.media.MediaMetadataRetriever()
        val bytes =
            try {
                retriever.setLocalSource(context, uri.toUri())
                retriever.embeddedPicture
            } finally {
                retriever.release()
            } ?: return null
        return decodeBytesOrThrow(bytes, maxPx)
    }

    fun decodeBytes(
        bytes: ByteArray,
        maxPx: Int = DEFAULT_MAX_PX,
    ): Bitmap? = runCatching { decodeBytesOrThrow(bytes, maxPx) }.getOrNull()

    private fun decodeBytesOrThrow(
        bytes: ByteArray,
        maxPx: Int,
    ): Bitmap? {
        // The retriever hands the picture over whole, so its size can only be refused, not bounded, here.
        if (bytes.size > MAX_ENCODED_BYTES) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val sample = artworkSampleSize(bytes.size, bounds.outWidth, bounds.outHeight, maxPx)
        if (sample == 0) return null
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    /**
     * The `inSampleSize` that decodes a [width] x [height] picture of [encodedBytes] to under twice
     * [maxPx] on its longer side, or 0 when it is not decoded at all: no picture, or one past
     * [MAX_ENCODED_BYTES] or [MAX_SOURCE_PIXELS]. The picture comes out of a file anyone may have
     * made, and a decoder's working memory follows the picture's own size, not the sampled one.
     */
    internal fun artworkSampleSize(
        encodedBytes: Int,
        width: Int,
        height: Int,
        maxPx: Int,
    ): Int {
        if (encodedBytes > MAX_ENCODED_BYTES || width <= 0 || height <= 0) return 0
        if (width.toLong() * height.toLong() > MAX_SOURCE_PIXELS) return 0
        val longest = maxOf(width, height)
        val target = maxPx.coerceIn(1, MAX_DECODED_PX)
        var sample = 1
        while (longest / (sample * 2) >= target) sample *= 2
        return sample
    }

    const val DEFAULT_MAX_PX: Int = 384

    /** Cover art runs from tens of kilobytes to a few megabytes; a scan at print size is still under this. */
    internal const val MAX_ENCODED_BYTES: Int = 16 * 1024 * 1024

    /** 4900 x 4900: above any cover art, below what a decoder needs hundreds of megabytes to open. */
    internal const val MAX_SOURCE_PIXELS: Long = 24_000_000L

    /** The longest side any caller may ask for; the decoded bitmap is under twice this on each side. */
    internal const val MAX_DECODED_PX: Int = 2048
}
