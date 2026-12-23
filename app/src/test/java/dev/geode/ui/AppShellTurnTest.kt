package dev.geode.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import dev.geode.model.TabLabels
import dev.geode.ui.theme.LocalGeodeMotion
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Turning the phone, or a window shrinking to picture-in-picture, changes the tab bar for the rail and back. The screen on
 * show stays as it was: with a layout for each, Navigation 3 met the same screen twice in one frame and the app closed.
 */
@RunWith(RobolectricTestRunner::class)
class AppShellTurnTest {
    @get:Rule
    val compose = createComposeRule()

    private val appState = GeodeAppState(dest = GeodeDestination.VISUALS)
    private var wide by mutableStateOf(false)

    @Test
    fun theScreenKeepsItsPlaceAsThePhoneTurns() {
        compose.setContent {
            MaterialTheme {
                val screens =
                    rememberScreens(wide = wide, libraryShowsVisual = false) { screen ->
                        var presses by rememberSaveable { mutableIntStateOf(0) }
                        Button({ presses++ }) { Text("$screen pressed $presses") }
                    }
                AppShell(
                    wide = wide,
                    tabs = GeodeTabs.map { ShellTab(it.name, checkNotNull(it.tab)) },
                    appState = appState,
                    showTabs = true,
                    miniPlayer = null,
                    centerRail = false,
                    tabLabels = TabLabels.ALWAYS,
                ) {
                    Box(Modifier.fillMaxSize()) { ScreenDisplay(appState, screens, LocalGeodeMotion.current) }
                }
            }
        }
        compose.onNodeWithText("VISUALS pressed 0").performClick()
        repeat(TURNS) {
            wide = !wide
            compose.waitForIdle()
            compose.onNodeWithText("VISUALS pressed 1").assertIsDisplayed()
        }
    }

    private companion object {
        const val TURNS = 4
    }
}
