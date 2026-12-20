package dev.geode.ui

import dev.geode.data.CustomPalette
import dev.geode.model.SceneParams
import dev.geode.model.TestCatalogue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * #1575: a saved palette's name comes from its file, and a file can come from a backup. The names cross to native
 * one a line and come back one row a line, so a name must never be able to add a line or a field, and a row that
 * does not match the saved list must pick nothing rather than index past it.
 */
class PaletteRowsTest {
    init {
        TestCatalogue.install()
    }

    @Test
    fun `a name with a line break or a field separator stays one line and one field`() {
        val names = listOf("Dusk", "evil\nextra\r\nrows", "a|b", "tab\there")
        val list = rowList(names)
        assertEquals(names.size, list.lines().size)
        assertTrue(list.lines().none { '|' in it })
        assertEquals("Dusk", list.lines().first())
        assertEquals("evil extra  rows", list.lines()[1])
    }

    @Test
    fun `a row naming a saved palette that is not there picks nothing`() {
        val saved = listOf(CustomPalette("dusk"))
        val p = SceneParams.DEFAULT
        assertNull(pickedPalette(p, listOf("o", "0", "1", "Extra"), saved))
        assertNull(pickedPalette(p, listOf("o", "0", "7", "Extra"), emptyList()))
        assertNull(pickedPalette(p, listOf("o", "0", "not a number", "Extra"), saved))
        assertNull(pickedPalette(p, listOf("o"), saved))
        assertNull(pickedPalette(p, listOf("o", "not a palette", "-1", "Built in"), saved))
    }

    @Test
    fun `a swatch that is not colours draws none instead of throwing`() {
        assertEquals(2, swatchColours("ff0000,00ff00").size)
        assertEquals(1, swatchColours("ff0000,rows").size)
        assertTrue(swatchColours("").isEmpty())
    }
}
