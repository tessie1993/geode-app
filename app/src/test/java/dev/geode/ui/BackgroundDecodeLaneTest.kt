package dev.geode.ui

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.coroutines.CoroutineContext

/** Saves share the store scope's one lane, so the background picture's decode must not queue on it. */
class BackgroundDecodeLaneTest {
    /** A store lane that is taken for good: nothing sent to it ever runs. */
    private object Busy : CoroutineDispatcher() {
        override fun dispatch(
            context: CoroutineContext,
            block: Runnable,
        ) = Unit
    }

    @Test
    fun aDecodeRunsWhileTheStoreLaneIsBusy() {
        var ran = false
        runBlocking { withTimeout(5_000) { CoroutineScope(Busy).launchDecode { ran = true }.join() } }
        assertTrue(ran)
    }
}
