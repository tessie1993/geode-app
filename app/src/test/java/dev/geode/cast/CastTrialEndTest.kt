package dev.geode.cast

import android.app.Application
import androidx.test.core.app.ApplicationProvider
import dev.geode.billing.PrefsEntitlementStore
import dev.geode.billing.PrefsTrialStore
import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/** A cast waiting out its last song asks again when the song ends: Pro bought meanwhile keeps it going. */
@RunWith(RobolectricTestRunner::class)
class CastTrialEndTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()

    private fun CastService.set(
        field: String,
        value: Any,
    ) = CastService::class.java.getDeclaredField(field).apply { isAccessible = true }.set(this, value)

    @Test
    fun aCastAllowedAgainAtTheSongsEndIsNotEnded() {
        // A running trial stands for the purchase: a test cannot sign one, and the gate answers the same.
        PrefsTrialStore(PrefsEntitlementStore.open(app)).saveStartedAt(System.currentTimeMillis())
        val service = Robolectric.buildService(CastService::class.java).create().get()
        service.set("lastStartId", 5)
        service.set("stopAtSongEnd", true)

        CastService::class.java.getDeclaredMethod("endIfTrialOver").apply { isAccessible = true }.invoke(service)

        assertNotEquals(5, shadowOf(service).stopSelfResultId)
    }
}
