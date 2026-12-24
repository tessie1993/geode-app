package dev.geode.ui

import dev.geode.data.MusicPlaylist
import dev.geode.data.Preset
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** Native answers the search sheet with rows; each has to come back as the item of the list it was encoded from. */
class SearchSheetTest {
    private val device = listOf(device("d0", "Halo"), device("d1", "Hello"))
    private val library = listOf(LibraryTrack(uri = "l0", title = "Help", artist = "Band", genre = "Rock"))
    private val playlists = listOf(MusicPlaylist("Road"), MusicPlaylist("Home"))
    private val looks =
        SearchLooks(
            presets = listOf(preset("julia · Haze"), preset("Night"), preset("Hush")),
            presetNames = listOf("Haze (Julia)", "Night", "Hush"),
            styles = listOf(SearchStyleRow("neon_city", "Neon City", "Neon"), SearchStyleRow("terra_ridge", "Hills", "Terrain")),
        )

    private fun device(
        uri: String,
        title: String,
    ) = DeviceTrack(uri = uri, title = title, artist = "", album = "Album", folder = "/music", durationMs = 1_000L)

    private fun preset(name: String) = Preset(name = name, sceneId = "scene", attack = 0f, decay = 0f)

    @Test
    fun rowsComeBackAsTheItemsTheyWereEncodedFrom() {
        val sheet =
            SearchSheet(device, library, playlists, looks) { cells, preferred, playlistNames, presetNames, styleNames, query ->
                assertEquals(listOf("Help", "Band", "", "Rock", "l0"), cells.takeLast(5).map { it?.decodeToString() })
                assertEquals(listOf(true, true, false), preferred.toList())
                assertEquals(listOf("Road", "Home"), playlistNames.map { it?.decodeToString() })
                assertEquals(listOf("Haze (Julia)", "Night", "Hush"), presetNames.map { it?.decodeToString() })
                assertEquals(listOf("Neon City", "Neon", "Hills", "Terrain"), styleNames.map { it?.decodeToString() })
                assertEquals("h", query.decodeToString())
                intArrayOf(2, 1, 2, 1, 2, 0, 1, 2, 0, 1)
            }

        val hits = sheet.search("h")

        assertEquals("h", hits.query)
        assertEquals(listOf("l0", "d0"), hits.tracks.map { it.uri })
        assertEquals(listOf("Band", "Album"), hits.tracks.map { it.subtitle })
        assertEquals(listOf("Home"), hits.playlists.map { it.name })
        assertEquals(listOf("Hush", "julia · Haze"), hits.presets.map { it.name })
        assertEquals(listOf("terra_ridge"), hits.styles.map { it.id })
    }

    @Test
    fun aBlankQueryFindsNothingAndNeverAsksNative() {
        val sheet =
            SearchSheet(device, library, playlists, looks) { _, _, _, _, _, _ ->
                fail("native was asked for a blank query")
                intArrayOf(0, 0, 0, 0)
            }

        assertTrue(sheet.search("  ").isEmpty)
    }

    @Test
    fun aStyleAloneIsAnAnswer() {
        val sheet = SearchSheet(device, library, playlists, looks) { _, _, _, _, _, _ -> intArrayOf(0, 0, 0, 1, 0) }

        val hits = sheet.search("neon")

        assertEquals(listOf("Neon City"), hits.styles.map { it.label })
        assertFalse(hits.isEmpty)
    }
}
