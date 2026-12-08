package dev.geode.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** What a look from a link or a file may hold: the caps are the shell's, taken before it is parsed or shown. */
class ImportLimitsTest {
    @Test
    fun `a shader past the cap is refused and one at it is taken`() {
        assertTrue(ImportLimits.acceptsShader(null))
        assertTrue(ImportLimits.acceptsShader("x".repeat(ImportLimits.MAX_SHADER_CHARS)))
        assertFalse(ImportLimits.acceptsShader("x".repeat(ImportLimits.MAX_SHADER_CHARS + 1)))
    }

    @Test
    fun `every built-in shader fits the cap twice over`() {
        val dir = listOf(File("src/main/assets/shaders"), File("app/src/main/assets/shaders")).first { it.isDirectory }
        // Shader source files only; the folder also holds binary textures (world_shapes.bin, ...) that are
        // not shader source and have no business against a source-size cap.
        val sources = dir.listFiles().orEmpty().filter { it.isFile && it.name.endsWith(".glsl") }
        val largest = sources.maxOfOrNull { it.length() } ?: 0L
        assertTrue("largest built-in is $largest bytes", largest * 2 <= ImportLimits.MAX_SHADER_CHARS)
    }

    @Test
    fun `a name is trimmed and held to the cap`() {
        assertEquals("Kyanite", ImportLimits.boundedName("  Kyanite \n"))
        assertEquals(ImportLimits.MAX_NAME_CHARS, ImportLimits.boundedName("n".repeat(1_000_000)).length)
    }

    @Test
    fun `a name is never cut through a surrogate pair`() {
        val name = "n".repeat(ImportLimits.MAX_NAME_CHARS - 1) + "🎵"
        val bounded = ImportLimits.boundedName(name)
        assertEquals(ImportLimits.MAX_NAME_CHARS - 1, bounded.length)
        assertFalse(bounded.last().isHighSurrogate())
    }

    @Test
    fun `a link payload that unpacks past the cap is refused`() {
        val packed = LinkPacking.pack("x".repeat(ImportLimits.MAX_LINK_BODY_BYTES + 1))
        assertNull(LinkPacking.unpack(packed, ImportLimits.MAX_LINK_BODY_BYTES))
        assertNotNull(LinkPacking.unpack(LinkPacking.pack("x".repeat(1024)), ImportLimits.MAX_LINK_BODY_BYTES))
    }
}
