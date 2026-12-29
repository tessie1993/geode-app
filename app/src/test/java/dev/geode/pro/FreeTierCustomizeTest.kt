package dev.geode.pro

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Customize's free tier: a group is free when a control in it is. */
class FreeTierCustomizeTest {
    private val free = setOf("@macros", "Palette", "Audio drive", "Speed")

    @Test
    fun `a group with a free control is free`() {
        assertTrue(FreeTier.customizeSectionFree(listOf("Palette", "Brightness"), free))
    }

    @Test
    fun `a group with none is Pro`() {
        assertFalse(FreeTier.customizeSectionFree(listOf("Hue shift", "Contrast"), free))
        assertFalse(FreeTier.customizeSectionFree(emptyList(), free))
    }
}
