package dev.geode.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.click
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.geode.data.LookKnobs
import dev.geode.model.TestCatalogue
import dev.geode.model.TestKnobs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Looks › Knobs: eight dials that a finger, a remote and TalkBack can turn and put back. */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w800dp-h900dp-mdpi")
class KnobsPageTest {
    @get:Rule
    val compose = createComposeRule()

    init {
        TestCatalogue.install()
        TestKnobs.install()
    }

    private val knobs = LookKnobs(Any())
    private var styleId by mutableStateOf("plasma")
    private var saved by mutableStateOf("")
    private var resets = 0

    private val dial = SemanticsMatcher.keyIsDefined(SemanticsProperties.ProgressBarRangeInfo)
    private val speed = "Speed. How fast everything moves."

    private fun dials(): StyleDials {
        val values = knobs.values(saved, styleId)
        return StyleDials(styleId, knobs.of(styleId).sortedBy { it.about }.map { StyleDial(it, values.getValue(it.id)) })
    }

    private fun show(
        width: Dp = 411.dp,
        height: Dp = 420.dp,
        fontScale: Float = 1f,
    ) = compose.setContent {
        CompositionLocalProvider(LocalDensity provides Density(1f, fontScale)) {
            MaterialTheme {
                Box(Modifier.size(width, height)) {
                    KnobsPage(
                        dials(),
                        { style, knob, value -> saved = knobs.turn(saved, style, knob, value) },
                        {
                            resets++
                            saved = knobs.reset(saved, styleId)
                        },
                    )
                }
            }
        }
    }

    private fun node(description: String) = compose.onNodeWithContentDescription(description)

    private fun state(description: String) = node(description).fetchSemanticsNode().config.getOrNull(SemanticsProperties.StateDescription)

    private fun actions(description: String) = node(description).fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions)

    @Test
    fun eightSlidersSayTheirNameWhatTheyDoAndWhereTheyStand() {
        show()
        assertEquals(8, compose.onAllNodes(dial).fetchSemanticsNodes().size)
        assertEquals("25%", state(speed))
        node(speed).performSemanticsAction(SemanticsActions.SetProgress) { it(0.6f) }
        assertEquals("60%", state(speed))
        assertEquals(mapOf("speed" to 0.6f), knobs.turned(saved, "plasma"))
    }

    @Test
    fun aDragUpTurnsOneDialAndLeavesTheOthers() {
        show()
        node(speed).performTouchInput {
            down(center)
            repeat(5) { moveBy(Offset(0f, -20f)) }
            up()
        }
        compose.waitForIdle()
        val turned = knobs.turned(saved, "plasma")
        assertEquals(setOf("speed"), turned.keys)
        assertTrue("up turns it up: $turned", turned.getValue("speed") > 0.4f)
    }

    @Test
    fun aSlowDragGetsPastTheRest() {
        show()
        node(speed).performTouchInput {
            down(center)
            repeat(60) { moveBy(Offset(1f, 0f)) }
            up()
        }
        compose.waitForIdle()
        assertTrue(knobs.turned(saved, "plasma").getValue("speed") > 0.35f)
    }

    @Test
    fun twoTapsPutOneDialBack() {
        saved = knobs.turn(knobs.turn("", "plasma", "speed", 1f), "plasma", "glow", 2f)
        show()
        node(speed).performTouchInput { doubleClick() }
        compose.waitForIdle()
        assertEquals(mapOf("glow" to 2f), knobs.turned(saved, "plasma"))
    }

    @Test
    fun onlyATurnedDialOffersTalkBackTheWayBack() {
        show()
        assertNull(actions(speed))
        node(speed).performSemanticsAction(SemanticsActions.SetProgress) { it(1f) }
        compose.runOnIdle { }
        val back = checkNotNull(actions(speed)).single()
        assertEquals("Put this knob back", back.label)
        compose.runOnIdle { back.action() }
        compose.waitForIdle()
        assertEquals("", saved)
    }

    @Test
    fun resetIsThereOnceADialIsTurned() {
        show()
        node("Reset all knobs").assertIsNotEnabled()
        node(speed).performSemanticsAction(SemanticsActions.SetProgress) { it(1f) }
        node("Reset all knobs").assertIsEnabled().performClick()
        compose.waitForIdle()
        assertEquals(1, resets)
        assertEquals("", saved)
    }

    @Test
    fun aRemoteTakesHoldOfADialToTurnIt() {
        show()
        node(speed).performSemanticsAction(SemanticsActions.RequestFocus)
        node(speed).performKeyInput { pressKey(Key.DirectionRight) }
        assertEquals("not held: the arrow only moves on", "", saved)
        node(speed).performSemanticsAction(SemanticsActions.RequestFocus)
        for (key in listOf(Key.Enter, Key.DirectionRight, Key.DirectionUp, Key.DirectionLeft)) {
            node(speed).performKeyInput { pressKey(key) }
            compose.waitForIdle()
        }
        assertEquals("30%", state(speed))
    }

    @Test
    fun nothingMovesAsADialIsTurned() {
        show()
        val before = compose.onAllNodes(dial).fetchSemanticsNodes().map { it.boundsInRoot }
        for (description in listOf(speed, "Extra folds. Folds the shape once more at every step.")) {
            node(description).performSemanticsAction(SemanticsActions.SetProgress) { it(1f) }
            node(description).performTouchInput { click(center) }
            compose.mainClock.advanceTimeBy(1_000)
            assertEquals(before, compose.onAllNodes(dial).fetchSemanticsNodes().map { it.boundsInRoot })
        }
    }

    @Test
    fun aTurnUnderWayEndsWithItsStyle() {
        show()
        node(speed).performTouchInput {
            down(center)
            moveBy(Offset(0f, -60f))
        }
        compose.waitForIdle()
        val plasma = knobs.turned(saved, "plasma")
        assertTrue(plasma.isNotEmpty())
        styleId = "julia"
        compose.waitForIdle()
        compose.onAllNodes(dial)[2].performTouchInput {
            moveBy(Offset(0f, -60f))
            up()
        }
        compose.waitForIdle()
        assertTrue("the next style is untouched", knobs.turned(saved, "julia").isEmpty())
        assertEquals(plasma, knobs.turned(saved, "plasma"))
    }

    @Test
    fun atTwiceTheLettersEveryDialCanBeReachedAndTurned() {
        show(width = 360.dp, fontScale = 2f)
        val all = compose.onAllNodes(dial)
        repeat(8) {
            all[it].performScrollTo().assertWidthIsAtLeast(48.dp).assertHeightIsAtLeast(48.dp)
            all[it].performSemanticsAction(SemanticsActions.SetProgress) { set -> set(0f) }
        }
        compose.waitForIdle()
        assertTrue(knobs.turned(saved, "plasma").size >= 7)
    }

    @Test
    fun allEightStandSideBySideWhereThereIsRoom() {
        show(width = 800.dp)
        val tops = (0 until 8).map { compose.onAllNodes(dial)[it].getUnclippedBoundsInRoot().top }
        assertEquals("$tops", 1, tops.distinct().size)
    }
}
