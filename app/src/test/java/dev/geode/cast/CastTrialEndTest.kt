package dev.geode.cast

import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** A cast waiting out its last song asks again when the song ends: Pro bought meanwhile keeps it going. */
@RunWith(RobolectricTestRunner::class)
class CastTrialEndTest {
    private fun CastService.set(
        field: String,
        value: Any,
    ) {
        val held = CastService::class.java.getDeclaredField(field)
        held.isAccessible = true
        held.set(this, value)
    }

    @Test
    fun aCastAllowedAgainAtTheSongsEndIsNotEnded() {
        val service = Robolectric.buildService(CastService::class.java).create().get()
        service.castAllowed = { true }
        service.set("lastStartId", 5)
        service.set("stopAtSongEnd", true)

        val end = CastService::class.java.getDeclaredMethod("endIfTrialOver")
        end.isAccessible = true
        end.invoke(service)

        assertNotEquals(5, shadowOf(service).stopSelfResultId)
    }
}
