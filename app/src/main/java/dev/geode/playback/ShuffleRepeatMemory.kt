package dev.geode.playback

import androidx.media3.common.Player
import dev.geode.data.BehaviourRepository
import dev.geode.data.PlayerPrefsRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * Settings › Playback › Remember shuffle and repeat: saves the two as they change on the player, whoever
 * changed them: the app, the notification, Android Auto or a headset. [PlaybackSession] owns it, so they
 * are kept with the app closed too, and puts them back once, when it builds the player. With the option
 * off nothing is saved.
 */
internal class ShuffleRepeatMemory(
    private val player: Player,
    private val behaviour: BehaviourRepository,
    private val prefs: PlayerPrefsRepository,
    /** Outlives the session: a change just before it is released is still written. */
    private val writes: CoroutineScope,
) : Player.Listener {
    /** The option switched on while the app runs keeps what is set now, not what was saved before it went off. */
    fun follow(scope: CoroutineScope) {
        scope.launch {
            behaviour.loaded()
            behaviour.value
                .map { it.rememberShuffleRepeat }
                .distinctUntilChanged()
                .drop(1)
                .filter { it }
                .collect { save() }
        }
    }

    override fun onShuffleModeEnabledChanged(shuffleModeEnabled: Boolean) = save()

    override fun onRepeatModeChanged(repeatMode: Int) = save()

    private fun save() {
        if (!behaviour.current().rememberShuffleRepeat) return
        val shuffle = player.shuffleModeEnabled
        val repeatMode = player.repeatMode
        writes.launch { prefs.update { it.copy(shuffle = shuffle, repeatMode = repeatMode) } }
    }
}
