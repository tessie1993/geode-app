package dev.geode.ui

import android.net.Uri
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import dev.geode.RingLog
import dev.geode.data.FavouritesRepository
import dev.geode.data.HistoryStore
import dev.geode.data.SessionRepository
import dev.geode.model.QueueTrack
import dev.geode.playback.ListenTime
import dev.geode.playback.ResumeSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * The UI's side of listening: favourites, and restoring the last queue when the app opens.
 * The plays themselves and the resumption queue are written by [dev.geode.playback.PlayRecorder], and listen
 * time by [ListenTime], on the playback session, which outlives this one (#371); here they are only read.
 */
internal class ListeningTracker(
    private val historyStore: HistoryStore,
    private val listenTime: ListenTime,
    private val favouritesRepository: FavouritesRepository,
    private val sessionRepository: SessionRepository,
    private val storeScope: CoroutineScope,
    private val host: Host,
) {
    interface Host {
        val player: Player

        fun mediaItemFor(uri: Uri): MediaItem

        fun mediaItemFor(track: QueueTrack): MediaItem
    }

    private val _historyTick = MutableStateFlow(0)

    /** Bumps on every recorded play and favourite toggle, so history screens re-read. */
    val historyTick: StateFlow<Int> = _historyTick

    /** The playback session recorded a play ([dev.geode.playback.PlaybackSession.playsRecorded]). */
    fun onPlayRecorded() = _historyTick.update { it + 1 }

    val favourites: StateFlow<Set<String>> = favouritesRepository.favourites

    fun recentlyPlayed() = historyStore.recentlyPlayed()

    fun recentlyPlayed(limit: Int) = historyStore.recentlyPlayed(limit)

    /** The play history's state, opaque here: native reads the play counts from it. */
    fun historyText(): String = historyStore.text()

    fun toggleFavourite(uri: String) {
        storeScope.launch {
            favouritesRepository.toggle(uri)
            _historyTick.update { it + 1 }
        }
    }

    fun flushListenTime() = listenTime.flush()

    fun awaitHistoryWrites(timeoutMs: Long) = historyStore.awaitWrites(timeoutMs)

    /** Restores the saved queue at its track and position, or nothing (#877); same rule as the service. */
    suspend fun prepareLastPlayed(): Uri? {
        val source = ResumeSource.of(sessionRepository.load())
        if (source !is ResumeSource.Queue) {
            RingLog.note("ListeningTracker.resume", "no saved session, resuming nothing")
            return null
        }
        val saved = source.saved
        val player = host.player
        return runCatching {
            player.setMediaItems(
                saved.tracks.map { host.mediaItemFor(QueueTrack(it.uri, it.title, it.artist)) },
                saved.index,
                saved.positionMs,
            )
            player.prepare()
            Uri.parse(saved.tracks[saved.index].uri)
        }.onFailure { RingLog.note("ListeningTracker.resume", "restoring the saved queue failed", it) }
            .getOrNull()
    }
}
