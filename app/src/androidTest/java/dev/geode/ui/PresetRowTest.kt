package dev.geode.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertTouchHeightIsEqualTo
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.geode.model.PresetEntry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** A preset, as a name or as a picture tile: a tap applies, a long press or its TalkBack action opens the sheet. */
@RunWith(AndroidJUnit4::class)
class PresetRowTest {
    @get:Rule
    val compose = createComposeRule()

    private val events = mutableListOf<String>()

    private fun picks(
        applied: String? = null,
        queued: Set<String> = emptySet(),
    ) = PresetPicks(applied, queued, onTap = { events += "tap $it" }, onMenu = { events += "menu $it" })

    private fun showName(
        name: String,
        picks: PresetPicks,
    ) = compose.setContent {
        MaterialTheme { PresetNameCell(PresetEntry(name, sceneId = "julia", builtIn = true), picks) }
    }

    private fun showTile(picks: PresetPicks) =
        compose.setContent {
            MaterialTheme { PresetTile(PresetEntry(NIGHT_DRIVE, sceneId = "julia", builtIn = false), picks) }
        }

    private fun state(text: String) =
        compose
            .onNodeWithText(text)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.StateDescription)

    @Test
    fun aBuiltInShowsItsLookAndActsOnItsStoredName() {
        showName(CHILL, picks())
        val cell = compose.onNodeWithText("Chill")
        cell.assertHeightIsAtLeast(48.dp).performClick()
        cell.performSemanticsAction(SemanticsActions.OnLongClick)
        val custom = cell.fetchSemanticsNode().config[SemanticsActions.CustomActions]
        assertEquals(listOf("Preset actions"), custom.map { it.label })
        compose.runOnUiThread { custom.single().action() }
        assertEquals(listOf("tap $CHILL", "menu $CHILL", "menu $CHILL"), events)
        assertNull(state("Chill"))
    }

    @Test
    fun theAppliedPresetSaysSo() {
        showName(CHILL, picks(applied = CHILL, queued = setOf(CHILL)))
        assertEquals("Applied, In the visual playlist", state("Chill"))
    }

    @Test
    fun aTileAppliesAndItsButtonOpensTheActions() {
        showTile(picks(applied = NIGHT_DRIVE))
        compose.onNodeWithText(NIGHT_DRIVE).performClick()
        compose.onNodeWithContentDescription("Preset actions").assertTouchHeightIsEqualTo(48.dp).performClick()
        assertEquals(listOf("tap $NIGHT_DRIVE", "menu $NIGHT_DRIVE"), events)
        assertEquals("Applied", state(NIGHT_DRIVE))
    }

    private companion object {
        const val CHILL = "julia · Chill"
        const val NIGHT_DRIVE = "Night Drive"
    }
}
