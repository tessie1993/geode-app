package dev.geode.data

import org.junit.Assert.assertEquals
import org.junit.Test
import java.util.concurrent.Executor
import java.util.concurrent.RejectedExecutionException

class QueuedEditsTest {
    private val queued = mutableListOf<Runnable>()
    private val worker = Executor { queued.add(it) }
    private var loads = 0
    private var ran = 0

    private fun load(): String {
        loads++
        return "0"
    }

    private fun QueuedEdits.add(what: String) =
        edit { now ->
            ran++
            now + what
        }

    @Test
    fun anEditRunsOnTheWorkerNotOnItsCaller() {
        val edits = QueuedEdits(worker, ::load)

        edits.add("a")
        assertEquals(0, ran)
        assertEquals(0, loads)

        queued.forEach { it.run() }
        assertEquals(1, ran)
        assertEquals(1, loads)
    }

    @Test
    fun aReaderSeesEveryEditMadeBeforeItInOrderAndEachOnce() {
        val edits = QueuedEdits(worker, ::load)
        edits.add("a")
        edits.add("b")

        assertEquals("0ab", edits.settled())

        queued.forEach { it.run() }
        assertEquals("0ab", edits.settled())
        assertEquals(2, ran)
        assertEquals(1, loads)
    }

    @Test
    fun anEditThatFailsLeavesTheTextAsItWas() {
        val edits = QueuedEdits(worker, ::load)
        edits.add("a")
        edits.edit { null }
        edits.add("b")

        assertEquals("0ab", edits.settled())
    }

    @Test
    fun aTextIsReplacedOnlyWhileNoEditCameAfterIt() {
        val edits = QueuedEdits(worker, ::load)
        edits.add("ab")
        edits.replace(edits.settled(), "b")
        assertEquals("b", edits.settled())

        val old = edits.settled()
        edits.add("c")
        edits.settled()
        edits.replace(old, "")
        assertEquals("bc", edits.settled())
    }

    @Test
    fun anEditTheWorkerRefusesIsStillThereForTheReader() {
        val edits = QueuedEdits({ throw RejectedExecutionException() }, ::load)
        edits.add("a")

        assertEquals("0a", edits.settled())
    }
}
