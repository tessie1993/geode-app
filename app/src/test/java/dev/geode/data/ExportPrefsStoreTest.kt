package dev.geode.data

import dev.geode.export.ExportCodec
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

/** The Render page's saved codec: every one comes back as it was, and one this version does not know reads as H.264. */
class ExportPrefsStoreTest {
    private val prefs = MemoryPrefs()
    private val store = ExportPrefsStore(prefs)

    // The rates are native's (core/tests/shell_prefs_test.cpp); here a stand-in.
    @Before
    fun rates() {
        ExportFps.install(
            object : ExportFps.Reads {
                override fun options(): List<Int> = listOf(24, 30, 60)

                override fun read(
                    stored: Int,
                    fallback: Int,
                ): Int = if (stored in options()) stored else fallback
            },
        )
    }

    @Test
    fun `every codec is kept`() {
        for (codec in ExportCodec.entries) {
            store.save(ExportDefaults(codec = codec))
            assertEquals(codec, store.load().codec)
        }
    }

    @Test
    fun `an unknown codec reads as H264 and the rest is kept`() {
        store.save(ExportDefaults(fps = 60, codec = ExportCodec.AV1))
        prefs.values[ExportPrefsStore.KEY_CODEC] = "AV2"
        assertEquals(ExportDefaults(fps = 60), store.load())
    }
}
