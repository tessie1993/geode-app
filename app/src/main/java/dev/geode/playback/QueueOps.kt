package dev.geode.playback

import kotlin.random.Random

object QueueOps {
    fun insertNextIndex(
        currentIndex: Int,
        size: Int,
    ): Int {
        if (size <= 0) return 0
        return (currentIndex + 1).coerceIn(0, size)
    }

    fun playOrder(
        count: Int,
        first: Int,
        next: (Int) -> Int,
    ): List<Int> {
        if (count <= 0 || first < 0 || first >= count) return emptyList()
        val order = ArrayList<Int>(count)
        var i = first
        while (i in 0 until count && order.size < count) {
            order += i
            i = next(i)
        }
        return order
    }

    fun timelineIndexOf(
        playOrder: List<Int>,
        displayedIndex: Int,
    ): Int = playOrder.getOrElse(displayedIndex) { -1 }

    /**
     * The one span of queue positions that covers every item whose id is in [patched], or null when
     * none is: what a batch of resolved titles replaces in a single call instead of one per item.
     */
    fun patchSpan(
        ids: List<String>,
        patched: Set<String>,
    ): IntRange? {
        val first = ids.indexOfFirst { it in patched }
        if (first < 0) return null
        return first..ids.indexOfLast { it in patched }
    }

    // A play order lists queue positions in the order a shuffle plays them.

    /** A random order of [count] items that begins with [start], when [start] is one of them. */
    fun shuffledFrom(
        count: Int,
        start: Int,
        random: Random,
    ): IntArray {
        val all = (0 until count).shuffled(random)
        return if (start in all) intArrayOf(start) + (all - start).toIntArray() else all.toIntArray()
    }

    /** [count] items added to the queue at [at]: they play after the item before them, or last when appended. */
    fun orderInserted(
        order: IntArray,
        at: Int,
        count: Int,
    ): IntArray {
        val shifted = order.map { if (it >= at) it + count else it }.toMutableList()
        val after =
            when {
                at >= order.size -> shifted.size
                at <= 0 -> 0
                else -> shifted.indexOf(at - 1) + 1
            }
        shifted.addAll(after, (at until at + count).toList())
        return shifted.toIntArray()
    }

    /** The queue positions from [from] up to [to] removed. */
    fun orderRemoved(
        order: IntArray,
        from: Int,
        to: Int,
    ): IntArray = order.filter { it < from || it >= to }.map { if (it >= to) it - (to - from) else it }.toIntArray()

    /** The queue positions from [from] up to [to] moved to [newFrom]; every item keeps its turn. */
    fun orderMoved(
        order: IntArray,
        from: Int,
        to: Int,
        newFrom: Int,
    ): IntArray {
        val count = to - from
        return IntArray(order.size) { turn ->
            val i = order[turn]
            if (i >= from && i < to) {
                newFrom + i - from
            } else {
                val without = if (i >= to) i - count else i
                if (without >= newFrom) without + count else without
            }
        }
    }

    /** The row [from] of the queue as shown dragged to row [to]; the queue itself stays. */
    fun rowMoved(
        order: List<Int>,
        from: Int,
        to: Int,
    ): IntArray {
        val rows = order.toMutableList()
        rows.add(to, rows.removeAt(from))
        return rows.toIntArray()
    }

    /** [added] given the turn right after [current]. */
    fun playedNext(
        order: List<Int>,
        current: Int,
        added: Int,
    ): IntArray {
        if (added == current) return order.toIntArray()
        val rows = order.toMutableList()
        rows.remove(added)
        rows.add(rows.indexOf(current) + 1, added)
        return rows.toIntArray()
    }
}
