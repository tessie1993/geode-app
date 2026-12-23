package dev.geode.ui

import androidx.compose.ui.graphics.Color
import dev.geode.data.AccentChoice
import dev.geode.data.GeneralSettings
import dev.geode.ui.theme.VisualAccent
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Settings › Appearance's own accents: what the user picks is what the theme draws, and only while the accent is theirs. */
class AccentChoiceTest {
    private val visual = Color(0xFF00FF88)
    private val own = AccentChoice.CHOICES.last().argb

    @Test
    fun everyReadyMadeAccentIsDrawnAsItsSwatch() {
        AccentChoice.CHOICES.mapNotNull { it.argb }.forEach { argb ->
            assertEquals(Color(argb), VisualAccent.from(Color(argb)))
        }
    }

    @Test
    fun theVisualWinsWhileTheAccentFollowsIt() {
        assertEquals(visual, accentSourceFor(GeneralSettings(accentColorArgb = own), visual))
    }

    @Test
    fun theUsersColourWinsOnceItDoesNot() {
        val general = GeneralSettings(accentFollowsVisual = false, accentColorArgb = own)
        assertEquals(Color(own!!), accentSourceFor(general, visual))
    }

    @Test
    fun withNoColourPickedTheAccentStaysTheThemesLightBlue() {
        assertNull(accentSourceFor(GeneralSettings(accentFollowsVisual = false), visual))
    }
}
