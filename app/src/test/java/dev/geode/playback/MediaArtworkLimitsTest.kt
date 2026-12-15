package dev.geode.playback

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** #1564: embedded artwork comes out of a file anyone may have made, so its size is checked before it is decoded. */
class MediaArtworkLimitsTest {
    private fun sample(
        width: Int,
        height: Int,
        maxPx: Int = MediaArtwork.DEFAULT_MAX_PX,
        bytes: Int = 200_000,
    ): Int = MediaArtwork.artworkSampleSize(bytes, width, height, maxPx)

    @Test
    fun ordinaryCoverArtIsSampledDownAsBefore() {
        assertEquals(1, sample(500, 500))
        assertEquals(2, sample(1000, 1000))
        assertEquals(4, sample(3000, 3000))
    }

    @Test
    fun aPictureWithTooManyPixelsIsNotDecoded() {
        assertEquals(0, sample(20_000, 20_000))
        // Past Int range when multiplied as Ints.
        assertEquals(0, sample(65_536, 65_536))
        assertEquals(0, sample(1, (MediaArtwork.MAX_SOURCE_PIXELS + 1).toInt()))
        assertTrue(sample(4000, 4000) > 0)
    }

    @Test
    fun anOversizedEncodingIsNotDecoded() {
        assertEquals(0, sample(500, 500, bytes = MediaArtwork.MAX_ENCODED_BYTES + 1))
        assertEquals(1, sample(500, 500, bytes = MediaArtwork.MAX_ENCODED_BYTES))
        assertEquals(null, MediaArtwork.decodeBytes(ByteArray(MediaArtwork.MAX_ENCODED_BYTES + 1)))
    }

    @Test
    fun noPictureAndNonsenseSizesAreNotDecoded() {
        assertEquals(0, sample(0, 0))
        assertEquals(0, sample(-1, 500))
    }

    @Test
    fun theRequestedSizeIsHeldToASaneRange() {
        // Zero or less used to spin the sampling loop until the Int overflowed.
        assertEquals(sample(3000, 3000, maxPx = 1), sample(3000, 3000, maxPx = 0))
        assertEquals(sample(4000, 4000, maxPx = MediaArtwork.MAX_DECODED_PX), sample(4000, 4000, maxPx = Int.MAX_VALUE))
    }
}
