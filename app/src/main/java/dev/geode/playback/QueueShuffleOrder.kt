package dev.geode.playback

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.ShuffleOrder
import kotlin.random.Random

/**
 * Shuffle as the queue reads it. Media3's own order puts new items anywhere, ignores the item a new list
 * starts at and ignores moves; this one starts at the tapped song, puts an added song after its neighbour
 * in the list and keeps every song's turn when the list is rearranged.
 */
@OptIn(UnstableApi::class)
internal class QueueShuffleOrder(
    order: IntArray,
    private val random: Random = Random.Default,
) : ShuffleOrder {
    private val order = order.copyOf()
    private val turnOf = IntArray(order.size).also { turns -> order.forEachIndexed { turn, item -> turns[item] = turn } }

    override fun getLength(): Int = order.size

    override fun getNextIndex(index: Int): Int = order.getOrElse(turnOf[index] + 1) { C.INDEX_UNSET }

    override fun getPreviousIndex(index: Int): Int = order.getOrElse(turnOf[index] - 1) { C.INDEX_UNSET }

    override fun getLastIndex(): Int = order.lastOrNull() ?: C.INDEX_UNSET

    override fun getFirstIndex(): Int = order.firstOrNull() ?: C.INDEX_UNSET

    override fun cloneAndInsert(
        insertionIndex: Int,
        insertionCount: Int,
    ): ShuffleOrder =
        // Items added to an empty queue are a new list, not an append.
        if (order.isEmpty()) {
            cloneAndSet(insertionCount, C.INDEX_UNSET)
        } else {
            of(QueueOps.orderInserted(order, insertionIndex, insertionCount))
        }

    override fun cloneAndSet(
        insertionCount: Int,
        startIndex: Int,
    ): ShuffleOrder = of(QueueOps.shuffledFrom(insertionCount, startIndex, random))

    override fun cloneAndRemove(
        indexFrom: Int,
        indexToExclusive: Int,
    ): ShuffleOrder = of(QueueOps.orderRemoved(order, indexFrom, indexToExclusive))

    override fun cloneAndMove(
        indexFrom: Int,
        indexToExclusive: Int,
        newIndexFrom: Int,
    ): ShuffleOrder = of(QueueOps.orderMoved(order, indexFrom, indexToExclusive, newIndexFrom))

    override fun cloneAndClear(): ShuffleOrder = of(IntArray(0))

    private fun of(next: IntArray) = QueueShuffleOrder(next, random)
}

/** Gives the player's queue [order], which holds every queue position once. Only an ExoPlayer takes one. */
@OptIn(UnstableApi::class)
internal fun Player.setPlayOrder(order: IntArray) {
    (this as? ExoPlayer)?.setShuffleOrder(QueueShuffleOrder(order))
}
