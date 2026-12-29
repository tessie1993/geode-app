package dev.geode.data

import android.content.ContextWrapper
import dev.geode.export.StudioClips
import dev.geode.model.ImportLimits
import dev.geode.model.LibraryTrack
import dev.geode.model.TestCatalogue
import dev.geode.util.LocalMedia
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile

/**
 * The project and preset folders are what a backup restores into, so a file in them is whatever an archive held.
 * Each is held to a size before it is read whole, and to what it may list before anything is made of it.
 */
class RestoredFileLimitsTest {
    init {
        TestCatalogue.install()
    }

    @get:Rule
    val tmp = TemporaryFolder()

    private fun sparse(
        name: String,
        bytes: Long,
    ): File = File(tmp.root, name).also { file -> RandomAccessFile(file, "rw").use { it.setLength(bytes) } }

    private fun renders(count: Int) = List(count) { """{"uri":"content://media/external/video/media/$it"}""" }.joinToString(",", "[", "]")

    /** #1538 */
    @Test
    fun `a project file past the size cap is refused before it is read`() {
        val file = sparse("project.json", EditorProjectJson.MAX_FILE_BYTES + 1)
        assertThrows(IllegalArgumentException::class.java) { EditorProjectJson.readText(file) }
        assertThrows(IllegalArgumentException::class.java) { EditorProjectJson.renderUris(file) }
    }

    @Test
    fun `an oversized project is quarantined and left out of the list`() {
        val projects = File(tmp.root, EditorProjectStore.PROJECTS_DIR)
        val folder = File(projects, "p1").apply { mkdirs() }
        RandomAccessFile(File(folder, EditorProjectStore.PROJECT_FILE), "rw").use { it.setLength(EditorProjectJson.MAX_FILE_BYTES + 1) }

        assertTrue(EditorProjectStore(projects, File(tmp.root, EditorProjectStore.TEMPLATES_DIR)).list().isEmpty())
        assertFalse(File(folder, EditorProjectStore.PROJECT_FILE).exists())
        assertTrue(File(folder, EditorProjectStore.PROJECT_FILE + AtomicWrite.CORRUPT_SUFFIX).exists())
    }

    @Test
    fun `a project's id, name and render list are bounded before a project is made of them`() {
        val longName = """{"id":"p1","name":"${"n".repeat(EditorProjectJson.MAX_NAME_CHARS + 1)}"}"""
        assertThrows(IllegalArgumentException::class.java) { EditorProjectJson.projectFromJson(longName) }
        assertThrows(IllegalArgumentException::class.java) { EditorProjectJson.templateFromJson(longName) }
        val longId = """{"id":"${"i".repeat(EditorProjectJson.MAX_NAME_CHARS + 1)}"}"""
        assertThrows(IllegalArgumentException::class.java) { EditorProjectJson.projectFromJson(longId) }

        val many = File(tmp.root, "many.json").apply { writeText("""{"renders":${renders(EditorProjectJson.MAX_RENDERS + 1)}}""") }
        assertThrows(IllegalArgumentException::class.java) { EditorProjectJson.renderUris(many) }
        val some = File(tmp.root, "some.json").apply { writeText("""{"renders":${renders(2)}}""") }
        assertEquals(2, EditorProjectJson.renderUris(some).size)
    }

    private val app =
        object : ContextWrapper(null) {
            override fun getFilesDir(): File = tmp.root
        }

    @Test
    fun `a file of the app's own past its cap is refused before it is read`() {
        StoreFile.entries.forEach { kind ->
            assertThrows(IOException::class.java) { kind.text(sparse(kind.name, kind.bytes + 1)) }
        }
        val fits = File(tmp.root, "fits.json").apply { writeText("{}") }
        assertEquals("{}", StoreFile.PALETTE.text(fits))
    }

    @Test
    fun `an oversized library is set aside and never handed to native`() {
        val file = sparse("library.json", StoreFile.TRACKS.bytes + 1)
        val read = mutableListOf<String>()
        TrackLibrary.rules =
            object : TrackLibrary.Rules {
                private fun edit(text: String) = TrackLibrary.Edit(false, false, "", emptyList()).also { read += text }

                override fun read(text: String) = edit(text)

                override fun add(
                    text: String,
                    tracks: List<LibraryTrack>,
                ) = edit(text)

                override fun saveInfo(
                    text: String,
                    track: LibraryTrack,
                ) = edit(text)

                override fun applyFresh(
                    text: String,
                    fresh: List<TrackLibrary.Fresh>,
                ) = edit(text)

                override fun removeUnderTree(
                    text: String,
                    treeUri: String,
                ) = edit(text)
            }
        TrackLibrary(app).list()
        assertEquals(listOf(""), read)
        assertFalse(file.exists())
        assertEquals(StoreFile.TRACKS.bytes + 1, File(tmp.root, "library.json.corrupt").length())
    }

    @Test
    fun `media from anywhere but this device is not opened`() {
        listOf(null, "content", "file", "android.resource").forEach { assertTrue("$it", LocalMedia.isLocal(it)) }
        listOf("http", "https", "HTTP", "rtsp", "udp", "rtmp", "data", "").forEach { assertFalse(it, LocalMedia.isLocal(it)) }
    }

    private fun preset(shader: String?) = Preset("Restored", "style", attack = 0.5f, decay = 0.1f, customShader = shader)

    /** #1565 */
    @Test
    fun `a restored preset file past the size cap is refused before it is read`() {
        val file = sparse("big.json", ReadCap.PRESET.bytes + 1)
        var parsed = false
        assertThrows(IllegalArgumentException::class.java) {
            PresetStore.readFile(file) {
                parsed = true
                preset(null)
            }
        }
        assertFalse(parsed)
    }

    @Test
    fun `a restored preset is held to the shader cap an imported one is`() {
        val file = File(tmp.root, "look.json").apply { writeText("{}") }
        val atCap = "x".repeat(ImportLimits.MAX_SHADER_CHARS)
        assertEquals(atCap, PresetStore.readFile(file) { preset(atCap) }.customShader)
        assertThrows(IllegalArgumentException::class.java) { PresetStore.readFile(file) { preset(atCap + "x") } }
    }

    /** #1548: the seed of the app's own renders reads what the projects list without trusting their shape. */
    @Test
    fun `the listed renders are read from every readable project and no other`() {
        val projects = File(tmp.root, EditorProjectStore.PROJECTS_DIR)
        File(projects, "a").mkdirs()
        File(projects, "a/project.json").writeText("""{"renders":[{"uri":"content://one"},{"uri":"content://two\ncontent://three"}]}""")
        File(projects, "b").mkdirs()
        File(projects, "b/project.json").writeText("not json")
        File(projects, "c").mkdirs()
        assertEquals(setOf("content://one"), StudioClips.listed(projects))
    }
}
