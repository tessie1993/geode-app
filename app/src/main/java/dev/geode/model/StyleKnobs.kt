package dev.geode.model

/** The six style knobs' param names, in knob order (core/viz/params/ParamTable.inc knobPulse .. knobSpace). */
val STYLE_KNOBS: List<String> = listOf("knobPulse", "knobTexture", "knobFlow", "knobTone", "knobBuild", "knobSpace")

/** These with the style knobs of [own], for a look taken from another style, whose knobs mean another thing. */
fun SceneParams.withStyleKnobsOf(own: SceneParams): SceneParams =
    STYLE_KNOBS.fold(this) { p, name -> if (p[name] == own[name]) p else p.with(name, own[name]) }

/**
 * The six style knobs every style but the one on screen was left with. A knob means another thing on each
 * style, so it never moves from one to the next; the style on screen has its own in its [SceneParams]. A style whose
 * knobs are all at rest has no entry, so this holds at most the styles the user turned one on.
 */
@JvmInline
value class StyleKnobs private constructor(
    private val byStyle: Map<String, List<Float>>,
) {
    /** These with the knobs of [params], the look [styleId] is left with. */
    fun leaving(
        styleId: String,
        params: SceneParams,
    ): StyleKnobs {
        val knobs = knobsOf(params)
        return StyleKnobs(if (knobs == knobsOf(SceneParams.DEFAULT)) byStyle - styleId else byStyle + (styleId to knobs))
    }

    /** [params] with [styleId]'s own knobs: what it was left with, or at rest. */
    fun onto(
        params: SceneParams,
        styleId: String,
    ): SceneParams {
        val own = byStyle[styleId] ?: knobsOf(SceneParams.DEFAULT)
        return STYLE_KNOBS.foldIndexed(params) { k, p, name -> if (p[name] == own[k]) p else p.with(name, own[k]) }
    }

    fun without(styleId: String): StyleKnobs = StyleKnobs(byStyle - styleId)

    /** The saved form: a header, then a style and its six values a line; "" for none. */
    fun text(): String =
        if (byStyle.isEmpty()) {
            ""
        } else {
            byStyle.entries.joinToString("\n", prefix = "$HEADER\n") { (id, knobs) -> "$id|${knobs.joinToString("|")}" }
        }

    companion object {
        private const val HEADER = "styleknobs|1"

        val NONE: StyleKnobs = StyleKnobs(emptyMap())

        /** [text] as [StyleKnobs.text] wrote it; a line that is not six values in 0..1 of one of [styles] is skipped. */
        fun parse(
            text: String?,
            styles: Collection<String>,
        ): StyleKnobs {
            val lines = text?.lines().orEmpty()
            if (lines.firstOrNull() != HEADER) return NONE
            val known = styles.toSet()
            val byStyle = mutableMapOf<String, List<Float>>()
            for (line in lines.drop(1)) {
                val fields = line.split('|')
                val knobs = fields.drop(1).mapNotNull { f -> f.toFloatOrNull()?.takeIf { it in 0f..1f } }
                if (fields.size == STYLE_KNOBS.size + 1 && knobs.size == STYLE_KNOBS.size && fields[0] in known) {
                    byStyle[fields[0]] = knobs
                }
            }
            return StyleKnobs(byStyle)
        }

        private fun knobsOf(params: SceneParams): List<Float> = STYLE_KNOBS.map { params[it] }
    }
}
