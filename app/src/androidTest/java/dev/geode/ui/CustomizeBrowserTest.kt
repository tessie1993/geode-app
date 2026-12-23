package dev.geode.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.unit.dp
import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.geode.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Customize's browser (owner, 2026-11-12) over the engine's own map (core/viz/CustomizeMap through
 * libgeode): the categories are one strip, a tab opens on its Basics with no header and its other
 * groups folded under them, an opened group stays open (several at once, and when its tab is left and
 * come back to), and TalkBack's Collapse all closes the tab's groups and nobody else's. Each control is drawn as its name, so the test reads
 * what the map put where. The state is hoisted here as CustomizePanel hoists it into
 * CustomizeGroupsStore.
 */
@RunWith(AndroidJUnit4::class)
class CustomizeBrowserTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private var tab by mutableStateOf(CustomizeCategory.QUICK_KNOBS)
    private var open by mutableStateOf(emptySet<String>())

    private fun setBrowser() {
        compose.setContent {
            MaterialTheme {
                CustomizeBrowser(
                    categories = CustomizeCategory.entries,
                    selected = tab,
                    onSelect = { tab = it },
                    sectionsOf = CustomizeMapTable::sectionsOf,
                    openGroups = open,
                    onToggleGroup = { s -> open = if (s.path in open) open - s.path else open + s.path },
                    onCollapseAll = { c -> open = open.filterTo(mutableSetOf()) { !it.startsWith("${c.name}/") } },
                    sectionLocked = { false },
                    // Short, so a tab of open groups scrolls on any emulator.
                    modifier = Modifier.fillMaxWidth().height(BROWSER_HEIGHT),
                ) { section -> section.controls.forEach { Text(it) } }
            }
        }
    }

    private fun openTab(category: CustomizeCategory) {
        // The strip draws only the cells in view, so a far one is scrolled to first.
        compose.onNode(isStrip).performScrollToNode(hasText(category.title))
        compose.onNode(isTab and hasText(category.title)).performClick()
        compose.waitForIdle()
    }

    private fun scrollTo(text: String) {
        compose.onNode(hasScrollToNodeAction() and !isStrip).performScrollToNode(hasText(text))
    }

    @Test
    fun aTabOpensOnItsBasicsWithTheOtherGroupsFolded() {
        setBrowser()
        openTab(CustomizeCategory.LOOK)
        assertEquals(CustomizeCategory.LOOK, tab)
        compose.onNodeWithText("Palette").assertIsDisplayed()
        compose.onNodeWithText("Basics").assertDoesNotExist()
        scrollTo("Colour detail")
        compose.onNodeWithText("Colour detail").assertIsDisplayed()
        compose.onNodeWithText("Hue shift").assertDoesNotExist()
        assertTrue(open.isEmpty())
    }

    @Test
    fun aFoldedGroupSaysWhatIsInside() {
        setBrowser()
        openTab(CustomizeCategory.MUSIC)
        val group = CustomizeMapTable.sectionsOf(CustomizeCategory.MUSIC).first { it.id == "song_events" }
        scrollTo(group.title)
        // Title and line are one header for TalkBack.
        compose.onNode(hasText(group.title) and hasText(group.what)).assertIsDisplayed()
    }

    @Test
    fun groupsOpenTogetherAndStayOpenAcrossTabs() {
        setBrowser()
        openTab(CustomizeCategory.LOOK)
        scrollTo("Light detail")
        compose.onNodeWithText("Light detail").performClick()
        scrollTo("Colour detail")
        compose.onNodeWithText("Colour detail").performClick()
        scrollTo("Hue shift")
        compose.onNodeWithText("Hue shift").assertIsDisplayed()
        // Another tab and back: a tab is not a back step, and what was open is open again.
        openTab(CustomizeCategory.SHAPE)
        compose.onNodeWithText("Hue shift").assertDoesNotExist()
        openTab(CustomizeCategory.LOOK)
        scrollTo("Gamma")
        compose.onNodeWithText("Gamma").assertIsDisplayed()
        assertEquals(setOf("LOOK/light_detail", "LOOK/colour_detail"), open)
    }

    @Test
    fun collapseAllClosesThisTabOnly() {
        setBrowser()
        openTab(CustomizeCategory.SHAPE)
        scrollTo("Symmetry")
        compose.onNodeWithText("Symmetry").performClick()
        openTab(CustomizeCategory.LOOK)
        scrollTo("Colour detail")
        compose.onNodeWithText("Colour detail").performClick()
        // The label is the app's own string, as TalkBack reads it, not a copy of its English.
        val collapse = compose.activity.getString(R.string.customize_collapse_all)
        val actions = compose.onNodeWithText("Colour detail").fetchSemanticsNode().config[SemanticsActions.CustomActions]
        compose.runOnIdle { actions.first { it.label == collapse }.action() }
        compose.waitForIdle()
        compose.onNodeWithText("Hue shift").assertDoesNotExist()
        assertEquals(setOf("SHAPE/symmetry"), open)
    }

    @Test
    fun styleExtrasHasNoBasicsAndOpensOnItsGroups() {
        setBrowser()
        openTab(CustomizeCategory.ENGINE)
        compose.onNodeWithText("Fluid: flow").assertIsDisplayed()
        assertTrue(open.isEmpty())
    }

    private companion object {
        val isTab = SemanticsMatcher.keyIsDefined(SemanticsProperties.Selected)

        // The strip is the horizontal scroller; the controls are the other one.
        val isStrip = SemanticsMatcher.keyIsDefined(SemanticsProperties.HorizontalScrollAxisRange)
    }
}

private val BROWSER_HEIGHT = 360.dp
