package dev.geode.data

import android.app.Application
import androidx.test.core.app.ApplicationProvider
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File

/**
 * The history held in memory is trimmed to what its file keeps: untrimmed it grew by every new song for as long
 * as the app ran, and each play and listen reads and writes it whole. Which entries are kept is native's
 * (core/tests/library_history_test.cpp); here the state is the uris played, and the file keeps the last two.
 */
@RunWith(RobolectricTestRunner::class)
class HistoryStoreTest {
    private val application = ApplicationProvider.getApplicationContext<Application>()
    private val nativeRules = HistoryStore.rules
    private var whileWriting: () -> Unit = {}

    init {
        HistoryStore.rules =
            object : HistoryStore.Rules {
                override fun corrupt(text: String) = false

                override fun recordPlay(
                    state: String,
                    uri: String,
                    title: String,
                    artist: String,
                    nowMs: Long,
                ) = "$state $uri".trim()

                override fun addListen(
                    state: String,
                    uri: String,
                    deltaMs: Long,
                ) = state

                override fun fileText(state: String): String {
                    whileWriting()
                    return state.split(" ").takeLast(2).joinToString(" ")
                }
            }
    }

    @After
    fun putTheRulesBack() {
        HistoryStore.rules = nativeRules
    }

    private fun HistoryStore.play(uri: String) {
        recordPlay(uri, uri)
        awaitWrites()
    }

    @Test
    fun whatTheFileLeavesOutIsDroppedFromMemoryToo() {
        val store = HistoryStore(application)
        listOf("a", "b", "c", "d").forEach { store.play(it) }

        assertEquals("c d", store.text())
        assertEquals("c d", File(application.filesDir, "history.json").readText())
    }

    @Test
    fun aPlayAddedDuringTheWriteIsNotLost() {
        val store = HistoryStore(application)
        store.play("a")
        store.play("b")
        whileWriting = {
            whileWriting = {}
            store.recordPlay("d", "d")
        }
        store.play("c")
        // The write the play above queued behind the one it came in.
        store.awaitWrites()

        assertEquals("c d", store.text())
        assertEquals("c d", File(application.filesDir, "history.json").readText())
    }
}
