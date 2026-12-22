package dev.geode.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/** A setting that redraws the whole app is written once, when the finger leaves the slider, not on every move. */
@RunWith(RobolectricTestRunner::class)
class CommitSliderTest {
    @get:Rule
    val compose = createComposeRule()

    private val commits = mutableListOf<Float>()
    private var shown = 0f

    private val slider = SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo)

    private fun show() {
        compose.setContent {
            MaterialTheme {
                CommitSlider(
                    value = 0f,
                    onCommit = { commits += it },
                    label = { "At $it" },
                    valueRange = 0f..1f,
                ) { at, slider ->
                    shown = at
                    Column { slider() }
                }
            }
        }
    }

    @Test
    fun aDragMovesTheSliderAndIsWrittenOnceOnRelease() {
        show()
        compose.onNode(slider).performTouchInput {
            down(centerLeft)
            repeat(5) { moveBy(center.copy(x = width / 10f, y = 0f)) }
        }
        compose.runOnIdle {
            assertTrue("the slider follows the finger: $shown", shown > 0.2f)
            assertEquals(emptyList<Float>(), commits)
        }
        compose.onNode(slider).performTouchInput { up() }
        compose.runOnIdle { assertEquals(listOf(shown), commits) }
    }

    @Test
    fun aTalkBackChangeIsWrittenAtOnce() {
        show()
        compose.onNode(slider).performSemanticsAction(SemanticsActions.SetProgress) { it(0.5f) }
        compose.runOnIdle { assertEquals(listOf(0.5f), commits) }
    }
}
