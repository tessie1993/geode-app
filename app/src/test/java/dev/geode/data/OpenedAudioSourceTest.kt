package dev.geode.data

import android.content.Context
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class OpenedAudioSourceTest {
    /**
     * #1557: the app's own READ_MEDIA_AUDIO would open this MediaStore row, so holding access proves
     * nothing about the sender. Without the read grant on the intent it is refused before any other
     * check (which is why no native rule is reached here).
     */
    @Test
    fun aUriSentWithoutAReadGrantIsRefused() =
        runBlocking {
            val source = OpenedAudioSource(ApplicationProvider.getApplicationContext<Context>(), Dispatchers.IO)
            val uri = Uri.parse("content://media/external/audio/media/42")
            assertEquals(OpenedAudioSource.Inspection.Refused, source.inspect(uri, readGrantDelivered = false))
        }
}
