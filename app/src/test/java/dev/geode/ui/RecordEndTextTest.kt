package dev.geode.ui

import dev.geode.R
import dev.geode.engine.bridge.RecorderNative
import org.junit.Assert.assertEquals
import org.junit.Test

/** What the app says when a recording ends. */
class RecordEndTextTest {
    private fun text(
        finished: Boolean = true,
        longEnough: Boolean = true,
        kept: Boolean = true,
        why: Int = RecorderNative.RECORD_STOP_USER,
    ) = recordEndText(finished, longEnough, kept, why)

    @Test
    fun `a recording the user stopped is said to be saved`() {
        assertEquals(R.string.record_saved, text())
    }

    @Test
    fun `one that ended by itself says why`() {
        assertEquals(R.string.record_stopped_at_max, text(why = RecorderNative.RECORD_STOP_MAX_LENGTH))
        assertEquals(R.string.record_stopped_resized, text(why = RecorderNative.RECORD_STOP_RESIZED))
        assertEquals(R.string.record_stopped_full, text(why = RecorderNative.RECORD_STOP_FILE_FULL))
    }

    @Test
    fun `one that is not kept never says saved, whatever stopped it`() {
        for (why in RecorderNative.RECORD_STOP_USER..RecorderNative.RECORD_STOP_FAILED) {
            assertEquals(R.string.record_failed, text(finished = false, longEnough = false, kept = false, why = why))
            val short = if (why == RecorderNative.RECORD_STOP_FILE_FULL) R.string.record_failed else R.string.record_too_short
            assertEquals(short, text(longEnough = false, kept = false, why = why))
            assertEquals(R.string.record_failed, text(kept = false, why = why))
        }
    }
}
