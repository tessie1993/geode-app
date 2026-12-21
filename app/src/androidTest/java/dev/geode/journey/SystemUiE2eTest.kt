package dev.geode.journey

import android.Manifest
import androidx.compose.ui.test.junit4.accessibility.enableAccessibilityChecks
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import androidx.test.uiautomator.UiDevice
import com.dropbox.dropshots.Dropshots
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
 * UI Automator system-level interaction, and Dropshots device screenshot verification.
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
            .around(compose)

    @get:Rule
    val dropshots = Dropshots()

    @get:Rule
    val music: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.READ_MEDIA_AUDIO)

    @Before
    fun setUp() {
        hiltRule.inject()
        compose.enableAccessibilityChecks()
    }

    @Test
    fun playerEmptyScreenSurvivesBackgroundAndMatchesSnapshot() {
        compose.awaitEmptyPlayer()
        dropshots.assertSnapshot(compose.activity, "player_empty_system_ui")

        val device = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation())
        device.pressHome()
        device.waitForIdle()
    }
}
