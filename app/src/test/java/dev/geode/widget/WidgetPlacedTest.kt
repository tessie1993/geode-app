package dev.geode.widget

import android.content.Context
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.lang.reflect.Proxy

/** A widget placed mid-song gets no player event, so it asks the running publisher for what is playing. */
@RunWith(RobolectricTestRunner::class)
class WidgetPlacedTest {
    private var reads = 0

    private val player =
        Proxy.newProxyInstance(Player::class.java.classLoader, arrayOf(Player::class.java)) { _, method, _ ->
            when (method.name) {
                "getCurrentMediaItem" -> {
                    reads++
                    null
                }
                "getMediaMetadata" -> MediaMetadata.EMPTY
                "isPlaying" -> false
                "getCurrentPosition", "getDuration" -> 0L
                else -> null
            }
        } as Player

    @Test
    fun placingAWidgetPublishesWhatIsPlayingUntilThePublisherGoes() {
        val publisher = WidgetPublisher(ApplicationProvider.getApplicationContext<Context>(), player)

        WidgetPublisher.widgetPlaced()
        assertEquals(1, reads)

        publisher.clear()
        WidgetPublisher.widgetPlaced()
        assertEquals(1, reads)
    }
}
