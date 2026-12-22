package dev.geode.ui

import dev.geode.engine.bridge.ResponderNative
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Song events rows out of one native read: what each row lists, and what an edit of one row leaves alone. */
class SongEventRowsTest {
    private var titled = 0
    private val rows =
        ListedRows {
            titled++
            "amount ${it[ResponderNative.RESP_AMOUNT]}"
        }

    private fun response(
        row: Int,
        amount: Float,
        origin: Int = ResponderNative.RESP_ORIGIN_USER,
        source: Int = -1,
        target: Int = -1,
    ) = FloatArray(ResponderNative.RESP_LIST_VALUES).also {
        it[ResponderNative.RESP_ENABLED] = 1f
        it[ResponderNative.RESP_ROW] = row.toFloat()
        it[ResponderNative.RESP_AMOUNT] = amount
        it[ResponderNative.RESP_FIELDS] = origin.toFloat()
        it[ResponderNative.RESP_FIELDS + 2] = source.toFloat()
        it[ResponderNative.RESP_FIELDS + 3] = target.toFloat()
    }

    private fun all(vararg responses: FloatArray) = responses.fold(FloatArray(0)) { sum, r -> sum + r }

    @Test
    fun `each row lists its own, the user's counted and a style's by its route`() {
        val style = ResponderNative.RESP_ORIGIN_STYLE
        val listed = rows.read(all(response(0, 0.1f), response(0, 0.2f), response(0, 0.3f, style, 4, 9), response(3, 0.4f)))
        assertEquals(ResponderNative.RESP_ROWS, listed.size)
        assertEquals(listOf(0, 1, -1), listed[0].map { it.userIndex })
        assertTrue(listed[0][2].style)
        assertEquals(4 to 9, listed[0][2].source to listed[0][2].target)
        assertEquals(listOf("amount 0.4"), listed[3].map { it.title })
        assertTrue(listed[1].isEmpty())
    }

    @Test
    fun `an edit in one row keeps every other row's list and titles only the edited response`() {
        val before = rows.read(all(response(0, 0.1f), response(0, 0.2f), response(3, 0.4f)))
        titled = 0
        val after = rows.read(all(response(0, 0.1f), response(0, 0.7f), response(3, 0.4f)))
        assertNotSame(before[0], after[0])
        assertSame(before[0][0], after[0][0])
        assertEquals(0.7f, after[0][1].fields[ResponderNative.RESP_AMOUNT])
        assertSame(before[3], after[3])
        assertSame(before[1], after[1])
        assertEquals(1, titled)
    }

    @Test
    fun `a removed response leaves the row and the next one takes its place`() {
        rows.read(all(response(0, 0.1f), response(0, 0.2f)))
        val after = rows.read(all(response(0, 0.2f)))
        assertEquals(listOf(0 to "amount 0.2"), after[0].map { it.userIndex to it.title })
        assertTrue(rows.read(FloatArray(0)).all { it.isEmpty() })
    }
}
