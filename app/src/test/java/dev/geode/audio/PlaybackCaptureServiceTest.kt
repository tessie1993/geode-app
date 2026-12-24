package dev.geode.audio

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * The system stops a projection when a new consent replaces it, and that stop reaches the service's callback
 * through the main looper, after the new projection is in place: it must not end the new capture.
 */
@RunWith(RobolectricTestRunner::class)
class PlaybackCaptureServiceTest {
    @After
    fun tearDown() {
        MediaProjectionHolder.reset()
    }

    @Test
    fun aReplacedProjectionsLateStopLeavesTheNewOne() {
        val service = Robolectric.buildService(PlaybackCaptureService::class.java).create().get()
        val first = FakeProjection()
        service.adopt(first.projection)
        first.stopBySystem()
        val second = FakeProjection()
        service.adopt(second.projection)
        shadowOf(Looper.getMainLooper()).idle()
        assertSame(second.projection, MediaProjectionHolder.projection.value)
    }

    @Test
    fun theCurrentProjectionsStopEndsTheCapture() {
        val service = Robolectric.buildService(PlaybackCaptureService::class.java).create().get()
        val only = FakeProjection()
        service.adopt(only.projection)
        only.stopBySystem()
        shadowOf(Looper.getMainLooper()).idle()
        assertNull(MediaProjectionHolder.projection.value)
    }

    // Android 15 QPR1+ stops every projection when the screen locks: the app must be able to say so.
    @Test
    fun aStopWhileTheScreenIsLockedIsTheLocks() {
        shadowOf(context.getSystemService(KeyguardManager::class.java)).setKeyguardLocked(true)
        val service = Robolectric.buildService(PlaybackCaptureService::class.java).create().get()
        val only = FakeProjection()
        service.adopt(only.projection)
        only.stopBySystem()
        shadowOf(Looper.getMainLooper()).idle()
        assertNull(MediaProjectionHolder.projection.value)
        assertEquals(CaptureEnd.SCREEN_LOCKED, MediaProjectionHolder.endedBy)
    }

    // The status-bar chip, or another app's projection taking over.
    @Test
    fun aStopWithTheScreenOnIsTheSystems() {
        val service = Robolectric.buildService(PlaybackCaptureService::class.java).create().get()
        val only = FakeProjection()
        service.adopt(only.projection)
        only.stopBySystem()
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(CaptureEnd.SYSTEM, MediaProjectionHolder.endedBy)
    }

    @Test
    fun theNotificationsStopIsThePersons() {
        val controller = Robolectric.buildService(PlaybackCaptureService::class.java).create()
        controller.get().adopt(FakeProjection().projection)
        controller.withIntent(Intent().setAction(PlaybackCaptureService.ACTION_STOP)).startCommand(0, 1).destroy()
        assertNull(MediaProjectionHolder.projection.value)
        assertNull(MediaProjectionHolder.endedBy)
    }

    @Test
    fun aNewProjectionForgetsTheLastEnding() {
        val service = Robolectric.buildService(PlaybackCaptureService::class.java).create().get()
        val first = FakeProjection()
        service.adopt(first.projection)
        first.stopBySystem()
        shadowOf(Looper.getMainLooper()).idle()
        service.adopt(FakeProjection().projection)
        assertNull(MediaProjectionHolder.endedBy)
    }

    // Android kills the app when a service is stopped while it still owes startForeground.
    @Test
    fun aStopThatOvertakesTheStartWaitsForIt() {
        val app = shadowOf(context as android.app.Application)
        assertTrue(PlaybackCaptureService.start(context, android.app.Activity.RESULT_OK, Intent()))
        PlaybackCaptureService.stop(context)
        assertNull(app.nextStoppedService)
        val service = Robolectric.buildService(PlaybackCaptureService::class.java, app.nextStartedService).create()
        service.startCommand(0, 1)
        assertNotNull(shadowOf(service.get()).lastForegroundNotification)
        assertTrue(shadowOf(service.get()).isStoppedBySelf)
        service.destroy()
        PlaybackCaptureService.stop(context)
        assertNotNull(app.nextStoppedService)
    }

    private val context: Context get() = ApplicationProvider.getApplicationContext()
}
