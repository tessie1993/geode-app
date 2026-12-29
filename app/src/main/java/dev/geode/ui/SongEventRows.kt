package dev.geode.ui

import dev.geode.engine.bridge.ResponderNative

/** One response a Song events row lists: the user's (its place among the user's) or a style's own (its route). */
internal class Listed(
    val userIndex: Int,
    val source: Int,
    val target: Int,
    val fields: FloatArray,
    val title: String,
) {
    val style: Boolean get() = userIndex < 0
    val enabled: Boolean get() = fields[ResponderNative.RESP_ENABLED] > 0.5f
}

/**
 * Every Song event row's responses, out of one native read of the reactions text. A response with the same values as
 * in the read before keeps its instance, and a row of nothing but those keeps its list: Compose skips a list only when
 * it is the same instance, so a drag in one row's card draws that row alone.
 */
internal class ListedRows(
    private val titleOf: (FloatArray) -> String = { ResponderNative.responderTitle(it) },
) {
    private var held: List<List<Listed>> = List(ResponderNative.RESP_ROWS) { emptyList() }

    /** The rows' responses in [all], as `responderValues` lists every row's; by row ordinal. */
    fun read(all: FloatArray): List<List<Listed>> {
        val starts = (0 until all.size / ResponderNative.RESP_LIST_VALUES).map { it * ResponderNative.RESP_LIST_VALUES }
        val byRow = starts.groupBy { all[it + ResponderNative.RESP_ROW].toInt() }
        held = held.mapIndexed { row, before -> rowOf(all, byRow[row].orEmpty(), before) }
        return held
    }

    private fun rowOf(
        all: FloatArray,
        starts: List<Int>,
        before: List<Listed>,
    ): List<Listed> {
        var user = 0
        val now =
            starts.mapIndexed { i, at ->
                val styled = all[at + ORIGIN].toInt() == ResponderNative.RESP_ORIGIN_STYLE
                listedAt(all, at, if (styled) STYLE else user++, before.getOrNull(i))
            }
        val same = now.size == before.size && now.indices.all { now[it] === before[it] }
        return if (same) before else now
    }

    private fun listedAt(
        all: FloatArray,
        at: Int,
        userIndex: Int,
        before: Listed?,
    ): Listed {
        val fields = all.copyOfRange(at, at + ResponderNative.RESP_FIELDS)
        // The style route's source and target ordinals, which mute it.
        val source = all[at + SOURCE].toInt()
        val target = all[at + TARGET].toInt()
        val kept =
            before != null &&
                before.userIndex == userIndex &&
                before.source == source &&
                before.target == target &&
                before.fields.contentEquals(fields)
        return if (kept) before else Listed(userIndex, source, target, fields, titleOf(fields))
    }

    private companion object {
        const val STYLE = -1

        // After a response's fields: its origin, the route's index, then the route's source and target.
        const val ORIGIN = ResponderNative.RESP_FIELDS
        const val SOURCE = ResponderNative.RESP_FIELDS + 2
        const val TARGET = ResponderNative.RESP_FIELDS + 3
    }
}
