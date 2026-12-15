package dev.geode.data.backup

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * #1578: the chosen backup is read from a document provider, which is another app. One that opens and then never
 * hands over a byte, or never opens at all, must end the import with an ordinary failure instead of holding it.
 */
class BackupProviderReadTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val target by lazy { File(tmp.root, "import.zip") }

    /** A stream whose read blocks until it is closed, as a read blocked in a provider does. */
    private class Stuck : InputStream() {
        val closed = CountDownLatch(1)

        override fun read(): Int {
            closed.await()
            throw IOException("closed")
        }

        override fun close() = closed.countDown()
    }

    @Test
    fun `a provider that stops answering fails the read and has its stream closed`() {
        val stuck = Stuck()
        val failure =
            assertThrows(BackupException::class.java) {
                BackupArchive.copyFromProvider(target, budget = 1024, stallMs = 50) { stuck }
            }
        assertEquals(BackupProblem.IO_FAILED, failure.problem)
        assertTrue("the blocked stream was closed", stuck.closed.await(5, TimeUnit.SECONDS))
    }

    @Test
    fun `a provider that never opens fails the read, and a late stream is closed unread`() {
        val release = CountDownLatch(1)
        val late = Stuck()
        assertThrows(BackupException::class.java) {
            BackupArchive.copyFromProvider(target, budget = 1024, stallMs = 50) {
                // A call into another process does not end when its thread is interrupted.
                while (true) {
                    try {
                        release.await()
                        break
                    } catch (ignored: InterruptedException) {
                        continue
                    }
                }
                late
            }
        }
        release.countDown()
        assertTrue("the stream opened after the wait ended was closed", late.closed.await(5, TimeUnit.SECONDS))
        assertEquals(0L, target.length())
    }

    @Test
    fun `a trickle is cut off at the total time`() {
        val drip =
            object : InputStream() {
                override fun read(): Int = 'a'.code

                override fun read(
                    b: ByteArray,
                    off: Int,
                    len: Int,
                ): Int {
                    Thread.sleep(5)
                    b[off] = 'a'.code.toByte()
                    return 1
                }
            }
        assertThrows(BackupException::class.java) {
            BackupArchive.copyFromProvider(target, budget = Long.MAX_VALUE, stallMs = 10_000, totalMs = 100) { drip }
        }
    }

    @Test
    fun `a read that was called off ends`() {
        val stuck = Stuck()
        assertThrows(BackupException::class.java) {
            BackupArchive.copyFromProvider(target, budget = 1024, isActive = { false }) { stuck }
        }
        assertTrue(stuck.closed.await(5, TimeUnit.SECONDS))
    }

    @Test
    fun `an answering provider is copied whole and its budget still counts`() {
        val copied = BackupArchive.copyFromProvider(target, budget = 1024) { "backup".byteInputStream() }
        assertFalse(copied.overBudget)
        assertEquals("backup", target.readText())
        assertTrue(BackupArchive.copyFromProvider(target, budget = 3) { "backup".byteInputStream() }.overBudget)
    }

    @Test
    fun `no stream at all is a failed read`() {
        val failure = assertThrows(BackupException::class.java) { BackupArchive.copyFromProvider(target, budget = 1024) { null } }
        assertEquals(BackupProblem.IO_FAILED, failure.problem)
    }

    @Test
    fun `settings files are held to a size each and together before they are read`() {
        val small = File(tmp.root, "a.json").apply { writeText("x".repeat(10)) }
        val large = File(tmp.root, "b.json").apply { writeText("x".repeat(101)) }
        assertEquals("x".repeat(10), BackupArchive.TextBudget(left = 15, perFile = 100).read(small))
        assertEquals(BackupProblem.TOO_LARGE, assertThrows(BackupException::class.java) { BackupArchive.TextBudget(1000, 100).read(large) }.problem)
        val budget = BackupArchive.TextBudget(left = 15, perFile = 100)
        budget.read(small)
        // #1571: the second file fits the per-file cap, not what is left of the total.
        assertEquals(BackupProblem.TOO_LARGE, assertThrows(BackupException::class.java) { budget.read(small) }.problem)
    }
}
