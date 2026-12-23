package dev.geode.data

import android.app.Application
import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.geode.data.MusicPlaylistStore.Edit
import dev.geode.model.LibraryTrack
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * The library's first load puts everything it read on the screen, whatever was published while the main thread was
 * busy with the first frames: a playlist edit in that time once made it drop the saved tracks.
 */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class MusicLibraryFirstLoadTest {
    private val application = ApplicationProvider.getApplicationContext<Application>()
    private val prefs = application.getSharedPreferences("first-load-test", Context.MODE_PRIVATE)

    private val saved = LibraryTrack(uri = "content://a", title = "A")
    private val road = MusicPlaylist("Road", listOf("content://a"))

    private val trackRules = TrackLibrary.rules
    private val playlistRules = MusicPlaylistStore.rules
    private val readSmart = SmartPlaylistStore.readList

    init {
        PresetStore.fileStem = { it }
        TrackLibrary.rules = SavedTracks(listOf(saved))
        MusicPlaylistStore.rules = SavedPlaylists(listOf(road))
        SmartPlaylistStore.readList = { null }
    }

    @After
    fun putTheRulesBack() {
        TrackLibrary.rules = trackRules
        MusicPlaylistStore.rules = playlistRules
        SmartPlaylistStore.readList = readSmart
    }

    @Test
    fun anEditRightBehindTheFirstLoadKeepsTheSavedTracks() =
        runTest {
            val library = MusicLibraryRepository(application, prefs, backgroundScope, StandardTestDispatcher(testScheduler))

            library.refresh()
            library.addTrackToPlaylist("Road", "content://b")
            // Both have run on the edits' lane before the main thread, still busy, gets to anything.
            runCurrent()
            shadowOf(Looper.getMainLooper()).idle()
            runCurrent()

            assertEquals(listOf(saved), library.library.value.tracks)
            assertEquals(listOf(road), library.library.value.playlists)
        }

    @Test
    fun anEditAheadOfTheFirstLoadKeepsTheSavedTracks() =
        runTest {
            val library = MusicLibraryRepository(application, prefs, backgroundScope, StandardTestDispatcher(testScheduler))

            library.addTrackToPlaylist("Road", "content://b")
            library.refresh()
            runCurrent()
            shadowOf(Looper.getMainLooper()).idle()
            runCurrent()

            assertEquals(listOf(saved), library.library.value.tracks)
            assertEquals(listOf(road), library.library.value.playlists)
        }

    private class SavedTracks(
        tracks: List<LibraryTrack>,
    ) : TrackLibrary.Rules {
        private val edit = TrackLibrary.Edit(changed = false, corruptInput = false, json = "", tracks = tracks)

        override fun read(text: String) = edit

        override fun add(
            text: String,
            tracks: List<LibraryTrack>,
        ) = edit

        override fun saveInfo(
            text: String,
            track: LibraryTrack,
        ) = edit

        override fun applyFresh(
            text: String,
            fresh: List<TrackLibrary.Fresh>,
        ) = edit

        override fun removeUnderTree(
            text: String,
            treeUri: String,
        ) = edit
    }

    private class SavedPlaylists(
        private val playlists: List<MusicPlaylist>,
    ) : MusicPlaylistStore.Rules {
        override fun list(texts: List<String>) = playlists

        override fun apply(
            edit: Edit,
            texts: List<String>,
            named: String?,
        ) = MusicPlaylistStore.Outcome(write = false, ok = true, name = edit.name, deleteName = "", json = "")

        override fun migration(
            fileNames: List<String>,
            texts: List<String>,
        ): List<Pair<String, String>> = emptyList()

        override fun importBase(
            parsedName: String,
            fileName: String,
            untitled: String,
        ) = parsedName
    }
}
