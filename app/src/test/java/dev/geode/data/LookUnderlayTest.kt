package dev.geode.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** When the stage may send the background's blend and amount alone, and when the picture has to cross again. */
class LookUnderlayTest {
    private val pixels = IntArray(4)
    private val sent = LookUnderlay(pixels, 2, 2, 0, 0.5f)

    @Test
    fun `a new blend or amount over the same pixels is the same picture`() {
        assertTrue(LookUnderlay(pixels, 2, 2, 1, 0.9f).samePicture(sent))
    }

    @Test
    fun `another array or another size is another picture`() {
        assertFalse(LookUnderlay(IntArray(4), 2, 2, 0, 0.5f).samePicture(sent))
        assertFalse(LookUnderlay(pixels, 4, 1, 0, 0.5f).samePicture(sent))
        assertFalse(LookUnderlay(pixels, 1, 4, 0, 0.5f).samePicture(sent))
    }
}
