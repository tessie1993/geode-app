package dev.geode.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * TalkBack's view of the app's slider (#996): a labelled slider is one stop that reads its row's
 * line, name with value and unit, and the line itself is not read a second time.
 */
@RunWith(AndroidJUnit4::class)
class CrystalSliderTest {
    @get:Rule
    val compose = createComposeRule()

    private var speed by mutableFloatStateOf(1f)

    private fun showSpeed() {
        compose.setContent {
            MaterialTheme {
                CrystalSlider(
                    label = "Speed  %.2fx".format(speed),
                    value = speed,
                    onValueChange = { speed = it },
                    valueRange = 0.5f..2f,
                    accessibilityStep = 0.05f,
                )
            }
        }
    }

    private fun stateIs(text: String) = SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text)

    @Test
    fun labelledSliderReadsItsLineOnce() {
        showSpeed()
        compose.onNode(stateIs("Speed  1.00x")).assertExists()
        // The drawn line is cleared from semantics, so TalkBack does not stop on it as well.
        compose.onAllNodesWithText("Speed  1.00x", useUnmergedTree = true).assertCountEquals(0)
    }

    @Test
    fun accessibilityStepSetsTheSwipeIncrement() {
        showSpeed()
        val range = compose.onNode(stateIs("Speed  1.00x")).fetchSemanticsNode().config[SemanticsProperties.ProgressBarRangeInfo]
        // 0.5..2 in 0.05 steps: 30 intervals, 29 stops between the ends.
        assertEquals(29, range.steps)
        assertEquals(0.5f..2f, range.range)
    }

    @Test
    fun settingProgressUpdatesTheValueAndItsDescription() {
        showSpeed()
        compose.onNode(stateIs("Speed  1.00x")).performSemanticsAction(SemanticsActions.SetProgress) { it(1.5f) }
        compose.runOnIdle { assertEquals(1.5f, speed, 1e-4f) }
        compose.onNode(stateIs("Speed  1.50x")).assertExists()
    }

    /** A remote's arrow moves by the caller's own step: Material's hundredth of the track is rounded away by its snap. */
    @Test
    fun anArrowKeyMovesOneStep() {
        showSpeed()
        val slider = compose.onNode(stateIs("Speed  1.00x"))
        slider.requestFocus()
        slider.performKeyInput { pressKey(Key.DirectionRight) }
        compose.runOnIdle { assertEquals(1.05f, speed, 1e-4f) }
        compose.onNode(stateIs("Speed  1.05x")).performKeyInput {
            pressKey(Key.DirectionLeft)
            pressKey(Key.DirectionLeft)
        }
        compose.runOnIdle { assertEquals(0.95f, speed, 1e-4f) }
    }

    @Test
    fun valueDescriptionWithoutLabelDrawsNoLine() {
        compose.setContent {
            MaterialTheme {
                CrystalSlider(value = 0.5f, onValueChange = {}, valueDescription = "Dim: 50%")
            }
        }
        compose.onNode(stateIs("Dim: 50%")).assertExists()
        compose.onAllNodesWithText("Dim: 50%", useUnmergedTree = true).assertCountEquals(0)
    }

    /** Unlabelled, the app adds nothing: TalkBack hears what a plain Material Slider at that value says. */
    @Test
    fun unlabelledSliderKeepsMaterialsDefaults() {
        compose.setContent {
            MaterialTheme {
                Column {
                    CrystalSlider(value = 0.5f, onValueChange = {}, modifier = Modifier.testTag(CRYSTAL))
                    Slider(value = 0.5f, onValueChange = {}, modifier = Modifier.testTag(MATERIAL))
                }
            }
        }
        val slider = SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo)
        val crystal = compose.onNode(slider and hasTestTag(CRYSTAL)).fetchSemanticsNode()
        val material = compose.onNode(slider and hasTestTag(MATERIAL)).fetchSemanticsNode()
        assertEquals(
            material.config.getOrNull(SemanticsProperties.StateDescription),
            crystal.config.getOrNull(SemanticsProperties.StateDescription),
        )
        assertEquals(0, crystal.config[SemanticsProperties.ProgressBarRangeInfo].steps)
    }

    private companion object {
        const val CRYSTAL = "crystal"
        const val MATERIAL = "material"
    }
}
