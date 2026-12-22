package dev.geode.data

/**
 * An analysed song as the player and the library draw it: [levels] is its loudness over equal stretches of the whole
 * song, 0..1 of its loudest, and [sections] its parts in order, the first at 0. From [SongAnalyser].
 */
class SongShape(
    val durationMs: Long,
    val levels: List<Float>,
    val sections: List<Section>,
) {
    data class Section(
        val startMs: Long,
        val kind: Kind,
    )

    /** `GEODE_SECTION_*`'s order (core/sound/SoundFrame.h). */
    enum class Kind { INTRO, VERSE, BUILD, DROP, BREAKDOWN, OUTRO }

    companion object {
        private const val LOUDEST = 255f
        private const val HEAD_LINES = 2

        /** Reads `SongMapNative.songMapShape`'s text; null for "" and for anything else than a whole shape. */
        fun parse(text: String?): SongShape? {
            val lines = text.orEmpty().lines()
            if (lines.size <= HEAD_LINES) return null
            val duration = lines[0].toLongOrNull() ?: return null
            val levels = lines[1].split(' ').map { (it.toIntOrNull() ?: return null) / LOUDEST }
            val sections = lines.drop(HEAD_LINES).map { section(it) ?: return null }
            return SongShape(duration, levels, sections)
        }

        private fun section(line: String): Section? {
            val start = line.substringBefore(' ').toLongOrNull()
            val kind = line.substringAfter(' ').toIntOrNull()?.let(Kind.entries::getOrNull)
            return if (start == null || kind == null) null else Section(start, kind)
        }
    }
}
