package dev.geode.journey

import android.Manifest
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.accessibility.enableAccessibilityChecks
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.lifecycle.Lifecycle
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.LargeTest
import androidx.test.rule.GrantPermissionRule
import dagger.hilt.android.testing.HiltAndroidRule
import dagger.hilt.android.testing.HiltAndroidTest
import dev.geode.ui.GeodeGameActivity
import org.junit.Rule
import org.junit.Test
import org.junit.rules.RuleChain
import org.junit.runner.RunWith

/** Every tab of the shell opens, and Settings from the menu, for a user past onboarding who let the app see their music. */
@LargeTest
@HiltAndroidTest
@RunWith(AndroidJUnit4::class)
class ShellTabsTest {
    private val compose = createAndroidComposeRule<GeodeGameActivity>()

    @get:Rule
    val rules: RuleChain = RuleChain.outerRule(HiltAndroidRule(this)).around(Onboarded()).aroundApp(compose)

    /**
     * Music access, granted up front as a user who said yes would have: the Library tab asks for
     * it otherwise, and the system dialog is another app's window that no Compose finder sees.
     */
    @get:Rule
    val music: GrantPermissionRule = GrantPermissionRule.grant(Manifest.permission.READ_MEDIA_AUDIO)

    @Test
    fun everyTabOpens() {
        compose.enableAccessibilityChecks()
        // Seeded past onboarding: the shell starts on the Player tab with an empty queue.
        compose.awaitEmptyPlayer()

        compose.tap("Library")
        compose.awaitNoNode(hasText("Pick something to play"))

        compose.tap(VISUALS)
        compose.awaitNode(hasContentDescription(LIVE_VISUAL))

        // Default intent is BOTH, which shows Studio (behind its Pro gate for a free user).
        compose.tap("Studio")
        compose.waitForIdle()

        // Sound is a page of the Player, beside the song.
        compose.tap("Player")
        compose.awaitEmptyPlayer()
        compose.tap("Sound")
        compose.awaitNode(hasContentDescription("Equalizer"))

        // Settings opens from every screen's ⋮ menu. It is a list of fourteen tabs; a tab opens as its page, ‹ › step to the next one
        // and ← returns to the list. The list is lazy, so the waits name the first two tabs: the
        // later ones sit below the fold on a phone-sized emulator and are never composed. (Before
        // the regroup this walked Behaviour & gestures into Visuals; both tabs are gone.)
        compose.openSettings()
        compose.awaitNode(hasText("Playback"))
        compose.tap("Playback")
        compose.awaitNode(hasText("Sleep timer"))
        compose.tap("Next group")
        // Sound & equalizer's page: its title in the header, the list itself no longer shown.
        compose.awaitNode(hasText("Sound & equalizer"))
        compose.tap("Back to Settings")
        compose.awaitNode(hasText("Playback"))

        // Back returns to the page Settings was opened from, and from there to the song.
        compose.tap("Back")
        compose.awaitNode(hasContentDescription("Equalizer"))
        UiTourTouch.back()
        compose.awaitEmptyPlayer()
    }

    /**
     * Coming back to the app finds the tab bar on Looks, however long it was away: the chrome's
     * sleep timer used to run out in the background, and with no track loaded the bar faded even
     * under the open options.
     */
    @Test
    fun theTabBarIsThereWhenTheAppComesBack() {
        compose.awaitEmptyPlayer()
        compose.tap(VISUALS)
        compose.awaitNode(hasContentDescription(LIVE_VISUAL))

        compose.activityRule.scenario.moveToState(Lifecycle.State.CREATED)
        compose.activityRule.scenario.moveToState(Lifecycle.State.RESUMED)
        // Under 360 dp only the selected tab keeps its text; the others are named by content description.
        val libraryTab = (hasText("Library") or hasContentDescription("Library")) and hasClickAction()
        compose.awaitNode(libraryTab)

        // Past the default 6 s fade: the options are up, so the bar stays.
        Thread.sleep(FADE_AND_MORE_MS)
        compose.awaitNode(libraryTab)
        compose.tap("Library")
        compose.awaitNoNode(hasText("Pick something to play"))
    }

    private companion object {
        const val FADE_AND_MORE_MS = 8_000L
    }
}
