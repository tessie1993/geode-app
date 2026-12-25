package dev.geode.engine.bridge

// The JNI declarations of geode_viz_jni.cpp for colours and palettes.
object PaletteNative {
    init {
        GeodeNative.ensureLoaded()
    }

    /** A packed 0xRRGGBB (core/viz/Colour.hpp) from hue (wraps), saturation and value (`geode_colour_from_hsv`). Pure. */
    external fun colourFromHsv(
        h: Float,
        s: Float,
        v: Float,
    ): Int

    /** Hue, saturation and value (0..1) of a packed 0xRRGGBB into [out] (`geode_colour_to_hsv`). Pure. */
    external fun colourToHsv(
        rgb: Int,
        out: FloatArray,
    )

    /** "#RRGGBB", "RRGGBB", "#RGB" or "RGB" as a packed colour, -1 if it is none (`geode_colour_parse_hex`). Pure. */
    external fun colourParseHex(text: String): Int

    /** A packed colour as "#RRGGBB" (`geode_colour_hex`). Pure. */
    external fun colourHex(rgb: Int): String

    /** The mean of an Android bitmap's ARGB pixels, alpha ignored (`geode_colour_average_argb`). Pure. */
    external fun colourAverageArgb(argb: IntArray): Int

    /** The shell's accent for a palette of hue [base] and [range]: a packed 0xRRGGBB (`geode_colour_palette_accent`). Pure. */
    external fun colourPaletteAccent(
        base: Float,
        range: Float,
    ): Int

    /** A cover's ARGB pixels as [base hue, span, confidence], or null when none is coloured (`geode_art_palette_extract`). Pure. */
    external fun artPaletteExtract(argb: IntArray): FloatArray?

    /**
     * The widget glow's three lights as 6 floats each: x and y (shares of the bitmap), radius (share of its width), hue in
     * degrees, saturation, value (`geode_widget_glow`). [styleHash] is the style id's `hashCode`. Pure.
     */
    external fun widgetGlow(
        artHue: Float,
        artSpan: Float,
        hasStyle: Boolean,
        styleHash: Int,
        tick: Int,
    ): FloatArray

    /** [samples] colours along the loop through [stops] (`geode_palette_ramp`). Pure. */
    external fun paletteRamp(
        stops: IntArray,
        samples: Int,
    ): IntArray

    /** A hue gradient as [count] (<= 5) stops, where the loop puts them (`geode_palette_stops_from_hues`). Pure. */
    external fun paletteStopsFromHues(
        base: Float,
        range: Float,
        count: Int,
    ): IntArray
}
