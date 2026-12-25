package dev.geode.engine.bridge

// The JNI declarations of geode_viz_jni.cpp for style parameters and their undo.
object ParamsNative {
    init {
        GeodeNative.ensureLoaded()
    }

    /** Every scene param at its default, as a new `geode_viz_set_params` frame (`geode_params_defaults`, core/viz/Params). */
    external fun paramsDefaults(): FloatArray

    /** Param [name] of the params [frame], an int or a flag as a float; NaN for a name with no live row (`geode_params_get`). */
    external fun paramsGet(
        frame: FloatArray,
        name: String,
    ): Float

    /** Param [name] of [frame] as the int native reads it as; 0 for a name with no live row (`geode_params_get_int`). */
    external fun paramsGetInt(
        frame: FloatArray,
        name: String,
    ): Int

    /** Param [name] of [frame] as the flag native reads it as; false for a name with no live row (`geode_params_get_flag`). */
    external fun paramsGetFlag(
        frame: FloatArray,
        name: String,
    ): Boolean

    /** [frame] with param [name] at [value], as a new frame; null for a name with no live row (`geode_params_set`). */
    external fun paramsSet(
        frame: FloatArray,
        name: String,
        value: Float,
    ): FloatArray?

    /**
     * The hue base a palette slot draws: [override] when it is >= 0, else built-in palette [palette]'s, the
     * index clamped into the table (`geode_params_palette_base`, core/viz/Params). Pure.
     */
    external fun paramsPaletteBase(
        palette: Int,
        override: Float,
    ): Float

    /** [paramsPaletteBase] for the hue span (`geode_params_palette_range`). */
    external fun paramsPaletteRange(
        palette: Int,
        override: Float,
    ): Float

    /** True when the params [frame] draws its own palette, a hue override or a first stop set (`geode_params_uses_custom_palette`). */
    external fun paramsUsesCustomPalette(frame: FloatArray): Boolean

    /** A look's own colour stops, set from the first, in the params [frame] (`geode_params_palette_stops`). */
    external fun paramsPaletteStops(frame: FloatArray): IntArray

    /**
     * The look frame [look] as it replaces the live frame [current]: the input preferences (Tilt phone to look, Drag
     * to look) stay [current]'s, every other slot is [look]'s, as a new frame (`geode_params_keep_inputs`). Pure.
     */
    external fun paramsKeepInputs(
        current: FloatArray,
        look: FloatArray,
    ): FloatArray

    /**
     * The scene params object of a preset, link, template look or saved live look (core/viz/ParamsJson): every live
     * row of the wire [frame] under its name as org.json wrote it, as compact JSON (`geode_params_write_json`). Null for
     * a short frame. Pure.
     */
    external fun paramsWriteJson(frame: FloatArray): String?

    /**
     * A params object read as org.json's opt* read it, sanitized into [out] (a wire frame) (`geode_params_read_json`):
     * the object at [path] (nested keys, newline-separated, "" for the top) of [document], the text org.json parsed,
     * when that is standard JSON, else [fallback], the object as org.json printed it. False, nothing written, when
     * neither holds an object. Pure.
     */
    external fun paramsReadJson(
        document: String?,
        path: String,
        fallback: String?,
        out: FloatArray,
    ): Boolean

    /** [samples] colours of what a params frame's own palette paints, its stops or its hue ramp (`geode_params_palette_preview`). Pure. */
    external fun paramsPalettePreview(
        params: FloatArray,
        samples: Int,
    ): IntArray

    /**
     * Randomize everything (core/viz/RandomizeAll), the two-circle gesture: a style among every catalogue
     * style not in [lockedStyles] (newline-joined ids), not [current] while another is open.
     * [picks] gets, at 0, the index into [lookStyles] (each preset's style id, one
     * per line) of a preset made for it, or -1.
     * Null when no style is open.
     */
    external fun randomizeAllPick(
        seed: Long,
        current: String,
        lockedStyles: String,
        lookStyles: String,
        picks: IntArray,
    ): String?

    /**
     * The look's undo (core/viz/ParamHistory): the look [before] (its frame and the [style] it was made on) is about to be
     * replaced at [nowMs]; edits close together fold into one entry, a [discrete] one never does. Returns
     * [PARAM_HISTORY_UNDO] while there is a look to go back to, else 0.
     */
    external fun paramHistoryRecord(
        before: FloatArray,
        style: String,
        nowMs: Long,
        discrete: Boolean,
    ): Int

    /** The look to put back on [style], its frame into [output] (entries from another style are dropped); false for none. */
    external fun paramHistoryStep(
        style: String,
        output: FloatArray,
    ): Boolean

    /** [paramHistoryRecord]'s answer as it is now. */
    external fun paramHistoryState(): Int

    const val PARAM_HISTORY_UNDO: Int = 1
}
