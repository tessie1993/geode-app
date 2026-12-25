package dev.geode.ui

import androidx.media3.common.Player
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.StandardTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Test
import java.lang.reflect.Proxy

/** A session torn down mid fade-out must not leave the service's player running in silence. */
class PlaybackFadesReleaseTest {
    private val calls = mutableListOf<String>()

    private val player =
        Proxy.newProxyInstance(Player::class.java.classLoader, arrayOf(Player::class.java)) { _, method, _ ->
            when (method.name) {
                "isPlaying", "getPlayWhenReady" -> true
                "getPlaybackState" -> Player.STATE_READY
                "getPlaybackSuppressionReason" -> Player.PLAYBACK_SUPPRESSION_REASON_NONE
                "isCommandAvailable" -> true
                "pause" -> calls.add("pause").let { }
                else -> null
            }
        } as Player

    private val host =
        object : PlaybackFades.Host {
            override val player: Player get() = this@PlaybackFadesReleaseTest.player
            override val fadeMs = 200

            override fun rampTo(
                audible: Boolean,
                ms: Int,
            ) {
                calls += "ramp($audible,$ms)"
            }
        }

    @Test
    fun `release finishes a pending pause and restores the level`() {
        // Never advanced: the fade's own timer does not fire, as when the scope is about to be cancelled.
        val scope = CoroutineScope(Job() + StandardTestDispatcher())
        val fades = PlaybackFades(scope, host)

        fades.togglePlayPauseFaded()
        assertEquals(listOf("ramp(false,200)"), calls)

        fades.release()
        scope.cancel()
        assertEquals(listOf("ramp(false,200)", "pause", "ramp(true,0)"), calls)
    }

    @Test
    fun `a second skip during the fade-out does not replace the first`() {
        val scope = CoroutineScope(Job() + StandardTestDispatcher())
        val fades = PlaybackFades(scope, host)

        fades.skipFaded { calls += "first" }
        fades.skipFaded { calls += "second" }
        fades.release()
        scope.cancel()
        assertEquals(listOf("ramp(false,200)", "first", "ramp(true,200)", "second"), calls)
    }

    @Test
    fun `a pause during a skip's fade-out keeps the skip`() {
        val scope = CoroutineScope(Job() + StandardTestDispatcher())
        val fades = PlaybackFades(scope, host)

        fades.skipFaded { calls += "next" }
        fades.togglePlayPauseFaded()
        fades.release()
        scope.cancel()
        assertEquals(listOf("ramp(false,200)", "next", "ramp(true,200)", "pause"), calls)
    }

    @Test
    fun `play pressed during a pause's fade-out brings the sound back`() {
        val scope = CoroutineScope(Job() + StandardTestDispatcher())
        val fades = PlaybackFades(scope, host)

        fades.togglePlayPauseFaded()
        fades.togglePlayPauseFaded()
        fades.release()
        scope.cancel()
        assertEquals(listOf("ramp(false,200)", "ramp(true,200)"), calls)
    }

    @Test
    fun `release with nothing pending does nothing`() {
        val scope = CoroutineScope(Job() + StandardTestDispatcher())
        PlaybackFades(scope, host).release()
        assertEquals(emptyList<String>(), calls)
    }
}
