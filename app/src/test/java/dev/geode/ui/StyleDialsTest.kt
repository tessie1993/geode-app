package dev.geode.ui

import dev.geode.data.LookKnobs
import dev.geode.data.VizUiState
import dev.geode.model.StyleKnob
import dev.geode.model.StyleKnobs
import dev.geode.model.TestCatalogue
import dev.geode.model.TestKnobs
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What Looks › Knobs shows, as the style on screen and its knobs change. */
@OptIn(ExperimentalCoroutinesApi::class)
class StyleDialsTest {
    init {
        TestCatalogue.install()
        TestKnobs.install()
    }

    @After
    fun put() = TestKnobs.install()

    private val knobs = LookKnobs(Any())
    private val viz = MutableStateFlow(VizUiState(sceneId = "plasma"))

    @Test
    fun theDialsFollowTheStyleAndEveryTurn() =
        runTest {
            val io = StandardTestDispatcher(testScheduler)
            val seen = mutableListOf<StyleDials>()
            backgroundScope.launch(UnconfinedTestDispatcher(testScheduler)) { styleDials(viz, knobs, io).toList(seen) }
            assertTrue("nothing before the first read, which is not on this thread", seen.isEmpty())
            io.scheduler.runCurrent()
            assertEquals("plasma", seen.single().styleId)
            assertFalse(seen.single().anyTurned)

            viz.value = viz.value.copy(styleKnobs = knobs.turn("", "plasma", "speed", 1f))
            assertEquals(
                listOf("speed"),
                seen
                    .last()
                    .dials
                    .filter { it.turned }
                    .map { it.knob.id },
            )
            assertEquals(
                100,
                seen
                    .last()
                    .dials
                    .first { it.turned }
                    .percent,
            )

            viz.value = viz.value.onStyle("julia")
            assertEquals("the last style's stay until the next one's are read", "plasma", seen.last().styleId)
            io.scheduler.runCurrent()
            assertEquals("julia", seen.last().styleId)
            assertFalse(seen.last().anyTurned)
        }

    @Test
    fun aPinchDoesNotSendTheDialsAgain() =
        runTest(UnconfinedTestDispatcher()) {
            val seen = mutableListOf<StyleDials>()
            backgroundScope.launch { styleDials(viz, knobs, UnconfinedTestDispatcher(testScheduler)).toList(seen) }
            viz.value = viz.value.copy(params = viz.value.params.with("zoom", 1.5f))
            assertEquals(1, seen.size)
        }

    @Test
    fun soundComesFirstAndEachGroupKeepsItsOrder() =
        runTest(UnconfinedTestDispatcher()) {
            val seen = mutableListOf<StyleDials>()
            backgroundScope.launch { styleDials(viz, knobs, UnconfinedTestDispatcher(testScheduler)).toList(seen) }
            val order = listOf("music", "hits", "speed", "color", "glow", "zoom", "fold", "haze")
            assertEquals(order, seen.single().dials.map { it.knob.id })
        }

    @Test
    fun knobsThatCannotBeReadAreNoDialsAndNoCrash() =
        runTest(UnconfinedTestDispatcher()) {
            StyleKnobs.install(
                object : StyleKnobs.Reads by TestKnobs {
                    override fun knobs(
                        assets: Any,
                        styleId: String,
                    ): String = "broken"
                },
            )
            val seen = mutableListOf<StyleDials>()
            backgroundScope.launch { styleDials(viz, knobs, UnconfinedTestDispatcher(testScheduler)).toList(seen) }
            assertTrue(seen.single().dials.isEmpty())
        }

    @Test
    fun aDialIsItsPlaceInTheRangeAndFallsIntoItsRest() {
        val colour = StyleDial(StyleKnob("color", "Colour", "", StyleKnob.About.LOOK, -0.5f, 0.5f, 0f), 0f)
        assertEquals(50, colour.percent)
        assertFalse(colour.turned)
        assertEquals(-0.5f, colour.valueAt(-1f), 0f)
        assertEquals(0.5f, colour.valueAt(2f), 0f)
        assertEquals("near its rest it is at rest", 0f, colour.valueAt(0.51f), 0f)
        assertEquals(0.02f, colour.valueAt(0.52f), 1e-6f)
        val oneWay = StyleDial(StyleKnob("fold", "Extra folds", "", StyleKnob.About.LOOK, 0f, 1f, 0f), 0f)
        assertEquals(0, oneWay.percent)
        assertEquals(0f, oneWay.restFraction, 0f)
    }
}
