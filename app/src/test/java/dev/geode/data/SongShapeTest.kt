package dev.geode.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SongShapeTest {
    @Test
    fun readsWhatNativeWrites() {
        val shape = checkNotNull(SongShape.parse("90000\n0 255 51\n0 0\n42000 2\n50000 3"))
        assertEquals(90_000L, shape.durationMs)
        assertEquals(listOf(0f, 1f, 0.2f), shape.levels)
        assertEquals(
            listOf(
                SongShape.Section(0L, SongShape.Kind.INTRO),
                SongShape.Section(42_000L, SongShape.Kind.BUILD),
                SongShape.Section(50_000L, SongShape.Kind.DROP),
            ),
            shape.sections,
        )
    }

    @Test
    fun aSongWithoutAMapHasNoShape() {
        assertNull(SongShape.parse(null))
        assertNull(SongShape.parse(""))
        assertNull(SongShape.parse("90000\n0 255"))
        assertNull(SongShape.parse("90000\n0 x\n0 0"))
        assertNull(SongShape.parse("90000\n0 255\n0 9"))
    }
}
