package dev.geode.data

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class StudioPrefsStoreTest {
    private val prefs =
        ApplicationProvider
            .getApplicationContext<Context>()
            .getSharedPreferences("studio-prefs-test", Context.MODE_PRIVATE)

    @Test
    fun aFreshInstallHasNoTabAndListsEveryRender() {
        val store = StudioPrefsStore(prefs)
        assertNull(store.lastTab())
        assertEquals(RenderListing.ALWAYS, store.renderListing())
    }

    @Test
    fun theLastTabRoundTripsAndPersistsUnderItsKey() {
        StudioPrefsStore(prefs).saveLastTab("MY_VIDEOS")
        assertEquals("MY_VIDEOS", StudioPrefsStore(prefs).lastTab())
        assertEquals("MY_VIDEOS", prefs.getString("studio_last_tab", null))
    }

    @Test
    fun everyChoiceRoundTripsAndReplacesTheOneBefore() {
        for (choice in RenderListing.entries + RenderListing.entries.reversed()) {
            StudioPrefsStore(prefs).saveRenderListing(choice)
            assertEquals(choice, StudioPrefsStore(prefs).renderListing())
        }
    }

    @Test
    fun anAnswerFromWhenRenderAlwaysAskedStillStands() {
        prefs.edit().putBoolean("studio_keep_as_project", false).commit()
        assertEquals(RenderListing.NEVER, StudioPrefsStore(prefs).renderListing())
        prefs.edit().putBoolean("studio_keep_as_project", true).commit()
        assertEquals(RenderListing.ALWAYS, StudioPrefsStore(prefs).renderListing())
    }

    @Test
    fun aVideoHasNoLyricsUntilAskedAndTheChoiceIsKept() {
        assertFalse(StudioPrefsStore(prefs).renderLyrics())
        StudioPrefsStore(prefs).saveRenderLyrics(true)
        assertTrue(StudioPrefsStore(prefs).renderLyrics())
        assertTrue(prefs.getBoolean("studio_render_lyrics", false))
        StudioPrefsStore(prefs).saveRenderLyrics(false)
        assertFalse(StudioPrefsStore(prefs).renderLyrics())
    }

    @Test
    fun theLivePictureHasItsOwnSwitchOffByDefault() {
        assertFalse(VisualsSettingsCodec.read(prefs).lyrics)
        prefs.edit().also { VisualsSettingsCodec.write(it, VisualsSettings(lyrics = true)) }.commit()
        assertTrue(VisualsSettingsCodec.read(prefs).lyrics)
        assertTrue(prefs.getBoolean(VisualsSettingsCodec.KEY_LYRICS, false))
        assertFalse(StudioPrefsStore(prefs).renderLyrics())
    }
}
