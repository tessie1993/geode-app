package dev.geode.model

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Settings › Watermark & buttons › Library's stored choices: a missing or renamed value reads as the
 * default, never as some other page or tap.
 */
class LibraryChoicesTest {
    @Test
    fun anUnknownNameIsTheDefault() {
        assertEquals(LibraryStartTab.HOME, LibraryStartTab.fromName(null))
        assertEquals(LibraryStartTab.HOME, LibraryStartTab.fromName("DUPLICATES"))
        assertEquals(TrackTap.PLAY_LIST, TrackTap.fromName(null))
        assertEquals(TrackTap.PLAY_LIST, TrackTap.fromName("SHUFFLE"))
    }

    @Test
    fun everyChoiceReadsBackByItsName() {
        LibraryStartTab.entries.forEach { assertEquals(it, LibraryStartTab.fromName(it.name)) }
        TrackTap.entries.forEach { assertEquals(it, TrackTap.fromName(it.name)) }
    }
}
