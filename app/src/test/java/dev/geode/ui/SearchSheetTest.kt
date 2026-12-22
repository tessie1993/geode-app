package dev.geode.ui

import dev.geode.data.MusicPlaylist
import dev.geode.data.Preset
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** Native answers the search sheet with rows; each has to come back as the item of the list it was encoded from. */
class SearchSheetTest {
    private val device = listOf(device("d0", "Halo"), device("d1", "Hello"))
    private val library = listOf(LibraryTrack(uri = "l0", title = "Help", artist = "Band", genre = "Rock"))
    private val playlists = listOf(MusicPlaylist("Road"), MusicPlaylist("Home"))
    private val presets = listOf(preset("Haze"), preset("Night"), preset("Hush"))

    private fun device(
        uri: String,
        title: String,
    ) = DeviceTrack(uri = uri, title = title, artist = "", album = "Album", folder = "/music", durationMs = 1_000L)

    private fun preset(name: String) = Preset(name = name, sceneId = "scene", attack = 0f, decay = 0f)

    @Test
    fun rowsComeBackAsTheItemsTheyWereEncodedFrom() {
        val sheet =
            SearchSheet(device, library, playlists, presets) { cells, preferred, playlistNames, presetNames, query ->
                assertEquals(listOf("Help", "Band", "", "Rock", "l0"), cells.takeLast(5).map { it?.decodeToString() })
                assertEquals(listOf(true, true, false), preferred.toList())
                assertEquals(listOf("Road", "Home"), playlistNames.map { it?.decodeToString() })
                assertEquals(3, presetNames.size)
                assertEquals("h", query.decodeToString())
                intArrayOf(2, 1, 2, 2, 0, 1, 2, 0)
            }

        val hits = sheet.search("h")

        assertEquals("h", hits.query)
        assertEquals(listOf("l0", "d0"), hits.tracks.map { it.uri })
        assertEquals(listOf("Band", "Album"), hits.tracks.map { it.subtitle })
        assertEquals(listOf("Home"), hits.playlists.map { it.name })
        assertEquals(listOf("Hush", "Haze"), hits.presets.map { it.name })
    }

    @Test
    fun aBlankQueryFindsNothingAndNeverAsksNative() {
        val sheet =
            SearchSheet(device, library, playlists, presets) { _, _, _, _, _ ->
                fail("native was asked for a blank query")
                intArrayOf(0, 0, 0)
            }

        assertTrue(sheet.search("  ").isEmpty)
    }
}
