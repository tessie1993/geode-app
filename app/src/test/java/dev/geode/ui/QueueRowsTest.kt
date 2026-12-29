package dev.geode.ui

import androidx.compose.foundation.layout.height
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import dev.geode.model.QueueTrack
import dev.geode.model.QueueUiState
import dev.geode.ui.theme.LocalTelevision
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.math.abs
import kotlin.math.sign

/** Up next's rows: moved by a drag, which reaches the queue once, and without one. */
@RunWith(RobolectricTestRunner::class)
class QueueRowsTest {
    @get:Rule
    val compose = createComposeRule()

    private val moves = mutableListOf<Pair<Int, Int>>()
    private var queue by mutableStateOf(QueueUiState(listOf("Ash", "Birch", "Cedar", "Dogwood").map { QueueTrack(it, it) }, 1))

    /** As the session does: the song playing keeps playing, wherever its row went. */
    private fun move(
        from: Int,
        to: Int,
    ) {
        moves += from to to
        val playing = queue.tracks[queue.index]
        val tracks = queue.tracks.toMutableList().apply { add(to, removeAt(from)) }
        queue = QueueUiState(tracks, tracks.indexOf(playing))
    }

    private fun show(television: Boolean = false) {
        compose.setContent {
            CompositionLocalProvider(LocalInspectionMode provides true, LocalTelevision provides television) {
                MaterialTheme { QueueRows(queue, emptySet(), {}, ::move, {}, Modifier.height(400.dp)) }
            }
        }
    }

    private fun row(title: String) = compose.onNode(hasText(title) and hasClickAction())

    private fun shownOrder() =
        queue.tracks
            .map { it.title }
            .sortedBy {
                row(it)
                    .getUnclippedBoundsInRoot()
                    .top.value
            }

    /** One move a frame, as a finger sends them. */
    private fun drag(
        title: String,
        rows: Int,
    ) {
        val handle = compose.onNodeWithContentDescription("Move $title")
        val step = row("Ash").getUnclippedBoundsInRoot().let { it.bottom - it.top } / 4
        handle.performTouchInput { down(center) }
        repeat(abs(rows) * 4 + 1) {
            compose.onNodeWithContentDescription("Move $title").performTouchInput {
                moveBy(Offset(0f, step.toPx() * rows.sign))
            }
            compose.waitForIdle()
        }
        assertEquals("nothing is moved during the drag", 0, moves.size)
        compose.onNodeWithContentDescription("Move $title").performTouchInput { up() }
        compose.waitForIdle()
    }

    @Test
    fun aDragMovesTheQueueOnceWhereTheRowIsDropped() {
        show()
        drag("Ash", rows = 2)
        assertEquals(listOf(0 to 2), moves)
        assertEquals(listOf("Birch", "Cedar", "Ash", "Dogwood"), shownOrder())
        row("Birch").assertIsSelected()
    }

    @Test
    fun aRowDraggedAgainIsTakenFromItsNewPlace() {
        show()
        drag("Ash", rows = 2)
        moves.clear()
        drag("Ash", rows = -1)
        assertEquals(listOf(2 to 1), moves)
        assertEquals(listOf("Birch", "Ash", "Cedar", "Dogwood"), shownOrder())
    }

    /** The queue reads the same after it, so nothing but the drop itself can put the rows back in the queue's order. */
    @Test
    fun aRowDroppedAmongItsOwnCopiesLeavesEachRowItsPlace() {
        queue = QueueUiState(listOf("Ash", "Ash", "Birch").map { QueueTrack(it, it) }, 2)
        show()
        compose.onAllNodesWithContentDescription("Move Ash")[0].performTouchInput {
            down(center)
            repeat(10) { moveBy(Offset(0f, height / 5f)) }
        }
        compose.waitForIdle()
        compose.onRoot().performTouchInput { up() }
        compose.waitForIdle()
        assertEquals(listOf(0 to 1), moves)
        moves.clear()
        compose
            .onAllNodes(hasText("Ash") and hasClickAction())
            .fetchSemanticsNodes()
            .minBy { it.boundsInRoot.top }
            .config[SemanticsActions.CustomActions]
            .also { actions -> assertEquals(listOf("Move down"), actions.map { it.label }) }
    }

    @Test
    fun talkBackMovesARowOnePlace() {
        show()

        fun actions(title: String) =
            row(title)
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsActions.CustomActions)
                .orEmpty()
        assertEquals(listOf("Move down"), actions("Ash").map { it.label })
        assertEquals(listOf("Move up"), actions("Dogwood").map { it.label })
        compose.runOnIdle { assertTrue(actions("Cedar").first { it.label == "Move up" }.action()) }
        compose.runOnIdle { assertEquals(listOf(2 to 1), moves) }
    }

    @Test
    fun aTapOnTheHandleOffersTheSameMoves() {
        show()
        compose.onNodeWithContentDescription("Move Birch").performClick()
        compose.onNodeWithText("Move down").performClick()
        compose.runOnIdle { assertEquals(listOf(1 to 2), moves) }
    }

    @Test
    fun aRemoteHasAButtonForEachWay() {
        queue = QueueUiState(queue.tracks.take(2), 0)
        show(television = true)
        compose.onNode(hasContentDescription("Move down") and isEnabled()).performClick()
        compose.runOnIdle { assertEquals(listOf(0 to 1), moves) }
        compose.onNodeWithContentDescription("Move Ash").assertDoesNotExist()
    }
}
