package dev.geode.data

import dev.geode.model.LibraryTrack
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

/** A file with no better title than the id it is listed under is read again once, not each time the app opens. */
class SettledTitlesTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private val file by lazy { File(tmp.root, "settled.txt") }

    private val untagged = LibraryTrack(uri = "content://1", title = "0001")
    private val tagged = LibraryTrack(uri = "content://2", title = "0002")
    private val unread = LibraryTrack(uri = "content://3", title = "0003")

    @Test
    fun onlyAFileReadForTheSameTitleIsSettled() {
        val numeric = listOf(untagged, tagged, unread)
        assertEquals(numeric, SettledTitles(file).unsettled(numeric))

        val after = listOf(untagged, tagged.copy(title = "A song"), unread)
        SettledTitles(file).settle(numeric, listOf(untagged.uri, tagged.uri), after)

        assertEquals(listOf(tagged, unread), SettledTitles(file).unsettled(numeric))
    }

    @Test
    fun aTrackNoLongerHeldIsDropped() {
        SettledTitles(file).settle(listOf(untagged), listOf(untagged.uri), listOf(untagged))
        SettledTitles(file).settle(listOf(unread), listOf(unread.uri), listOf(unread))

        assertEquals(unread.uri, file.readText())
    }
}
