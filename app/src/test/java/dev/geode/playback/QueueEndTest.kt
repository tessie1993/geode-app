package dev.geode.playback

import android.content.Context
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.test.core.app.ApplicationProvider
import dev.geode.data.MusicPlaylist
import dev.geode.data.MusicPlaylistStore
import dev.geode.data.QueueEndAction
import dev.geode.geodeContainer
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import java.lang.reflect.Proxy

/** Play similar picks its songs off the main thread; a pause made meanwhile must hold. */
@RunWith(RobolectricTestRunner::class)
class QueueEndTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()

    private val last = "content://media/external/audio/media/1"

    private val tree =
        LibraryTree(context) {
            listOf(
                LibraryTree.Row(last, "One", "Artist", "Album"),
                LibraryTree.Row("content://media/external/audio/media/2", "Two", "Artist", "Album"),
            )
        }

    private var played = false

    private val playlistRules = MusicPlaylistStore.rules

    // Play similar reads the playlists, whose rules are native's.
    @Before
    fun noPlaylists() {
        MusicPlaylistStore.rules = NoPlaylists
    }

    @After
    fun putTheRulesBack() {
        MusicPlaylistStore.rules = playlistRules
    }

    private object NoPlaylists : MusicPlaylistStore.Rules {
        override fun list(texts: List<String>): List<MusicPlaylist> = emptyList()

        override fun apply(
            edit: MusicPlaylistStore.Edit,
            texts: List<String>,
            named: String?,
        ): MusicPlaylistStore.Outcome? = null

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

    private fun endTheQueue(playWhenReady: Boolean) {
        val player =
            Proxy.newProxyInstance(Player::class.java.classLoader, arrayOf(Player::class.java)) { _, method, _ ->
                when (method.name) {
                    "getRepeatMode" -> Player.REPEAT_MODE_OFF
                    "getPlaybackState" -> Player.STATE_ENDED
                    "getPlayWhenReady" -> playWhenReady
                    "getCurrentMediaItem", "getMediaItemAt" -> MediaItem.fromUri(last)
                    "getMediaItemCount" -> 1
                    "play" -> {
                        played = true
                        null
                    }
                    else -> null
                }
            } as Player
        val job = Job()
        QueueEnd(context, player, tree, CoroutineScope(job + Dispatchers.Unconfined))
            .onPlaybackStateChanged(Player.STATE_ENDED)
        runBlocking { job.children.toList().joinAll() }
    }

    private fun playSimilarAtQueueEnd() {
        val container = context.geodeContainer
        container.appScope.launch { container.behaviour.update { it.copy(queueEnd = QueueEndAction.SIMILAR) } }
        val deadline = System.currentTimeMillis() + 5_000
        while (container.behaviour.value.value.queueEnd != QueueEndAction.SIMILAR && System.currentTimeMillis() < deadline) {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
    }

    @Test
    fun aPausedPlayerIsNotStartedAgain() {
        playSimilarAtQueueEnd()
        endTheQueue(playWhenReady = false)
        assertFalse(played)
    }

    @Test
    fun aPlayingPlayerGoesOnWithSimilarSongs() {
        playSimilarAtQueueEnd()
        endTheQueue(playWhenReady = true)
        assertTrue(played)
    }
}
