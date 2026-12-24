package dev.geode.data

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** Which folder each preset is in, read from one listing: a walk of every folder for each preset took N squared. */
class PresetFoldersTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val fileStem = PresetStore.fileStem

    @Before
    fun standInFileNames() {
        PresetStore.fileStem = { it.replace('/', '_') }
    }

    @After
    fun nativeFileNames() {
        PresetStore.fileStem = fileStem
    }

    private fun file(path: String) = File(temp.root, "$path.json")

    @Test
    fun aPresetIsFoundByItsFileName() {
        val files = listOf(file("Plain"), file("Night/A_B"), file("Night/Deep/Slow"))
        val folders = PresetStore.folderByName(temp.root, files, listOf("Plain", "A/B", "Slow", "Gone"))
        assertEquals(mapOf("Plain" to "", "A/B" to "Night", "Slow" to File("Night", "Deep").path, "Gone" to ""), folders)
    }

    @Test
    fun ofTwoFilesWithOneNameTheFirstCounts() {
        val files = listOf(file("Day/Same"), file("Night/Same"))
        assertEquals("Day", PresetStore.folderByName(temp.root, files, listOf("Same", "Same"))["Same"])
    }
}
