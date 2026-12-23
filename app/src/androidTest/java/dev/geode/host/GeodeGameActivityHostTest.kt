package dev.geode.host

import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.journey.aroundApp
import dev.geode.ui.GeodeGameActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/** The first-screen host contract: GameActivity's real surface, with Compose as sibling index 1. */
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class GeodeGameActivityHostTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(HiltAndroidRule(this)).aroundApp(compose)

    @Test
    fun oneNativeSurfaceHasOneComposeSiblingAboveIt() {
        compose.waitForIdle()
        compose.activityRule.scenario.onActivity { activity -> assertHost(activity) }
    }

    @Test
    fun recreationBuildsANewHostOverTheSameOneSurfaceContract() {
        compose.activityRule.scenario.recreate()
        compose.waitForIdle()
        compose.activityRule.scenario.onActivity { activity -> assertHost(activity) }
    }

    private fun assertHost(activity: GeodeGameActivity) {
        val root = activity.window.decorView
        val surfaces = root.allViews().filterIsInstance<SurfaceView>().toList()
        val composeViews = root.allViews().filterIsInstance<ComposeView>().toList()
        assertEquals("exactly one renderer surface", 1, surfaces.size)
        assertEquals("GameActivity's built-in surface", "InputEnabledSurfaceView", surfaces.single().javaClass.simpleName)
        assertEquals("exactly one Compose overlay", 1, composeViews.size)
        val parent = surfaces.single().parent as ViewGroup
        assertSame("the surface and Compose are siblings", parent, composeViews.single().parent)
        assertEquals("native surface stays below Compose", 0, parent.indexOfChild(surfaces.single()))
        assertEquals("Compose is the transparent sibling above the surface", 1, parent.indexOfChild(composeViews.single()))
    }

    private fun View.allViews(): Sequence<View> =
        sequence {
            yield(this@allViews)
            if (this@allViews is ViewGroup) {
                for (i in 0 until childCount) yieldAll(getChildAt(i).allViews())
            }
        }
}
