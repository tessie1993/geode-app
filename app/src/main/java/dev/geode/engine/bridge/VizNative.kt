package dev.geode.engine.bridge

// The JNI declarations of geode_viz_jni.cpp for the renderer and its scene.
object VizNative {
    init {
        GeodeNative.ensureLoaded()
    }

    /** [assets] is the app's `android.content.res.AssetManager`; typed as Any because this module has no Android SDK. */
    external fun vizCreate(
        assets: Any,
        cacheDir: String,
    ): Long

    external fun vizDestroy(handle: Long)

    external fun vizSetParams(
        handle: Long,
        values: FloatArray,
    )

    external fun vizSetReducedMotion(
        handle: Long,
        on: Boolean,
    )

    external fun vizTakeDirectorStyleMoments(handle: Long): Int

    external fun vizWriteAudio(
        handle: Long,
        interleaved: FloatArray,
        frames: Int,
        channels: Int,
        sampleRate: Int,
    )

    /** Settings › Audio's saved tuning (null: the engine's defaults), resolved natively as [SoundNative.soundTuningResolve]. */
    external fun vizSetSoundTuning(
        handle: Long,
        saved: FloatArray?,
    )

    /** The style a live surface draws, latched: each [vizFrame] asks for it until the renderer can draw it. Any thread. */
    external fun vizRequestScene(
        handle: Long,
        sceneId: String,
    )

    /**
     * The user's whole look (geode_viz_set_look): native passes on only the parts that differ from the look set last
     * on this handle, all of them on a new one. Any thread.
     */
    external fun vizSetLook(
        handle: Long,
        sceneId: String,
        params: FloatArray,
        tuning: FloatArray?,
        reducedMotion: Boolean,
    )

    /**
     * The look a renderer starts on before one is set, a line each: scene id, then the shell's visual defaults: attack,
     * decay, style timer s, playlist interval s and the preset morph's longest s.
     */
    external fun vizLookDefaults(): String

    /**
     * One whole live frame into framebuffer 0 (geode_viz_frame, `core/viz/frame/LiveFrame`), GL thread: the
     * renderer hears [ring] (0: nothing) and draws with what was pushed to it. [pacedFps] is the
     * rate the display last presented this surface at (0 not known) and [capFps] the surface's own cap (the same for a fixed
     * rate). Answers the `FRAME_*` events; act on a bit only when it is set.
     */
    external fun vizFrame(
        handle: Long,
        ring: Long,
        pacedFps: Float,
        capFps: Float,
    ): Int

    external fun vizSetOffscreen(
        handle: Long,
        on: Boolean,
    )

    external fun vizLastError(handle: Long): String

    external fun vizSurfaceCreated(handle: Long)

    external fun vizSurfaceChanged(
        handle: Long,
        width: Int,
        height: Int,
    )

    external fun vizSetScene(
        handle: Long,
        sceneId: String,
    ): Boolean

    external fun vizRender(
        handle: Long,
        timeSeconds: Double,
        targetFbo: Int,
    )

    /**
     * Full-frame RGBA8 underlay blended UNDER/INTO the scene: [blend] 0 = screen (replaces the scene
     * where it is black), 1 = multiply, 2 = add; [amount] 0..1. `pixels` is Android's `Bitmap.getPixels`
     * ARGB layout, width*height entries; null (or a non-positive size) clears it. Any thread; latched
     * for the next frame.
     */
    external fun vizSetUnderlay(
        handle: Long,
        pixels: IntArray?,
        width: Int,
        height: Int,
        blend: Int,
        amount: Float,
    )

    // Background image bake (core/viz/Underlay): pure, any thread, before vizSetUnderlay.

    /** The centred crop of a [srcW]x[srcH] picture to [targetW]:[targetH]'s aspect, as `[x, y, width, height]`. */
    external fun underlayCropRect(
        srcW: Int,
        srcH: Int,
        targetW: Int,
        targetH: Int,
    ): IntArray

    /**
     * BitmapFactory's power-of-two `inSampleSize` for a [srcW]x[srcH] picture: [fit] false, the largest leaving both
     * sides at least the target (the underlay); true, the smallest bringing both within it (the artwork).
     */
    external fun underlaySampleSize(
        srcW: Int,
        srcH: Int,
        targetW: Int,
        targetH: Int,
        fit: Boolean,
    ): Int

    /** Blurs, then dims, [pixels] (ARGB, [width]x[height]) in place; 0 skips either step. */
    external fun underlayFinish(
        pixels: IntArray,
        width: Int,
        height: Int,
        blurRadius: Int,
        dim: Float,
    )

    /** The background controls' ranges: amount and dim 0..1 (NaN = 0), blur 0..[underlayBlurMax]. */
    external fun underlayClampAmount(amount: Float): Float

    external fun underlayClampDim(dim: Float): Float

    external fun underlayClampBlur(radius: Int): Int

    external fun underlayBlurMax(): Int

    /** The background blends [vizSetUnderlay] takes, 0 until this count: 0 screen, 1 multiply, 2 add. */
    external fun underlayBlendCount(): Int

    /** The name a blend is saved under; [underlayBlendOf] reads it back (an unknown or null name is 0). */
    external fun underlayBlendName(blend: Int): String

    external fun underlayBlendOf(name: String?): Int

    /** Mirrors GEODE_DEATH_*: a verdict on one exit record, for the style quarantine. */
    const val DEATH_UNKNOWN = 0
    const val DEATH_OTHER = 1
    const val DEATH_CRASH = 2

    /**
     * How recent processes died, once per process (core/viz/gl/StyleQuarantine): per record its pid, time (ms since
     * the epoch) and a `DEATH_*` verdict. Only [DEATH_CRASH] strikes; [DEATH_UNKNOWN] keeps the evidence.
     */
    external fun styleQuarantineDeaths(
        pids: IntArray,
        timesMs: LongArray,
        verdicts: IntArray,
    )

    /** The pids of dead processes whose quarantine sentinels wait under [cacheDir]: the only exit records to read. */
    external fun styleQuarantineSuspects(cacheDir: String): IntArray

    /** The styles every user may keep (FreeTier), one id a line: a proven one stands in for a quarantined style. */
    external fun styleQuarantineFreeStyles(ids: String)

    /**
     * The styles the user is likely to open next, nearest first, one id a line: the stage compiles their shaders ahead
     * while it is calm (`geode_styles_ahead`). Each call replaces the last.
     */
    external fun stylesAhead(ids: String)
}
