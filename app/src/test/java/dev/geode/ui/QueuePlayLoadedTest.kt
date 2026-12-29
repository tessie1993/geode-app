package dev.geode.ui

import android.app.Application
import android.net.Uri
import androidx.media3.common.Player
import androidx.test.core.app.ApplicationProvider
import dev.geode.data.MediaStoreSource
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import dev.geode.model.QueueTrack
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.lang.reflect.Proxy

/** A smart playlist resolves in the background; it must not replace music picked while it did. */
@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
class QueuePlayLoadedTest {
    private val started = mutableListOf<String>()

    private val fakePlayer =
        Proxy.newProxyInstance(Player::class.java.classLoader, arrayOf(Player::class.java)) { _, _, _ -> null } as Player

    private var onDevice = emptyList<DeviceTrack>()

    private val host =
        object : QueueController.Host {
            override val player: Player get() = fakePlayer
            override val libraryTracks: List<LibraryTrack> = emptyList()
            override val deviceTracks: List<DeviceTrack> get() = onDevice

            override fun onQueueStarted(startUri: Uri) {
                started += startUri.toString()
            }

            override fun skipFaded(action: () -> Unit) = action()

            override fun refreshUi() = Unit
        }

    private val app: Application = ApplicationProvider.getApplicationContext()
    private val queue = QueueController(app, MediaStoreSource(app, Dispatchers.Unconfined), host)

    private val smart = listOf(QueueTrack("content://smart/1", "One"), QueueTrack("content://smart/2", "Two"))
    private val picked = QueueTrack("content://picked/1", "Picked")

    @After
    fun release() = queue.release()

    @Test
    fun `the loaded tracks play from the first`() =
        runTest {
            queue.playLoaded { smart }
            assertEquals(listOf("content://smart/1"), started)
        }

    @Test
    fun `music picked while the tracks load keeps playing`() =
        runTest {
            val tracks = CompletableDeferred<List<QueueTrack>>()
            launch { queue.playLoaded { tracks.await() } }
            runCurrent()

            queue.playFrom(listOf(picked), picked.uri)
            tracks.complete(smart)
            runCurrent()

            assertEquals(listOf(picked.uri), started)
        }

    /** Play next used to show the last part of the song's address, then its file name. */
    @Test
    fun `a song only the phone lists goes in the queue by its own name`() {
        val uri = "content://media/external/audio/media/21"
        onDevice = listOf(DeviceTrack(uri, "Night Drive", "Ana", "Roads", "Music", 1_000L, fileName = "03 nd_final.mp3"))
        val item = queue.mediaItemFor(Uri.parse(uri))
        assertEquals("Night Drive", item.mediaMetadata.title)
        assertEquals("Ana", item.mediaMetadata.artist)
    }
}
