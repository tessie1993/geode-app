package dev.geode.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.geode.R
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** The Player with nothing playing: a first run is offered a song or a sound, a later one its last song. */
@RunWith(AndroidJUnit4::class)
class NothingPlayingTest {
    @get:Rule
    val compose = createComposeRule()

    private fun text(id: Int): String = InstrumentationRegistry.getInstrumentation().targetContext.getString(id)

    @Test
    fun resumingIsOfferedOnlyOnceSomethingWasPlayed() {
        var hasHistory by mutableStateOf<Boolean?>(null)
        val pressed = mutableListOf<String>()
        compose.setContent {
            MaterialTheme {
                NothingPlayingActions(
                    hasHistory = hasHistory,
                    onResume = { pressed += "resume" },
                    onChooseSong = { pressed += "choose" },
                    onListenToApp = { pressed += "app" },
                    onListenToMic = { pressed += "mic" },
                )
            }
        }
        compose.onNodeWithText(text(R.string.player_choose_song)).assertDoesNotExist()

        hasHistory = false
        compose.onNodeWithText(text(R.string.action_resume_last_played)).assertDoesNotExist()
        compose.onNodeWithText(text(R.string.player_choose_song)).assertIsDisplayed().performClick()
        compose.onNodeWithText(text(R.string.library_empty_listen)).assertIsDisplayed().performClick()
        compose.onNodeWithText(text(R.string.library_empty_listen_mic)).performClick()

        hasHistory = true
        compose.onNodeWithText(text(R.string.player_choose_song)).assertIsDisplayed()
        compose.onNodeWithText(text(R.string.action_resume_last_played)).assertIsDisplayed().performClick()
        assertEquals(listOf("choose", "mic", "resume"), pressed)
    }
}
