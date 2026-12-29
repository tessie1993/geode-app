package dev.geode.engine.bridge

// The JNI declarations of geode_style_knobs_jni.cpp: the eight knobs of every style (core/viz/knobs). The shell asks
// through [dev.geode.model.StyleKnobs], which gives the answers a shape.
object StyleKnobsNative {
    init {
        GeodeNative.ensureLoaded()
    }

    /**
     * The style's eight in screen order (geode_style_knobs), a line each: id, name, caption, `sound` or `look`, min, max
     * and rest, tab-separated. "" for a style without knobs. [assets] is the AssetManager (typed as Any, as for
     * [VizNative.vizCreate]); the first call of any of these in a process reads the knobs' files from it.
     */
    external fun styleKnobs(
        assets: Any,
        styleId: String,
    ): String

    /** Where [saved] has the style's knobs (geode_style_knobs_values), in [styleKnobs]' order; empty for a style without knobs. */
    external fun styleKnobValues(
        assets: Any,
        saved: String,
        styleId: String,
    ): FloatArray

    /** [saved] with one knob of the style at [value] (geode_style_knobs_turn); [saved] itself for a knob the style has not. */
    external fun styleKnobTurn(
        assets: Any,
        saved: String,
        styleId: String,
        knobId: String,
        value: Float,
    ): String

    /** [saved] with every knob of the style at rest (geode_style_knobs_reset). */
    external fun styleKnobsReset(
        saved: String,
        styleId: String,
    ): String
}
