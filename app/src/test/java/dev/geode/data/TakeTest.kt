package dev.geode.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The lines `geode_take_find` answers with (core/api/geode_song_map_api.h), read back in their order. */
class TakeTest {
    @Test
    fun readsNativesLines() {
        val take = Take.parse("content://media/7\n42000\n3000\n1080\n2400\n30\nneon_chrome_sea\n/data/analysis/1f-take.bin")
        assertEquals(Take("content://media/7", 42_000L, 3_000L, 1080, 2400, 30, "neon_chrome_sea", "/data/analysis/1f-take.bin"), take)
    }

    @Test
    fun aVideoWithoutATakeHasNone() = assertNull(Take.parse(""))
}
