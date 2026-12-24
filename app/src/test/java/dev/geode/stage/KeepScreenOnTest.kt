package dev.geode.stage

import android.app.Activity
import android.app.Presentation
import android.view.SurfaceView
import android.widget.FrameLayout
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner

/**
 * Keep screen on has two reasons, the user's setting and a connected display that shows the stage. Each used to write
 * the flag over the other, and the display put back the setting it had found, not the one chosen meanwhile.
 */
@RunWith(RobolectricTestRunner::class)
class KeepScreenOnTest {
    private val activity = Robolectric.buildActivity(Activity::class.java).create().get()
    private val surface = SurfaceView(activity)
    private val controller = StageSurfaceController(surface, FrameLayout(activity))

    private fun present() = controller.moveToPresentation(Presentation(activity, activity.windowManager.defaultDisplay))

    @Test
    fun turningTheSettingOffLeavesAConnectedDisplayOn() {
        controller.keepScreenOn = true
        present()
        controller.keepScreenOn = false
        assertTrue(surface.keepScreenOn)
    }

    @Test
    fun theSettingChosenMeanwhileHoldsOnceTheDisplayIsGone() {
        controller.keepScreenOn = true
        present()
        controller.keepScreenOn = false
        controller.restoreToActivity()
        assertFalse(surface.keepScreenOn)

        present()
        controller.keepScreenOn = true
        controller.restoreToActivity()
        assertTrue(surface.keepScreenOn)
    }
}
