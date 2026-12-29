package dev.geode.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** When the stage may send the background's blend and amount alone, and when the picture has to cross again. */
class LookUnderlayTest {
    private val pixels = IntArray(4)
    private val picture = BackgroundPixels(pixels, 2, 2)
    private val sent = LookUnderlay(picture, 0, 0.5f)

    @Test
    fun `a new blend or amount over the same picture is the same picture`() {
        assertTrue(LookUnderlay(picture, 1, 0.9f).samePicture(sent))
    }

    @Test
    fun `another decode is another picture`() {
        assertFalse(LookUnderlay(BackgroundPixels(IntArray(4), 2, 2), 0, 0.5f).samePicture(sent))
        assertFalse(LookUnderlay(BackgroundPixels(IntArray(4), 4, 1), 0, 0.5f).samePicture(sent))
    }

    @Test
    fun `taken pixels are let go and it is still the same picture`() {
        assertSame(pixels, sent.pixels)
        picture.taken()
        assertNull(sent.pixels)
        assertTrue(LookUnderlay(picture, 1, 0.9f).samePicture(sent))
    }

    @Test
    fun `a picture decoded again for a new stage is the one the old stage has`() {
        picture.taken()
        val fresh = IntArray(4)
        val again = BackgroundPixels(fresh, 2, 2).asBakeOf(picture)
        assertSame(fresh, again.pixels)
        assertTrue(LookUnderlay(again, 0, 0.5f).samePicture(sent))
    }
}
