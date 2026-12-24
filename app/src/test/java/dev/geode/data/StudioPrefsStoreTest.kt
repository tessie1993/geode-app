package dev.geode.data

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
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
}
