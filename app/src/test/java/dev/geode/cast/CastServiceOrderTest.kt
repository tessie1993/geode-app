package dev.geode.cast

import android.app.Application
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * Starts and releases reach the service later than they were asked for, so one can be on its way while
 * the other is handled: neither may be lost to the other.
 */
@RunWith(RobolectricTestRunner::class)
class CastServiceOrderTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()

    // One test for both: the count of starts on their way is the process's, and no service takes them here.
    @Test
    fun aReleaseIsSentAfterAStartTheServiceHasNotSeenYet() {
        CastService.release(app, CastService.Target.LINK)
        assertNull("nothing was started", shadowOf(app).nextStartedService)

        assertNull(CastService.start(app, CastService.Target.LINK))
        assertNotNull(shadowOf(app).nextStartedService)
        CastService.release(app, CastService.Target.LINK)
        assertEquals("dev.geode.cast.RELEASE_LINK", shadowOf(app).nextStartedService?.action)
    }

    // Android refuses a stop for an older id while a newer start waits; stopSelf() would take that start down too.
    @Test
    fun aReleaseStopsForItsOwnStartOnly() {
        val controller = Robolectric.buildService(CastService::class.java, Intent().setAction("dev.geode.cast.RELEASE_TV")).create()
        controller.startCommand(0, 7)
        assertEquals(7, shadowOf(controller.get()).stopSelfResultId)
    }
}
