package dev.geode.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The "On a moment" picker ([MomentTriggerRow]) against native's catalog rows (core/tests/mod_catalog_music.txt, which
 * core/tests/mod_document_test proves equal to what C++ emits): the picker sends back the ordinal of the row it lists,
 * which is the wire value of native's `Moment` a saved wave or envelope keeps.
 */
class ModTriggerRowsTest {
    @Test
    fun theMomentsAreNativesInWireOrder() {
        val rows = ModCatalog.words("moment")
        assertEquals((0 until MOMENTS).toList(), rows.map { it.ordinal })
        assertEquals(
            listOf("KICK", "SNARE", "HAT", "BASS", "DROP", "BUILD_UP", "CHORD_CHANGE", "NEW_SECTION", "NOTE", "LOUDNESS"),
            rows.map { it.name },
        )
        rows.forEach { assertTrue(it.toString(), it.label.isNotBlank()) }
    }

    private companion object {
        const val MOMENTS = 10
    }
}
