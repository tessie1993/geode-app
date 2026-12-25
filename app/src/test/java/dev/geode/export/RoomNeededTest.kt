package dev.geode.export

import org.junit.Assert.assertEquals
import org.junit.Test

/** The free space a video takes while it is made. */
class RoomNeededTest {
    @Test
    fun `a new video takes its size where it goes`() {
        assertEquals(RoomNeeded(phone = 18, card = 0), RoomNeeded.of(18, replaced = 0, onCard = false))
        assertEquals(RoomNeeded(phone = 0, card = 18), RoomNeeded.of(18, replaced = 0, onCard = true))
    }

    @Test
    fun `one that replaces a video is kept on the phone until it is whole`() {
        assertEquals(RoomNeeded(phone = 18 + 13, card = 0), RoomNeeded.of(18, replaced = 5, onCard = false))
        assertEquals(RoomNeeded(phone = 18, card = 13), RoomNeeded.of(18, replaced = 5, onCard = true))
        assertEquals("a larger old one leaves room", RoomNeeded(phone = 18, card = 0), RoomNeeded.of(18, replaced = 20, onCard = true))
    }

    @Test
    fun `a document that does not say its size counts as holding something`() {
        assertEquals(RoomNeeded(phone = 36, card = 0), RoomNeeded.of(18, replaced = null, onCard = false))
    }
}
