package dev.geode.model

import dev.geode.engine.bridge.StyleKnobsNative

/** One of a style's eight knobs. */
data class StyleKnob(
    /** What a turn names it by. The same id on another style is that style's own knob. */
    val id: String,
    /** What turning it does ("Kick spikes"); no two of a style's eight are alike. */
    val name: String,
    /** One line: what a turn does. */
    val caption: String,
    val about: About,
    val min: Float,
    val max: Float,
    /** Where the style is as it was built. */
    val rest: Float,
) {
    /** [SOUND]: how the picture follows the sound. [LOOK]: how it looks without any. */
    enum class About { SOUND, LOOK }
}

/**
 * The eight knobs of every style: native's answers (core/viz/knobs, `geode_style_knobs_*`). What a knob is called, what it
 * moves and where it rests are all native's; nothing here decides anything.
 *
 * Where a person left them is one text for all styles. It is the caller's to keep: [turn] and [reset] give the next one,
 * and a renderer draws it once it is in the look ([dev.geode.data.LookSnapshot.styleKnobs]), each style with its own knobs.
 * "" is every knob at rest. An export pins the look, so its knobs are those of the moment it started.
 *
 * `assets` is the app's AssetManager. The first call in a process reads the knobs' files from it, so not on the main
 * thread; after that a call is a lookup. Any thread.
 */
object StyleKnobs {
    /** What is asked of native. A JVM test, which cannot load the library, installs its own. */
    interface Reads {
        fun knobs(
            assets: Any,
            styleId: String,
        ): String

        fun values(
            assets: Any,
            saved: String,
            styleId: String,
        ): FloatArray

        fun turn(
            assets: Any,
            saved: String,
            styleId: String,
            knobId: String,
            value: Float,
        ): String

        fun reset(
            saved: String,
            styleId: String,
        ): String
    }

    private object Native : Reads {
        override fun knobs(
            assets: Any,
            styleId: String,
        ): String = StyleKnobsNative.styleKnobs(assets, styleId)

        override fun values(
            assets: Any,
            saved: String,
            styleId: String,
        ): FloatArray = StyleKnobsNative.styleKnobValues(assets, saved, styleId)

        override fun turn(
            assets: Any,
            saved: String,
            styleId: String,
            knobId: String,
            value: Float,
        ): String = StyleKnobsNative.styleKnobTurn(assets, saved, styleId, knobId, value)

        override fun reset(
            saved: String,
            styleId: String,
        ): String = StyleKnobsNative.styleKnobsReset(saved, styleId)
    }

    @Volatile
    private var reads: Reads = Native

    /** Asks [next] from now on. */
    fun install(next: Reads) {
        reads = next
    }

    /** The style's eight, in screen order; empty for a style without knobs. */
    fun of(
        assets: Any,
        styleId: String,
    ): List<StyleKnob> =
        reads
            .knobs(assets, styleId)
            .lines()
            .filter { it.isNotEmpty() }
            .map(::knob)

    /**
     * Where [saved] has each of the style's knobs, by id, those at rest too. It is where they stand on screen: no sound moves
     * a knob, and a turned one gets there in about a tenth of a second.
     */
    fun values(
        assets: Any,
        saved: String,
        styleId: String,
    ): Map<String, Float> {
        val stand = reads.values(assets, saved, styleId)
        return of(assets, styleId).withIndex().associate { (i, knob) -> knob.id to stand[i] }
    }

    /**
     * [saved] with one knob of the style at [value], held to its range. At its rest it is forgotten, so it follows any later
     * change to the style. [saved] itself for a style or a knob native does not know, or a [value] that is no number.
     */
    fun turn(
        assets: Any,
        saved: String,
        styleId: String,
        knobId: String,
        value: Float,
    ): String = reads.turn(assets, saved, styleId, knobId, value)

    /** [saved] with the style as it was built; every other style keeps its knobs. */
    fun reset(
        saved: String,
        styleId: String,
    ): String = reads.reset(saved, styleId)

    /** Reads one line of `geode_style_knobs`. Throws on one this shell does not know, since a misread knob would turn another. */
    private fun knob(line: String): StyleKnob {
        val cells = line.split('\t')
        check(cells.size == 7) { "native knob \"$line\"" }
        val about =
            when (cells[3]) {
                "sound" -> StyleKnob.About.SOUND
                "look" -> StyleKnob.About.LOOK
                else -> error("native knob \"$line\"")
            }
        return StyleKnob(cells[0], cells[1], cells[2], about, cells[4].toFloat(), cells[5].toFloat(), cells[6].toFloat())
    }
}
