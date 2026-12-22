package dev.geode.data

import dev.geode.model.LibraryTrack
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

/** The library's tracks by uri follow the tracks, and nothing else in the library. */
@OptIn(ExperimentalCoroutinesApi::class)
class TrackOverridesTest {
    private val song = LibraryTrack(uri = "a", title = "A")

    @Test
    fun aPlaylistEditDoesNotRebuildTheMap() =
        runTest {
            val library = MutableStateFlow(LibraryState(tracks = listOf(song)))
            val built = mutableListOf<Map<String, LibraryTrack>>()
            backgroundScope.launch { library.trackOverrides(StandardTestDispatcher(testScheduler)).collect { built += it } }
            runCurrent()
            assertEquals(listOf(mapOf("a" to song)), built)

            library.value = library.value.copy(playlists = listOf(MusicPlaylist("Road")))
            runCurrent()
            assertEquals(1, built.size)

            val renamed = song.copy(title = "B")
            library.value = library.value.copy(tracks = listOf(renamed))
            runCurrent()
            assertEquals(mapOf("a" to renamed), built.last())
            assertEquals(2, built.size)
        }
}
