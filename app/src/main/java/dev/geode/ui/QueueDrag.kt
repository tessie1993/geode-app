package dev.geode.ui

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.geode.ui.theme.LocalReducedMotion
import sh.calvin.reorderable.Scroller
import sh.calvin.reorderable.rememberScroller

/**
 * The order Up next shows its rows in while one of them is dragged. The queue itself is moved once, by the row's [drop].
 *
 * A drag belongs to the queue it began on, known by its row keys ([queueRowKeys]). When a song is added or another list
 * starts under the finger the rows go back to the queue's own order, and that drop moves nothing.
 */
@Stable
internal class QueueDrag {
    private class Lifted(
        val keys: List<String>,
        val row: Int,
        val order: List<Int>,
    )

    private var lifted by mutableStateOf<Lifted?>(null)
    private var held = false

    /** The queue's rows in the order to show them, or null for the queue's own. */
    fun order(keys: List<String>): List<Int>? = lifted?.takeIf { it.keys == keys }?.order

    fun lift(
        keys: List<String>,
        row: Int,
    ) {
        held = true
        lifted = Lifted(keys, row, keys.indices.toList())
    }

    /** The lifted row passes over the row [over] and takes its place. */
    fun pass(over: Any) {
        val now = lifted ?: return
        val to = now.order.indexOf(now.keys.indexOf(over))
        if (!held || to < 0) return
        lifted = Lifted(now.keys, now.row, (now.order - now.row).toMutableList().apply { add(to, now.row) })
    }

    /**
     * Lets go: the one move (from, to) to make in the queue with these [keys], or null when there is none. The rows stay as
     * dropped until the queue has caught up ([settle]), so they do not jump back for a frame.
     */
    fun drop(keys: List<String>): Pair<Int, Int>? {
        held = false
        val now = lifted?.takeIf { it.keys == keys }
        val to = now?.order?.indexOf(now.row)
        if (to == null || to == now.row) {
            lifted = null
            return null
        }
        return now.row to to
    }

    /** The queue changed: what was dropped is in it now. A row still held stays where the finger has it. */
    fun settle() {
        if (!held) lifted = null
    }
}

/**
 * Scrolls the list while a row is held at its edge, at the library's own speed. It scrolls in steps of a tenth of a
 * second; with animations removed each step lands within a frame or two, so they are made that much shorter.
 */
@Composable
internal fun rememberDragScroller(listState: LazyListState): Scroller {
    val step = if (LocalReducedMotion.current) STILL_STEP else STEP
    return rememberScroller(listState, pixelAmountProvider = { listState.layoutInfo.viewportSize.height * step })
}

private const val STEP = 0.05f
private const val STILL_STEP = STEP / 4f
