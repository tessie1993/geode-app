package dev.geode.data.backup

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/** #1574: a number in native's answer that does not read is a damaged backup, never a NumberFormatException. */
class BackupWireTest {
    private fun pref(
        type: String,
        text: String,
    ) = BackupWire.of(arrayOf("key", type, text, "0")).prefValue()

    private fun damaged(block: () -> Unit) = assertEquals(BackupProblem.DAMAGED, assertThrows(BackupException::class.java, block).problem)

    @Test
    fun `a float that is not a finite number is a damaged backup`() {
        listOf("inf", "-inf", "nan", "NaN", "Infinity", "1e999", "", "1.5x").forEach { text -> damaged { pref("f", text) } }
        assertEquals("key" to 1.5f, pref("f", "1.5"))
    }

    @Test
    fun `an int or a long that does not read is a damaged backup`() {
        damaged { pref("i", "99999999999") }
        damaged { pref("l", "1.0") }
        damaged { BackupWire.of(arrayOf("x")).int() }
        damaged { BackupWire.of(arrayOf("")).long() }
        // A count that does not read never sizes a list.
        damaged { BackupWire.of(arrayOf("many")).strs() }
        assertEquals("key" to 7, pref("i", "7"))
    }
}
