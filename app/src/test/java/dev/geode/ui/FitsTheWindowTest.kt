package dev.geode.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.geode.ui.pro.COMPARE_ROWS
import dev.geode.ui.pro.CompareRowView
import dev.geode.ui.theme.geodeColorScheme
import dev.geode.ui.theme.geodeTypography
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** What a small window or large text once put out of reach, cut off or broke: a phone on its side, text at 150 %. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FitsTheWindowTest {
    @get:Rule
    val compose = createComposeRule()

    private fun show(
        fontScale: Float = 1f,
        content: @Composable () -> Unit,
    ) = compose.setContent {
        val density = LocalDensity.current.density
        CompositionLocalProvider(LocalDensity provides Density(density, fontScale)) {
            MaterialTheme(colorScheme = geodeColorScheme(), typography = geodeTypography(), content = content)
        }
    }

    private fun SemanticsNodeInteraction.layout(): TextLayoutResult {
        val results = mutableListOf<TextLayoutResult>()
        fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action?.invoke(results)
        return results.first()
    }

    @Test
    @Config(qualifiers = UPRIGHT)
    fun aPresetCanMoveToTheLastOfManyFolders() {
        var moved = ""
        val folders = List(FOLDERS) { "Folder $it" }
        show { MovePresetDialog("Mine", "", folders, onDismiss = {}, onMove = { moved = it }, onNewFolder = {}) }
        compose
            .onNodeWithText(folders.last())
            .performScrollTo()
            .assertIsDisplayed()
            .performClick()
        compose.runOnIdle { assertEquals(folders.last(), moved) }
    }

    @Test
    @Config(qualifiers = UPRIGHT)
    fun aLongHeadingIsSetSmallerNotCut() {
        show { Box(Modifier.width(NARROW_PAGE)) { ScreenHeading("Auto & screen settings", onBack = {}) } }
        assertFalse(compose.onNodeWithText("Auto & screen settings").layout().isLineEllipsized(0))
    }

    @Test
    @Config(qualifiers = UPRIGHT)
    fun anUnavailableMainButtonKeepsItsWords() {
        var ground = Color.Unspecified
        show {
            ground = MaterialTheme.colorScheme.background
            BigButton("Render 1080p video", {}, enabled = false)
        }
        // The bar's own dimming is all of it: ink as strong as when it is on, over a bar just as strong.
        val ink =
            compose
                .onNodeWithText("Render 1080p video", useUnmergedTree = true)
                .layout()
                .layoutInput.style.color
        assertEquals(ground, ink)
    }

    @Test
    @Config(qualifiers = UPRIGHT)
    fun theOfferBreaksNoWordWithLargeText() {
        // The counted rows ask the native engine for their numbers; those are the shortest cells.
        val rows = COMPARE_ROWS.filter { it.freeCount == null && it.proCount == null }
        show(fontScale = 1.5f) {
            Column(Modifier.width(OFFER_WIDTH).verticalScroll(rememberScrollState())) {
                for (row in rows) CompareRowView(row, highlighted = false)
            }
        }
        val isText = SemanticsMatcher.keyIsDefined(SemanticsProperties.Text)
        val cells = compose.onAllNodes(isText, useUnmergedTree = true)
        val broken =
            List(cells.fetchSemanticsNodes().size) { cells[it].layout() }.filter { cell ->
                (1 until cell.lineCount).any { !cell.layoutInput.text[cell.getLineStart(it) - 1].isWhitespace() }
            }
        assertEquals(emptyList<String>(), broken.map { it.layoutInput.text.text })
    }

    private companion object {
        const val UPRIGHT = "w411dp-h891dp-xhdpi"
        const val FOLDERS = 40
        val NARROW_PAGE = 340.dp

        /** The upright phone less the offer's margins. */
        val OFFER_WIDTH = 371.dp
    }
}
