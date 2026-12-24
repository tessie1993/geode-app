package dev.geode.ui

import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Where Looks puts the visual and its options, and where the one stage surface goes behind them. */
class LooksLayoutTest {
    @Test
    fun anUprightWindowKeepsTheVisualOverItsOptions() {
        assertFalse(sideBySide(390.dp, 844.dp))
        assertFalse(sideBySide(800.dp, 1280.dp))
    }

    @Test
    fun aWindowOnItsSidePutsThemBesideEachOther() {
        assertTrue(sideBySide(844.dp, 390.dp))
        assertTrue(sideBySide(1280.dp, 800.dp))
        // Wider than tall, but too small to hold both.
        assertFalse(sideBySide(400.dp, 300.dp))
    }

    @Test
    fun theOptionsKeepAUsableWidth() {
        assertEquals(340f, panelWidth(700.dp).value, 0.5f)
        assertEquals(480f, panelWidth(1600.dp).value, 0.5f)
        // Never so wide that a small window has no visual left.
        assertEquals(520f * 0.62f, panelWidth(520.dp).value, 0.5f)
    }

    @Test
    fun theBandGrowsWithTheWindowWithinItsLimits() {
        assertEquals(170f, bandHeight(300.dp).value, 0.5f)
        assertEquals(844f * 0.38f, bandHeight(844.dp).value, 0.5f)
        assertEquals(420f, bandHeight(1600.dp).value, 0.5f)
    }

    @Test
    fun aPaneShorterThanTheBandsLeastStillHasRoomForTheOptions() {
        // Picture-in-picture's window, laid out before the options are gone: their height was negative, a crash.
        for (height in listOf(0, 1, 90, 135, 169, 200, 274)) {
            assertTrue("$height dp", bandHeight(height.dp) <= height.dp * 0.62f)
        }
    }

    @Test
    fun theStageKeepsTheWindowsSizeAndCentresOnTheOpenPart() {
        val out = IntArray(4)
        stageRect(IntRect(0, 100, 1080, 700), 1080, 2400, out)
        assertArrayEquals(intArrayOf(0, -800, 1080, 1600), out)
        stageRect(IntRect(0, 0, 1080, 2400), 1080, 2400, out)
        assertArrayEquals(intArrayOf(0, 0, 1080, 2400), out)
    }

    @Test
    fun noOpenPartIsNoStage() {
        val out = IntArray(4) { 7 }
        stageRect(IntRect.Zero, 1080, 2400, out)
        assertArrayEquals(IntArray(4), out)
    }
}
