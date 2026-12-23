package dev.geode.ui

import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTouchHeightIsEqualTo
import androidx.compose.ui.test.assertTouchWidthIsEqualTo
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** A song's row: a tap plays, the ⋮ and the hold open one menu, and TalkBack is offered that menu once. */
@RunWith(AndroidJUnit4::class)
class SongRowTest {
    @get:Rule
    val compose = createComposeRule()

    @Test
    fun theMenuOpensFromTheButtonAndFromAHoldAndATapPlays() {
        val pressed = mutableListOf<String>()
        show { pressed += it }

        compose
            .onNodeWithContentDescription("More for Night Drive")
            .assertIsDisplayed()
            // What a finger hits: the touch target around the drawn button.
            .assertTouchWidthIsEqualTo(48.dp)
            .assertTouchHeightIsEqualTo(48.dp)
            .performClick()
        compose.onNodeWithText("Night Drive").performTouchInput { longClick() }
        compose.onNodeWithText("Night Drive").performClick()
        assertEquals(listOf("menu", "menu", "play"), pressed)
    }

    @Test
    fun talkBackHearsTheSongAndNoSecondMenuOnIt() {
        show { }

        compose
            .onNodeWithText("Night Drive")
            .assertContentDescriptionEquals("Night Drive, Kestrel, Favourite, 4:02")
            .assert(SemanticsMatcher.keyNotDefined(SemanticsActions.OnLongClick))
    }

    private fun show(onPress: (String) -> Unit) {
        compose.setContent {
            MaterialTheme {
                SongRow(
                    title = "Night Drive",
                    subtitle = "Kestrel",
                    artworkUri = null,
                    length = "4:02",
                    playing = false,
                    favourite = true,
                    onClick = { onPress("play") },
                    onMenu = { onPress("menu") },
                    modifier = Modifier.width(360.dp),
                )
            }
        }
    }
}
