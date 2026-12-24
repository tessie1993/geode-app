package dev.geode.data

import android.os.Environment
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * An imported playlist is matched to MediaStore's tracks by their real file names, not only to the files the user
 * added by folder. The match itself is native's (core/tests/library_tracks_test.cpp).
 */
@RunWith(RobolectricTestRunner::class)
class PlaylistCandidatesTest {
    private val shared = Environment.getExternalStorageDirectory().path

    @Test
    fun aDeviceTrackIsMatchedByItsFileName() {
        val uri = "content://media/external/audio/media/7"
        val device =
            DeviceTrack(uri, "Real Title", "Artist", "Album", "$shared/Music/Album", 1_000L, fileName = "07 - song.mp3")

        assertEquals(
            listOf(PlaylistCandidate("07 - song.mp3", "$shared/Music/Album", uri)),
            PlaylistFormats.candidates(emptyList(), listOf(device)),
        )
    }

    @Test
    fun oneFileInBothLibrariesHasOnePathAndTheAppsOwnComesFirst() {
        val documents = "content://com.android.externalstorage.documents/tree/primary%3AMusic/document"
        val own = LibraryTrack(uri = "$documents/primary%3AMusic%2FAlbum%2Fa.mp3", title = "A", fileName = "a.mp3")
        val device = DeviceTrack("content://media/1", "A", "", "", "$shared/Music/Album", 1_000L, fileName = "a.mp3")

        val found = PlaylistFormats.candidates(listOf(own), listOf(device))

        assertEquals(listOf(own.uri, device.uri), found.map { it.uri })
        assertEquals(listOf(device.folder, device.folder), found.map { it.folder })
    }

    @Test
    fun aCardsFolderIsUnderItsVolumeAndOtherProvidersHaveNone() {
        val card = "content://com.android.externalstorage.documents/tree/12AB-34CD%3A/document/12AB-34CD%3Aa.mp3"
        val uris = listOf(card, "content://com.android.providers.downloads.documents/document/msf%3A12", "file:///a.mp3")

        val found = PlaylistFormats.candidates(uris.map { LibraryTrack(uri = it, title = "A", fileName = "a.mp3") }, emptyList())

        assertEquals(listOf("/storage/12AB-34CD", "", ""), found.map { it.folder })
    }
}
