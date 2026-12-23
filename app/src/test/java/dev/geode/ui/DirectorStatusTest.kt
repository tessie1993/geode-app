package dev.geode.ui

import dev.geode.data.SongPlan
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What the Auto Director says it is doing, on the Player's tile and in Auto & screen settings. */
class DirectorStatusTest {
    private fun status(
        on: Boolean = true,
        ownSong: Boolean = true,
        playing: Boolean = true,
        freeMinuteOver: Boolean = false,
        plan: SongPlan = SongPlan.Ready(sections = 8),
    ) = directorStatus(on, ownSong, playing, freeMinuteOver, plan)

    @Test
    fun `off says nothing whatever else is so`() {
        assertEquals(DirectorStatus.Off, status(on = false, ownSong = false, freeMinuteOver = true))
        assertTrue(DirectorStatus.Off.canAct)
    }

    @Test
    fun `the mic and another app need a song, though the last song's plan is still there`() {
        assertEquals(DirectorStatus.NeedsSong, status(ownSong = false))
        assertEquals(DirectorStatus.NeedsSong, status(ownSong = false, freeMinuteOver = true))
        assertEquals(DirectorStatus.NeedsSong, status(plan = SongPlan.None))
    }

    @Test
    fun `a spent free minute is said before the song's own state`() {
        assertEquals(DirectorStatus.FreeMinuteOver, status(freeMinuteOver = true))
        assertEquals(DirectorStatus.FreeMinuteOver, status(freeMinuteOver = true, playing = false))
    }

    @Test
    fun `the song's state is its plan`() {
        assertEquals(DirectorStatus.Learning(40), status(plan = SongPlan.Analysing(0.4f)))
        assertEquals(DirectorStatus.Learning(0), status(plan = SongPlan.Analysing(0f)))
        assertEquals(DirectorStatus.Ready(8, playing = true), status())
        assertEquals(DirectorStatus.Ready(8, playing = false), status(playing = false))
        assertEquals(DirectorStatus.NoAnalysis, status(plan = SongPlan.Unavailable))
    }

    @Test
    fun `the switch is dimmed only while it is on and changes nothing`() {
        val idle = listOf(DirectorStatus.NeedsSong, DirectorStatus.FreeMinuteOver, DirectorStatus.NoAnalysis)
        idle.forEach { assertFalse("$it", it.canAct) }
        val live = listOf(DirectorStatus.Learning(0), DirectorStatus.Ready(8, true), DirectorStatus.Ready(8, false))
        live.forEach { assertTrue("$it", it.canAct) }
    }
}
