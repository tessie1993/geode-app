package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class ModMatrixModelTest {
    private val repository = File(System.getProperty(CustomizeMapTable.TEXT_FILE_PROPERTY)!!).parentFile.parentFile.parentFile

    @Test
    fun theLegacyNamesAreNativesFrozenOnes() {
        val table = File(repository, "core/viz/modulation/ModTable.hpp").readText()
        val row = Regex("""\{"(\w+)", "[^"]*", GEODE_MOD_SLOT\((\w+)\)\}""")
        val native = row.findAll(table).associate { it.groupValues[2] to it.groupValues[1] }
        assertEquals(native, LEGACY_TARGET_NAMES)
    }

    @Test
    fun targetsGroupUnderTheirControlsTab() {
        val categoryOf = CustomizeMapTable.sections.flatMap { s -> s.controls.map { it to s.category.title } }.toMap()
        val zoom = ModWord(2, "ZOOM", "Zoom", listOf("Zoom"))
        val hue = ModWord(15, "COLOR_SHIFT", "Colour shift", listOf("Hue shift"))
        val flow = ModWord(85, "knobFlow", "Style · Flow", listOf("Flow"))
        val mix = ModWord(69, "LAYER_MIX", "Layer mix", listOf(""))
        val groups = groupTargets(listOf(zoom, hue, mix, flow), categoryOf, CustomizeCategory.entries.map { it.title }, "Other")
        assertEquals(
            listOf("Colour" to listOf(hue), "Shape" to listOf(flow), "Motion" to listOf(zoom), "Other" to listOf(mix)),
            groups,
        )
    }

    @Test
    fun aSliderIsModulatedByItsFieldsTarget() {
        val targets =
            listOf(
                ModWord(0, "NONE", "None"),
                ModWord(2, "ZOOM", "Zoom"),
                ModWord(90, "motionAmount", "Camera shake"),
            )
        assertEquals(2, targetOfField("zoom", targets))
        assertEquals(90, targetOfField("motionAmount", targets))
        assertNull(targetOfField("camShake", targets))
    }

    @Test
    fun sourceCodesRoundTrip() {
        listOf(ModSourceRef.None, ModSourceRef.Lfo(5), ModSourceRef.Env(3), ModSourceRef.Sound(7)).forEach {
            assertEquals(it, ModSourceRef.of(it.code))
        }
    }

    @Test
    fun theShapeIsReadAndEditedAsNativeDoes() {
        val triangle = listOf(ShapePoint(0f, 0f, 0f), ShapePoint(0.5f, 1f, 0f), ShapePoint(1f, 0f, 0f))
        assertEquals(0.5f, shapeAt(triangle, 0.25f), EPSILON)
        assertTrue(bend(0.5f, 1f) > 0.5f)
        assertTrue(bend(0.5f, -1f) < 0.5f)
        val (more, at) = addPoint(triangle, 0.75f, 0.9f)
        assertEquals(2, at)
        assertEquals(4, more.size)
        // A point stops at its neighbours; an end keeps its x.
        assertEquals(1f, movePoint(more, at, 2f, 0.9f)[at].x, EPSILON)
        assertEquals(0f, movePoint(more, 0, 0.3f, 0.4f)[0].x, EPSILON)
        assertEquals(more, shapePoints(packShape(more)))
    }

    private companion object {
        const val EPSILON = 1e-5f
    }
}
