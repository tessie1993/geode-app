package dev.geode.data

import android.content.Context
import androidx.annotation.VisibleForTesting
import dev.geode.engine.bridge.LibraryNative
import dev.geode.util.backgroundThreadFactory

/**
 * The play history's file (history.json). Every rule (which plays count, the stamps, listened time, what is kept
 * on disk, the newest-first order) is native's (core/library/History); this holds the file's text as the state,
 * hands it to native and keeps what comes back, and does the quarantine and the write queue. An edit rewrites the
 * whole text, so it runs on the writer's thread, never on the main thread that reports plays and listened time.
 */
class HistoryStore(
    context: Context,
) {
    private val file = java.io.File(context.filesDir, "history.json")

    @Volatile
    private var readable = true

    // history.json's own schema; "" is no history. Each edit rewrites it whole, so what the file leaves out is dropped
    // here too once the file is written ([writeNow]).
    private val history = QueuedEdits(writer, ::readFile)

    data class Entry(
        val uri: String,
        val lastPlayedMs: Long,
        val playCount: Int,
        val title: String,
        val artist: String = "",
        val listenedMs: Long = 0L,
    )

    /** The history rules, native's; a seam so a JVM test, which has no libgeode, can stand in for them. */
    interface Rules {
        fun corrupt(text: String): Boolean

        fun recordPlay(
            state: String,
            uri: String,
            title: String,
            artist: String,
            nowMs: Long,
        ): String?

        fun addListen(
            state: String,
            uri: String,
            deltaMs: Long,
        ): String?

        fun fileText(state: String): String?
    }

    // The file is read by the first use, or ahead of it on the writer's thread: never in the constructor, which the
    // playback session runs on the main thread.
    init {
        runCatching { writer.execute { history.settled() } }
    }

    private fun readFile(): String {
        if (!file.exists()) return ""
        if (StoreFile.TRACKS.tooLarge(file)) {
            readable = AtomicWrite.quarantine(file)
            return ""
        }
        val text = runCatching { StoreFile.TRACKS.text(file) }.getOrNull()
        if (text == null) {
            readable = false
            return ""
        }
        if (!rules.corrupt(text)) return text
        AtomicWrite.quarantine(file)
        return ""
    }

    fun recordPlay(
        uri: String,
        title: String,
        artist: String = "",
    ) {
        val nowMs = System.currentTimeMillis()
        history.edit { rules.recordPlay(it, uri, title, artist, nowMs) }
        persist()
    }

    fun addListenTime(
        uri: String,
        deltaMs: Long,
    ) {
        if (deltaMs <= 0) return
        history.edit { rules.addListen(it, uri, deltaMs) }
        dirty = true
    }

    fun flush() {
        if (dirty) persist()
    }

    fun awaitWrites(timeoutMs: Long = AWAIT_WRITE_TIMEOUT_MS) {
        runCatching { writer.submit {}.get(timeoutMs.coerceAtLeast(0L), java.util.concurrent.TimeUnit.MILLISECONDS) }
    }

    @Volatile
    private var dirty = false

    private val writeQueued =
        java.util.concurrent.atomic
            .AtomicBoolean(false)

    fun recentlyPlayed(limit: Int = 20): List<Entry> = entriesOf(LibraryNative.historyRecent(history.settled(), limit))

    /** The history as native holds it (history.json's schema): what a smart playlist reads its play counts from. */
    fun text(): String = history.settled()

    private fun persist() {
        if (!writeQueued.compareAndSet(false, true)) return
        runCatching {
            writer.execute {
                writeQueued.set(false)
                writeNow()
            }
        }
    }

    private fun writeNow() {
        runCatching {
            // Cleared before the state is read: a listen added after it sets the flag again and is not lost.
            dirty = false
            val state = history.settled()
            if (!readable) return
            val text = rules.fileText(state)
            if (text == null || !AtomicWrite.text(file, text)) {
                dirty = true
                return
            }
            history.replace(state, text)
        }.onFailure { dirty = true }
    }

    private object NativeRules : Rules {
        override fun corrupt(text: String) = LibraryNative.historyCorrupt(text)

        override fun recordPlay(
            state: String,
            uri: String,
            title: String,
            artist: String,
            nowMs: Long,
        ) = LibraryNative.historyRecordPlay(state, uri, title, artist, nowMs)

        override fun addListen(
            state: String,
            uri: String,
            deltaMs: Long,
        ) = LibraryNative.historyAddListen(state, uri, deltaMs)

        override fun fileText(state: String) = LibraryNative.historyFileText(state)
    }

    companion object {
        /** Native's rules; JVM tests, which cannot load libgeode, put their own in. */
        @VisibleForTesting
        internal var rules: Rules = NativeRules

        private const val AWAIT_WRITE_TIMEOUT_MS = 2_000L

        private const val FIELD = '\u001F'
        private const val RECORD = '\u001E'
        private const val ENTRY_FIELDS = 6

        private val writer =
            java.util.concurrent.Executors
                .newSingleThreadExecutor(backgroundThreadFactory("geode-history"))

        // Native's wire (`geode_history_recent`): six fields per entry, each entry ended by U+001E.
        private fun entriesOf(wire: String?): List<Entry> =
            wire
                .orEmpty()
                .split(RECORD)
                .filter { it.isNotEmpty() }
                .mapNotNull { record ->
                    val f = record.split(FIELD)
                    if (f.size != ENTRY_FIELDS) return@mapNotNull null
                    Entry(f[0], f[1].toLong(), f[2].toInt(), f[3], f[4], f[5].toLong())
                }
    }
}
