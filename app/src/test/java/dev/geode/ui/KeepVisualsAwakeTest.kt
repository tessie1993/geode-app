package dev.geode.ui

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Visuals holds the screen awake only while its setting is on and there is something to watch. */
class KeepVisualsAwakeTest {
    @Test
    fun aSilentPausedVisualLetsTheScreenTimeOut() {
        assertFalse(keepsVisualsAwake(enabled = true, soundPlaying = false, recording = false))
    }

    @Test
    fun soundOrARecordingHoldsTheScreen() {
        assertTrue(keepsVisualsAwake(enabled = true, soundPlaying = true, recording = false))
        assertTrue(keepsVisualsAwake(enabled = true, soundPlaying = false, recording = true))
    }

    @Test
    fun theSettingOffNeverHoldsIt() {
        assertFalse(keepsVisualsAwake(enabled = false, soundPlaying = true, recording = true))
    }
}
