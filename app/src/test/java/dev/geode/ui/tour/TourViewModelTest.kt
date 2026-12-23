package dev.geode.ui.tour

import dev.geode.data.AppState
import dev.geode.data.AppStateRepository
import dev.geode.model.GestureTip
import dev.geode.model.TestTourRules
import dev.geode.model.TourChapter
import dev.geode.model.TourCover
import dev.geode.model.TourFacts
import dev.geode.model.TourPlace
import dev.geode.model.TourProgress
import dev.geode.model.TourSpot
import dev.geode.model.spots
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** The tour's state holder against a fake repository: what shows, what is saved, what is asked once. */
@OptIn(ExperimentalCoroutinesApi::class)
class TourViewModelTest {
    private val main = StandardTestDispatcher()

    @Before
    fun setUp() {
        TestTourRules.install()
        Dispatchers.setMain(main)
    }

    @After
    fun tearDown() = Dispatchers.resetMain()

    private class FakeUserData(
        progress: TourProgress,
    ) : AppStateRepository {
        override val value = MutableStateFlow(AppState(tourProgress = progress))

        override suspend fun loaded() = value.value

        override fun current() = value.value

        override suspend fun update(transform: (AppState) -> AppState) {
            value.value = transform(value.value)
        }

        val progress: TourProgress get() = value.value.tourProgress
    }

    private val tabs = setOf(TourSpot.NAV_LIBRARY)
    private val onLibrary = TourFacts(shown = tabs, place = TourPlace.LIBRARY)
    private val onVisuals = TourFacts(shown = tabs + TourChapter.VISUALS.spots, place = TourPlace.VISUALS, playing = true)
    private val onPlayer = TourFacts(shown = tabs + TourSpot.PLAYER_VISUAL, place = TourPlace.PLAYER, playing = true)
    private val onCustomize = TourFacts(shown = tabs + TourChapter.CUSTOMIZE.spots, place = TourPlace.VISUALS, playing = true)
    private val startDone = TourProgress(done = setOf(TourChapter.START))

    private fun TestScope.tour(
        data: FakeUserData,
        facts: TourFacts,
    ): TourViewModel =
        TourViewModel(data).also {
            it.onCover(TourCover())
            it.onFacts(facts)
            settle()
        }

    private fun TestScope.settle() = advanceTimeBy(SETTLE)

    @Test
    fun `a new install is led from a song to the Player and its visual, then shown Looks`() =
        runTest(main) {
            val data = FakeUserData(TourProgress())
            val vm = tour(data, onLibrary)
            assertEquals(TourSpot.PLAY_SONG, vm.spot())
            assertEquals(TourSpot.PLAY_SONG, data.progress.resume)

            vm.onFacts(onLibrary.copy(shown = tabs + TourSpot.NAV_PLAYER, playing = true))
            settle()
            assertEquals(TourSpot.NAV_PLAYER, vm.spot())

            vm.onPrimary()
            assertEquals(TourNav.PLAYER, vm.uiState.value.navigate)
            vm.onNavigated()
            // The Player is not up yet: the run waits for it instead of passing over its visual.
            advanceTimeBy(FACTS_SETTLE)
            assertNull(vm.uiState.value.step)
            assertTrue(data.progress.done.isEmpty())

            vm.onFacts(onPlayer)
            advanceTimeBy(REPLAY_WAIT)
            val visual = vm.uiState.value.step!!
            assertEquals(TourSpot.PLAYER_VISUAL, visual.spot)
            assertEquals(2, visual.count)
            assertTrue(visual.last)

            vm.onPrimary()
            settle()
            assertEquals(setOf(TourChapter.START), data.progress.done)

            vm.onFacts(onVisuals)
            settle()
            assertEquals(TourSpot.VISUALS_TABS, vm.spot())
        }

    @Test
    fun `opening the Player by hand goes on to its visual`() =
        runTest(main) {
            val vm = tour(FakeUserData(TourProgress()), onLibrary.copy(shown = tabs + TourSpot.NAV_PLAYER, playing = true))
            assertEquals(TourSpot.NAV_PLAYER, vm.spot())
            vm.onFacts(onPlayer)
            settle()
            assertEquals(TourSpot.PLAYER_VISUAL, vm.spot())
        }

    @Test
    fun `a replay of the first steps opens the Player`() =
        runTest(main) {
            val vm = tour(FakeUserData(TourProgress.Finished), TourFacts(playing = true))
            vm.replay(listOf(TourChapter.START))
            assertEquals(TourNav.PLAYER, vm.uiState.value.navigate)
            vm.onNavigated()
            vm.onFacts(onPlayer)
            advanceTimeBy(REPLAY_WAIT + SETTLE)
            assertEquals(TourSpot.PLAYER_VISUAL, vm.spot())
        }

    @Test
    fun `opening Visuals by hand ends the first run too`() =
        runTest(main) {
            val data = FakeUserData(TourProgress())
            val vm = tour(data, onLibrary)
            vm.onFacts(onVisuals)
            settle()
            assertEquals(setOf(TourChapter.START), data.progress.done)
            assertEquals(TourSpot.VISUALS_TABS, vm.spot())
        }

    @Test
    fun `a chapter with one control on screen is one step, then the Pro offer`() =
        runTest(main) {
            val data = FakeUserData(startDone)
            val vm = tour(data, onVisuals.copy(shown = setOf(TourSpot.VISUALS_TABS)))
            val step = vm.uiState.value.step!!
            assertEquals(TourSpot.VISUALS_TABS, step.spot)
            assertTrue(step.last)

            vm.onPrimary()
            settle()
            assertNull(vm.uiState.value.step)
            assertEquals(setOf(TourChapter.START, TourChapter.VISUALS), data.progress.done)
            assertNull(data.progress.resume)
        }

    @Test
    fun `a control that leaves mid-step is passed over`() =
        runTest(main) {
            val data = FakeUserData(startDone)
            val vm = tour(data, onCustomize)
            vm.onFacts(onCustomize.copy(shown = setOf(TourSpot.CUSTOMIZE_LIST)))
            settle()
            assertEquals(TourSpot.CUSTOMIZE_LIST, vm.spot())
            vm.onFacts(onCustomize.copy(shown = emptySet()))
            settle()
            assertNull(vm.uiState.value.step)
            assertTrue(TourChapter.CUSTOMIZE in data.progress.done)
        }

    @Test
    fun `skipping the first run turns the tour off and says where to find it`() =
        runTest(main) {
            val data = FakeUserData(TourProgress())
            val vm = tour(data, onLibrary)
            vm.onSkip()
            settle()
            assertNull(vm.uiState.value.step)
            assertEquals(TourProgress.Finished, data.progress)
            assertTrue(vm.uiState.value.replayNote)

            vm.onFacts(onVisuals)
            settle()
            assertNull(vm.uiState.value.step)
        }

    @Test
    fun `skipping a chapter ticks it and nothing else starts in this launch`() =
        runTest(main) {
            val data = FakeUserData(startDone)
            val vm = tour(data, onVisuals)
            vm.onSkip()
            vm.onFacts(TourFacts(shown = TourChapter.STUDIO.spots.toSet()))
            settle()
            assertNull(vm.uiState.value.step)
            assertEquals(setOf(TourChapter.START, TourChapter.VISUALS), data.progress.done)
        }

    @Test
    fun `a chapter left half way picks up there next launch`() =
        runTest(main) {
            val data = FakeUserData(startDone)
            val vm = tour(data, onCustomize)
            vm.onPrimary()
            settle()
            assertEquals(TourSpot.CUSTOMIZE_LIST, data.progress.resume)

            val next = tour(FakeUserData(data.progress), onCustomize)
            assertEquals(TourSpot.CUSTOMIZE_LIST, next.spot())
        }

    @Test
    fun `the tour waits while it is held back and comes back on the same step`() =
        runTest(main) {
            val vm = tour(FakeUserData(startDone), onCustomize)
            vm.onPrimary()
            settle()
            vm.onCover(TourCover(paywall = true))
            settle()
            assertNull(vm.uiState.value.step)
            vm.onCover(TourCover())
            settle()
            assertEquals(TourSpot.CUSTOMIZE_LIST, vm.spot())
        }

    @Test
    fun `the first-run hint waits under a permission ask and shows once it is answered`() =
        runTest(main) {
            val vm = TourViewModel(FakeUserData(TourProgress()))
            vm.onCover(TourCover(permissionRationale = true))
            vm.onFacts(onLibrary)
            settle()
            assertNull(vm.uiState.value.step)
            vm.onCover(TourCover(away = true))
            settle()
            assertNull(vm.uiState.value.step)
            vm.onCover(TourCover())
            settle()
            assertEquals(TourSpot.PLAY_SONG, vm.spot())
        }

    @Test
    fun `no gesture tip is said while a permission ask is up`() =
        runTest(main) {
            val vm = tour(FakeUserData(TourProgress.Finished), onVisuals)
            vm.onCover(TourCover(away = true))
            vm.nudge(GestureTip.DOUBLE_TAP_SHEET)
            assertNull(vm.uiState.value.tip)
            vm.onCover(TourCover())
            vm.nudge(GestureTip.DOUBLE_TAP_SHEET)
            assertEquals(GestureTip.DOUBLE_TAP_SHEET, vm.uiState.value.tip)
        }

    @Test
    fun `Don't show tips turns tips and chapters off until they are turned back on`() =
        runTest(main) {
            val data = FakeUserData(startDone)
            val vm = tour(data, TourFacts(shown = tabs, place = TourPlace.VISUALS))
            vm.nudge(GestureTip.SWIPE_STYLES)
            vm.onTipsOff()
            settle()
            assertNull(vm.uiState.value.tip)
            assertTrue(data.progress.off)
            assertEquals(setOf(GestureTip.SWIPE_STYLES), data.progress.tips)

            vm.nudge(GestureTip.HOLD_TO_RECORD)
            assertNull(vm.uiState.value.tip)
            vm.onFacts(onVisuals)
            settle()
            assertNull(vm.uiState.value.step)

            data.value.value = data.value.value.copy(tourProgress = data.progress.copy(off = false))
            settle()
            assertEquals(TourSpot.VISUALS_TABS, vm.spot())
        }

    @Test
    fun `a replay still plays while tips are off`() =
        runTest(main) {
            val vm = tour(FakeUserData(TourProgress.Finished.copy(off = true)), TourFacts())
            vm.replay(listOf(TourChapter.CUSTOMIZE))
            vm.onNavigated()
            vm.onFacts(TourFacts(shown = TourChapter.CUSTOMIZE.spots.toSet(), place = TourPlace.VISUALS))
            advanceTimeBy(REPLAY_WAIT + SETTLE)
            assertEquals(TourSpot.CUSTOMIZE_KNOBS, vm.spot())
        }

    @Test
    fun `a replay opens the screen, waits for it and changes no tick`() =
        runTest(main) {
            val data = FakeUserData(TourProgress.Finished)
            val vm = tour(data, TourFacts())
            vm.replay(listOf(TourChapter.STUDIO, TourChapter.CUSTOMIZE))
            assertEquals(TourNav.CUSTOMIZE, vm.uiState.value.navigate)
            vm.onNavigated()
            vm.onFacts(TourFacts(shown = TourChapter.CUSTOMIZE.spots.toSet(), place = TourPlace.VISUALS))
            // The facts have settled, but the replay's own wait (longer than the debounce) has not run out.
            advanceTimeBy(FACTS_SETTLE)
            assertNull(vm.uiState.value.step)
            advanceTimeBy(REPLAY_WAIT)
            assertEquals(TourSpot.CUSTOMIZE_KNOBS, vm.spot())
            assertTrue(vm.uiState.value.replay)

            vm.onSkip()
            settle()
            assertNull(vm.uiState.value.step)
            assertNull(vm.uiState.value.navigate)
            assertFalse(vm.uiState.value.replayNote)
            assertEquals(TourProgress.Finished, data.progress)
        }

    @Test
    fun `a replay whose screen has no control to point at ends by itself`() =
        runTest(main) {
            val vm = tour(FakeUserData(TourProgress.Finished), TourFacts())
            vm.replay(listOf(TourChapter.STUDIO))
            vm.onNavigated()
            advanceTimeBy(REPLAY_WAIT + SETTLE)
            assertNull(vm.uiState.value.step)
            vm.onFacts(TourFacts(shown = TourChapter.STUDIO.spots.toSet()))
            settle()
            assertNull(vm.uiState.value.step)
        }

    @Test
    fun `a gesture tip is said once, and never over a step`() =
        runTest(main) {
            val data = FakeUserData(TourProgress.Finished)
            val vm = tour(data, onVisuals)
            vm.nudge(GestureTip.SWIPE_STYLES)
            assertEquals(GestureTip.SWIPE_STYLES, vm.uiState.value.tip)
            vm.nudge(GestureTip.HOLD_TO_RECORD)
            assertEquals(GestureTip.SWIPE_STYLES, vm.uiState.value.tip)
            vm.onTipRead()
            settle()
            assertNull(vm.uiState.value.tip)
            assertEquals(setOf(GestureTip.SWIPE_STYLES), data.progress.tips)
            vm.nudge(GestureTip.SWIPE_STYLES)
            assertNull(vm.uiState.value.tip)

            val touring = tour(FakeUserData(startDone), onVisuals)
            touring.nudge(GestureTip.SWIPE_STYLES)
            assertNull(touring.uiState.value.tip)
        }

    @Test
    fun `Reset all clears everything and greets the next launch, not this one`() =
        runTest(main) {
            val data = FakeUserData(TourProgress.Finished.copy(tips = setOf(GestureTip.SWIPE_STYLES)))
            val vm = tour(data, onLibrary)
            vm.reset()
            settle()
            assertEquals(TourProgress(), data.progress)
            assertNull(vm.uiState.value.step)

            val next = tour(FakeUserData(data.progress), onLibrary)
            assertEquals(TourSpot.PLAY_SONG, next.spot())
        }

    private fun TourViewModel.spot(): TourSpot? = uiState.value.step?.spot

    private companion object {
        const val SETTLE = TourViewModel.SETTLE_MS + TourViewModel.OFFER_DELAY_MS + 100
        const val REPLAY_WAIT = TourViewModel.REPLAY_SETTLE_MS
        const val FACTS_SETTLE = TourViewModel.SETTLE_MS + 100
    }
}
