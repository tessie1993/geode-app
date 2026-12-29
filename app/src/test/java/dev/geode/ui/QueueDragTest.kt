package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The rows of Up next while one of them is dragged, and the one move a drop makes in the queue. */
class QueueDragTest {
    private val drag = QueueDrag()
    private val keys = listOf("a", "b", "c", "d")

    @Test
    fun aRowCarriedDownPastTwoOthersIsOneMove() {
        drag.lift(keys, 0)
        drag.pass("b")
        drag.pass("c")
        assertEquals(listOf(1, 2, 0, 3), drag.order(keys))
        assertEquals(0 to 2, drag.drop(keys))
    }

    @Test
    fun aRowCarriedUpLandsWhereItWasLetGo() {
        drag.lift(keys, 3)
        drag.pass("c")
        drag.pass("b")
        drag.pass("a")
        assertEquals(listOf(3, 0, 1, 2), drag.order(keys))
        drag.pass("a")
        assertEquals(3 to 1, drag.drop(keys))
    }

    @Test
    fun aRowBroughtBackMovesNothing() {
        drag.lift(keys, 1)
        drag.pass("c")
        drag.pass("c")
        assertNull(drag.drop(keys))
        assertNull(drag.order(keys))
    }

    @Test
    fun theDroppedOrderStaysUntilTheQueueHasIt() {
        drag.lift(keys, 0)
        drag.pass("b")
        // The next song starting is no reason to take the row from the finger.
        drag.settle()
        assertEquals(listOf(1, 0, 2, 3), drag.order(keys))
        drag.drop(keys)
        assertEquals(listOf(1, 0, 2, 3), drag.order(keys))
        drag.settle()
        assertNull(drag.order(keys))
    }

    @Test
    fun aQueueChangedUnderTheFingerKeepsItsOwnOrder() {
        drag.lift(keys, 0)
        drag.pass("c")
        val longer = keys + "e"
        assertNull(drag.order(longer))
        assertNull(drag.drop(longer))
        assertNull(drag.order(keys))
    }
}
