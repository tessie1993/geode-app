package dev.geode.viz

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.net.Uri
import dev.geode.engine.bridge.VideoExportNative
import dev.geode.engine.bridge.VizNative
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The user's background image choice, not yet decoded - an export decodes it at its own render size. */
data class BackgroundExportSpec(
    val uri: Uri,
    val blend: String,
    val amount: Float,
    val blurRadius: Int,
    val dim: Float,
)

/**
 * A decoded background image, ready to upload: ARGB pixels, [width]x[height] apart.
 *
 * A plain class, not a data class: [pixels] is a large array, and the compiler-generated
 * equals()/hashCode() a data class would get compare it by reference anyway, which is misleading.
 */
class BackgroundPixels(
    val pixels: IntArray,
    val width: Int,
    val height: Int,
)

/**
 * Decodes a user-picked background image to exactly `renderWidth`x`renderHeight` ARGB pixels for
 * `NativeViz.setUnderlay` (live) or the offscreen renderer's equivalent (export, at export size).
 *
 * Every call runs on [Dispatchers.IO]; nothing here ever runs on Main. Only the platform's part is
 * here (decode, the cut and filtered scale, reading the pixels); where to cut, the blur and the dim are
 * native (core/viz/Underlay), so one bake serves the live underlay and every export.
 */
object BackgroundImage {
    /**
     * [decode]s [spec] at [width]x[height] and hands it to the export [job] (null clears it). At 4K it is 33 MB, so
     * nothing here keeps the pixels while the frames render.
     */
    suspend fun handToExport(
        context: Context,
        job: Long,
        spec: BackgroundExportSpec?,
        width: Int,
        height: Int,
    ) {
        val picture = spec?.let { decode(context, it.uri, width, height, it.blurRadius, it.dim) }
        val blend = if (picture != null) VizNative.underlayBlendOf(spec.blend) else 0
        VideoExportNative.videoExportSetUnderlay(job, picture?.pixels, width, height, blend, spec?.amount ?: 0f)
    }

    suspend fun decode(
        context: Context,
        uri: Uri,
        renderWidth: Int,
        renderHeight: Int,
        blurRadius: Int,
        dim: Float,
    ): BackgroundPixels? =
        withContext(Dispatchers.IO) {
            val targetW = renderWidth.coerceAtLeast(1)
            val targetH = renderHeight.coerceAtLeast(1)
            val bounds = boundsOf(context, uri) ?: return@withContext null
            val sample = VizNative.underlaySampleSize(bounds.outWidth, bounds.outHeight, targetW, targetH, fit = false)
            val cropped =
                decodeCrop(context, uri, bounds, sample, targetW, targetH)
                    ?: decodeWholeThenCrop(context, uri, sample, targetW, targetH)
                    ?: return@withContext null
            val scaled =
                if (cropped.width == targetW && cropped.height == targetH) {
                    cropped
                } else {
                    Bitmap.createScaledBitmap(cropped, targetW, targetH, true).also {
                        if (it !== cropped) cropped.recycle()
                    }
                }
            val out = IntArray(targetW * targetH)
            scaled.getPixels(out, 0, targetW, 0, 0, targetW, targetH)
            scaled.recycle()
            // Blur, then dim, natively (core/viz/Underlay), the same bake for live and export.
            VizNative.underlayFinish(out, targetW, targetH, blurRadius, dim)
            BackgroundPixels(out, targetW, targetH)
        }

    private fun boundsOf(
        context: Context,
        uri: Uri,
    ): BitmapFactory.Options? =
        context.contentResolver
            .openInputStream(uri)
            ?.use { stream ->
                BitmapFactory.Options().apply { inJustDecodeBounds = true }.also { BitmapFactory.decodeStream(stream, null, it) }
            }?.takeIf { it.outWidth > 0 && it.outHeight > 0 }

    /**
     * Decodes only the part of [uri] that is shown, at [sample]. A portrait screen cuts most of a landscape photo
     * away, and a panorama decoded whole is hundreds of megabytes for the strip that is kept. Null when the format
     * has no region decoder (a GIF, an interlaced PNG): the whole picture is decoded then.
     */
    private fun decodeCrop(
        context: Context,
        uri: Uri,
        bounds: BitmapFactory.Options,
        sample: Int,
        targetW: Int,
        targetH: Int,
    ): Bitmap? =
        runCatching {
            context.contentResolver.openInputStream(uri)?.use { stream ->
                val decoder = BitmapRegionDecoder.newInstance(stream) ?: return@use null
                try {
                    // The rect is in the full picture's pixels, so it is cut from the size the decoder reads.
                    check(decoder.width == bounds.outWidth && decoder.height == bounds.outHeight) { "the sizes disagree" }
                    val r = VizNative.underlayCropRect(decoder.width, decoder.height, targetW, targetH)
                    decoder.decodeRegion(
                        Rect(r[0], r[1], r[0] + r[2], r[1] + r[3]),
                        BitmapFactory.Options().apply { inSampleSize = sample },
                    )
                } finally {
                    decoder.recycle()
                }
            }
        }.getOrNull()

    /** The whole picture at core/viz/Underlay's subsample, which leaves it at least as big as the target, then the cut. */
    private fun decodeWholeThenCrop(
        context: Context,
        uri: Uri,
        sample: Int,
        targetW: Int,
        targetH: Int,
    ): Bitmap? {
        val whole =
            context.contentResolver.openInputStream(uri)?.use { stream ->
                BitmapFactory.decodeStream(stream, null, BitmapFactory.Options().apply { inSampleSize = sample })
            } ?: return null
        return centerCropToAspect(whole, targetW, targetH).also { if (it !== whole) whole.recycle() }
    }

    /** Cuts [src] to [targetW]:[targetH]'s aspect at the centred rect core/viz/Underlay picks; never upsizes. */
    private fun centerCropToAspect(
        src: Bitmap,
        targetW: Int,
        targetH: Int,
    ): Bitmap {
        val r = VizNative.underlayCropRect(src.width, src.height, targetW, targetH)
        return if (r[2] == src.width && r[3] == src.height) src else Bitmap.createBitmap(src, r[0], r[1], r[2], r[3])
    }
}
