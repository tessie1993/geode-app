package dev.geode.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.test.junit4.createComposeRule
import dev.geode.engine.bridge.ResponderNative
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * The Song events page polls the event lights every frame or so. A poll is a new array each time, so only what draws
 * a light or the cost may read it: the rows, their chips and the headings must not compose again for a light.
 */
@RunWith(RobolectricTestRunner::class)
class SongEventsRecomposeTest {
    @get:Rule
    val compose = createComposeRule()

    private val catalogue =
        ResponseCatalogue.parse(
            """
            category|0|Instruments
            category|1|Song
            row|0|KICK|Kick|0|0
            row|1|SNARE|Snare|0|0
            row|10|BEAT|Beat|1|1
            """.trimIndent(),
        )

    private var polls = 0
    private var latest = FloatArray(0)

    // Every poll a new array, as JNI hands one over; the kick's light moves on every second one.
    private fun poll(): FloatArray {
        polls++
        latest =
            FloatArray(ResponderNative.RESP_STATUS_VALUES).also {
                it[0] = (polls / 2 % 2).toFloat()
                it[10] = 0.5f
                it[ResponderNative.RESP_STATUS_BUDGET] = 1f
            }
        return latest
    }

    @Test
    fun movingLightsComposeNoRowAgain() {
        var rowPasses = 0
        val lights = HashMap<Int, () -> Float>()
        compose.mainClock.autoAdvance = false
        compose.setContent {
            Column {
                SongEventsList(catalogue, rememberResponderStatus(::poll)) { info, light ->
                    SideEffect { rowPasses++ }
                    lights[info.row] = light
                }
            }
        }
        compose.mainClock.advanceTimeBy(POLLS * POLL_MS)
        compose.waitForIdle()

        assertTrue("polls $polls", polls >= POLLS)
        assertEquals("row passes", catalogue.rows.size, rowPasses)
        // The light a row was handed still reads the latest frame.
        assertEquals(latest[0], lights.getValue(0)(), 0f)
        assertEquals(latest[10], lights.getValue(10)(), 0f)
    }

    @Test
    fun aRepeatedFrameIsNoChange() {
        var reads = 0
        var seen = FloatArray(0)
        compose.mainClock.autoAdvance = false
        compose.setContent {
            val now = rememberResponderStatus { floatArrayOf(0.25f, 0f, 1f) }.value
            SideEffect {
                reads++
                seen = now
            }
        }
        compose.mainClock.advanceTimeBy(POLLS * POLL_MS)
        compose.waitForIdle()

        // The first composition and the first poll; every later poll repeats it.
        assertEquals(2, reads)
        assertEquals(0.25f, seen[0], 0f)
    }

    private companion object {
        const val POLLS = 10L
        const val POLL_MS = 80L
    }
}
