package dev.geode.model

/**
 * Native's knobs for JVM tests, which cannot load it: every style of the catalogue has the same eight ([lines]), and the
 * saved text is native's in shape. What the real ones are is core/tests' to prove.
 */
object TestKnobs : StyleKnobs.Reads {
    /** Not in the order they are shown: one about the sound comes last. */
    private val lines =
        listOf(
            "music\tMusic\tHow much the picture follows the music.\tsound\t0\t1\t0.5",
            "speed\tSpeed\tHow fast everything moves.\tlook\t0\t1\t0.25",
            "color\tColour\tTurns every colour the same way round.\tlook\t-0.5\t0.5\t0",
            "glow\tGlow\tLight around the lines.\tlook\t0\t2\t1",
            "zoom\tZoom\tCloser, or further away.\tlook\t0\t1\t0.5",
            "fold\tExtra folds\tFolds the shape once more at every step.\tlook\t0\t1\t0",
            "haze\tHaze\tMist between you and the shape.\tlook\t0\t1\t0.5",
            "hits\tKick spikes\tSpikes that jump out on every drum hit.\tsound\t0\t1\t0.5",
        )

    fun install() = StyleKnobs.install(this)

    override fun knobs(
        assets: Any,
        styleId: String,
    ): String = lines.joinToString("\n", postfix = "\n")

    override fun values(
        assets: Any,
        saved: String,
        styleId: String,
    ): FloatArray {
        val turned = read(saved)[styleId].orEmpty()
        return lines.map { it.split('\t') }.map { turned[it[0]] ?: it[6].toFloat() }.toFloatArray()
    }

    override fun turn(
        assets: Any,
        saved: String,
        styleId: String,
        knobId: String,
        value: Float,
    ): String {
        val knob = lines.map { it.split('\t') }.firstOrNull { it[0] == knobId } ?: return saved
        val to = value.coerceIn(knob[4].toFloat(), knob[5].toFloat())
        val style = read(saved)[styleId].orEmpty()
        val next = if (to == knob[6].toFloat()) style - knobId else style + (knobId to to)
        return write(read(saved) + (styleId to next))
    }

    override fun reset(
        saved: String,
        styleId: String,
    ): String = write(read(saved) - styleId)

    private fun read(saved: String): Map<String, Map<String, Float>> =
        saved.lines().drop(1).filter { it.isNotEmpty() }.associate { line ->
            val cells = line.split('|')
            cells[0] to cells.drop(1).associate { it.substringBefore('=') to it.substringAfter('=').toFloat() }
        }

    private fun write(styles: Map<String, Map<String, Float>>): String {
        val held = styles.filterValues { it.isNotEmpty() }.toSortedMap()
        if (held.isEmpty()) return ""
        return held.entries.joinToString("", prefix = "styleknobs|2\n") { (style, knobs) ->
            knobs.entries.sortedBy { it.key }.joinToString("", prefix = style, postfix = "\n") { "|${it.key}=${it.value}" }
        }
    }
}
