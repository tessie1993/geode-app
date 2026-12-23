package dev.geode.playback

import androidx.media3.common.Player
import dev.geode.data.BehaviourPrefs
import dev.geode.data.PlayerPrefs
import dev.geode.data.prefs.SettingsRepository
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import java.lang.reflect.Proxy

/** Shuffle and repeat changed on the player, as the notification changes them with no UI alive, are saved. */
@OptIn(ExperimentalCoroutinesApi::class)
class ShuffleRepeatMemoryTest {
    private class MemoryRepository<T>(
        start: T,
    ) : SettingsRepository<T> {
        override val value = MutableStateFlow(start)

        override suspend fun loaded(): T = value.value

        override fun current(): T = value.value

        override suspend fun update(transform: (T) -> T) {
            value.value = transform(value.value)
        }
    }

    private var shuffle = false
    private var repeatMode = Player.REPEAT_MODE_OFF

    private val player =
        Proxy.newProxyInstance(Player::class.java.classLoader, arrayOf(Player::class.java)) { _, method, _ ->
            when (method.name) {
                "getShuffleModeEnabled" -> shuffle
                "getRepeatMode" -> repeatMode
                else -> error("unexpected ${method.name}")
            }
        } as Player

    private val saved = MemoryRepository(PlayerPrefs(speed = 1.5f))

    private fun TestScope.memory(remember: MemoryRepository<BehaviourPrefs>) =
        ShuffleRepeatMemory(player, remember, saved, this).also {
            it.follow(backgroundScope)
            runCurrent()
        }

    @Test
    fun `a change on the player is saved and leaves the other options alone`() =
        runTest {
            val memory = memory(MemoryRepository(BehaviourPrefs(rememberShuffleRepeat = true)))
            shuffle = true
            memory.onShuffleModeEnabledChanged(true)
            repeatMode = Player.REPEAT_MODE_ONE
            memory.onRepeatModeChanged(Player.REPEAT_MODE_ONE)
            runCurrent()
            assertEquals(PlayerPrefs(shuffle = true, repeatMode = Player.REPEAT_MODE_ONE, speed = 1.5f), saved.value.value)
        }

    @Test
    fun `nothing is saved with the option off, and switching it on saves what is set now`() =
        runTest {
            val behaviour = MemoryRepository(BehaviourPrefs(rememberShuffleRepeat = false))
            val memory = memory(behaviour)
            shuffle = true
            memory.onShuffleModeEnabledChanged(true)
            runCurrent()
            assertEquals(PlayerPrefs(speed = 1.5f), saved.value.value)

            behaviour.update { it.copy(rememberShuffleRepeat = true) }
            runCurrent()
            assertEquals(PlayerPrefs(shuffle = true, speed = 1.5f), saved.value.value)
        }
}
