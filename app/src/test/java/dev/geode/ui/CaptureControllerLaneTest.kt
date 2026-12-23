package dev.geode.ui

import android.Manifest
import android.app.Application
import android.media.projection.MediaProjection
import androidx.test.core.app.ApplicationProvider
import dev.geode.audio.CaptureEnd
import dev.geode.audio.CaptureFailure
import dev.geode.audio.FakeProjection
import dev.geode.audio.MediaProjectionHolder
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestCoroutineScheduler
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * The devices open and close on the capture lane, never in the caller: main and the lane are stepped apart here, so
 * each test puts one where the other can overtake it.
 */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class CaptureControllerLaneTest {
    private val app: Application get() = ApplicationProvider.getApplicationContext()

    private class FakeNatives : CaptureNatives {
        val calls = mutableListOf<String>()

        var micOpens = true

        /** Runs inside the next device open: what main does meanwhile. */
        var whileOpening: () -> Unit = {}

        private var mic = false

        override var capturing = false

        override val quiet = false

        private fun opening() = whileOpening.also { whileOpening = {} }()

        override fun micActive() = mic

        override fun startMic(): Boolean {
            calls += "startMic"
            opening()
            mic = micOpens
            return micOpens
        }

        override fun stopMic() {
            calls += "stopMic"
            mic = false
        }

        override fun startCapture(projection: MediaProjection): CaptureFailure? {
            calls += "startCapture"
            opening()
            capturing = true
            return null
        }

        override fun stopCapture() {
            calls += "stopCapture"
            capturing = false
        }
    }

    private class FakeHost(
        private var micPref: Boolean = false,
    ) : CaptureController.Host {
        override val micReactivePref get() = micPref

        val playerOwnsRing = mutableListOf<Boolean>()

        override fun pausePlayback() = Unit

        override fun resetSound(playerOwnsRing: Boolean) {
            this.playerOwnsRing += playerOwnsRing
        }

        override fun setMicReactivePref(on: Boolean) {
            micPref = on
        }
    }

    private val main = TestCoroutineScheduler()
    private val lane = TestCoroutineScheduler()
    private val scope = CoroutineScope(StandardTestDispatcher(main))
    private val natives = FakeNatives()
    private val host = FakeHost()

    private val controller by lazy { controller(host) }

    private fun controller(host: FakeHost): CaptureController =
        CaptureController(
            app,
            scope,
            0L,
            0L,
            host,
            natives,
            io = StandardTestDispatcher(main),
            lane = StandardTestDispatcher(lane),
        ).also {
            it.start()
            main.runCurrent()
        }

    private fun settle() {
        lane.runCurrent()
        main.runCurrent()
    }

    private val micOn get() = controller.micState.value.active

    @Before
    fun setUp() {
        MediaProjectionHolder.reset()
        shadowOf(app).grantPermissions(Manifest.permission.RECORD_AUDIO)
    }

    @After
    fun tearDown() {
        scope.cancel()
        MediaProjectionHolder.reset()
    }

    @Test
    fun theMicIsOpenedAndClosedOnTheLaneOnly() {
        assertNull(controller.setMicEnabled(true))
        main.runCurrent()
        assertEquals(emptyList<String>(), natives.calls)
        assertFalse(micOn)
        settle()
        assertTrue(micOn)
        assertTrue(host.micReactivePref)

        natives.calls.clear()
        controller.setMicEnabled(false)
        assertEquals(emptyList<String>(), natives.calls)
        assertFalse(micOn)
        settle()
        assertEquals(listOf("stopMic"), natives.calls)
    }

    @Test
    fun aStopRightAfterAStartEndsStopped() {
        controller.setMicEnabled(true)
        controller.setMicEnabled(false)
        settle()
        assertEquals(listOf("stopMic"), natives.calls)
        assertFalse(micOn)
        assertFalse(host.micReactivePref)
    }

    @Test
    fun anOpenThatFinishesAfterTheStopIsClosed() {
        var opened = false
        natives.whileOpening = { controller.setMicEnabled(false) }
        controller.setMicEnabled(true) { opened = true }
        settle()
        assertEquals(listOf("startMic", "stopMic"), natives.calls)
        assertFalse(natives.micActive())
        assertFalse(micOn)
        assertFalse(opened)
        assertFalse(host.micReactivePref)
    }

    @Test
    fun aRefusedOpenIsReported() {
        var opened = false
        natives.micOpens = false
        controller.setMicEnabled(true) { opened = true }
        settle()
        assertEquals(MicState(failure = CaptureFailure.UNAVAILABLE), controller.micState.value)
        assertFalse(opened)
    }

    @Test
    fun awayAndStraightBackKeepsTheMicOn() {
        var opened = 0
        controller.setMicEnabled(true) { opened++ }
        settle()
        assertEquals(1, opened)
        controller.onBackground()
        controller.onForeground()
        // The poll looks between the close and the reopen: a mic on its way back has not died.
        natives.whileOpening = {
            assertFalse(natives.micActive())
            controller.refreshMicState()
        }
        controller.refreshMicState()
        settle()
        assertTrue(natives.micActive())
        assertEquals(MicState(active = true), controller.micState.value)
        assertTrue(host.micReactivePref)
    }

    @Test
    fun aMicStillOpeningIsPausedInTheBackgroundAndComesBack() {
        natives.whileOpening = { controller.onBackground() }
        controller.setMicEnabled(true)
        settle()
        assertFalse(natives.micActive())
        controller.onForeground()
        settle()
        assertTrue(natives.micActive())
        assertTrue(micOn)
    }

    @Test
    fun aMicTurnedOffStaysOffThroughTheBackground() {
        controller.setMicEnabled(true)
        settle()
        controller.setMicEnabled(false)
        // The close is still queued, so the device itself still reads as running.
        controller.onBackground()
        controller.onForeground()
        settle()
        assertFalse(natives.micActive())
        assertFalse(micOn)
    }

    @Test
    fun teardownClosesAMicStillOpening() {
        natives.whileOpening = {
            controller.shutdown()
            scope.cancel()
        }
        controller.setMicEnabled(true)
        settle()
        assertFalse(natives.micActive())
        assertTrue(host.playerOwnsRing.last())
    }

    // The mic is the process's: the old session's close may still be queued when the next session restores its mic.
    @Test
    fun theNextSessionsMicOutlivesTheLastOnesClose() {
        controller.setMicEnabled(true)
        settle()
        controller.shutdown()
        val next = controller(FakeHost(micPref = true))
        settle()
        assertTrue(natives.micActive())
        assertTrue(next.micState.value.active)
    }

    @Test
    fun aCaptureWhoseProjectionGoesWhileItOpensIsClosedAndSaysWhy() {
        controller.noteExternalAudioConsentPending()
        natives.whileOpening = {
            MediaProjectionHolder.endedBySystem(CaptureEnd.SCREEN_LOCKED)
            main.runCurrent()
        }
        MediaProjectionHolder.publish(FakeProjection().projection)
        main.runCurrent()
        assertEquals(emptyList<String>(), natives.calls)
        assertTrue(controller.externalAudio.value.holdsSource)
        settle()
        assertFalse(natives.capturing)
        assertEquals(CaptureNotice.Ended(CaptureEnd.SCREEN_LOCKED), controller.notice.value)
        assertEquals(ExternalAudioState(ended = CaptureEnd.SCREEN_LOCKED), controller.externalAudio.value)
        assertTrue(host.playerOwnsRing.last())
    }

    @Test
    fun aStoppedCaptureIsNotShownAgainWhileItsCloseIsQueued() {
        controller.noteExternalAudioConsentPending()
        MediaProjectionHolder.publish(FakeProjection().projection)
        main.runCurrent()
        settle()
        assertTrue(controller.externalAudio.value.active)
        controller.stopExternalAudio()
        assertTrue(natives.capturing)
        controller.refreshExternalAudio()
        main.runCurrent()
        assertFalse(controller.externalAudio.value.active)
        settle()
        assertFalse(natives.capturing)
        assertTrue(host.playerOwnsRing.last())
    }
}
