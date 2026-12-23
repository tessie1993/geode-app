package dev.geode.journey

import android.Manifest
import android.content.ComponentName
import androidx.compose.ui.test.junit4.accessibility.enableAccessibilityChecks
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import androidx.test.uiautomator.UiDevice
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.ui.GeodeGameActivity
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/**
 * Release-candidate end-to-end test combining Hilt injection, Compose accessibility checks,
 * and UI Automator system-level interaction: Home, then back into the app from the launcher's intent.
 */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class SystemUiE2eTest {
    private val hiltRule = HiltAndroidRule(this)
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain =
        RuleChain
            .outerRule(hiltRule)
            .around(Onboarded())
            .aroundApp(compose)

    @get:Rule
    val music: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.READ_MEDIA_AUDIO)

    @Before
    fun setUp() {
        hiltRule.inject()
        compose.enableAccessibilityChecks()
    }

    @Test
    fun playerEmptyScreenSurvivesBackground() {
        compose.awaitEmptyPlayer()
        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        device.pressHome()
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { !compose.activity.hasWindowFocus() }
        val app = ComponentName(compose.activity, GeodeGameActivity::class.java).flattenToString()
        device.executeShellCommand("am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n $app")
        compose.waitUntil(JOURNEY_TIMEOUT_MS) { compose.activity.hasWindowFocus() }
        compose.awaitEmptyPlayer()
    }
}
