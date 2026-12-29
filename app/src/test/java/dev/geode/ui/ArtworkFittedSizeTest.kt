package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** A row's cover is kept at the size it is drawn, not at the up to twice that the decoder leaves. */
class ArtworkFittedSizeTest {
    @Test
    fun aRowsCoverIsCutToTheRow() {
        assertEquals(224 to 224, ArtworkCache.fittedSize(375, 375, 224))
        // Cropped to a square when drawn, so the shorter side meets the row and the longer keeps the shape.
        assertEquals(298 to 224, ArtworkCache.fittedSize(400, 300, 224))
        assertEquals(224 to 298, ArtworkCache.fittedSize(300, 400, 224))
    }

    @Test
    fun aCoverIsNeverEnlarged() {
        assertNull(ArtworkCache.fittedSize(224, 224, 224))
        assertNull(ArtworkCache.fittedSize(400, 200, 224))
    }

    @Test
    fun theLargeArtStaysAsDecoded() {
        assertNull(ArtworkCache.fittedSize(750, 750, ArtworkCache.LARGE_PX))
    }
}
