package dev.geode.data

import java.util.concurrent.ConcurrentLinkedQueue
import java.util.concurrent.Executor

/**
 * A document's text whose edits cost as much as the text is long: [edit] only queues one, for [worker] to
 * apply, so the caller (the main thread) never waits for it. [settled] first applies what still waits, in
 * the order it was queued, so a reader always sees every edit made before it asked.
 */
internal class QueuedEdits(
    private val worker: Executor,
    /** The text to start from; run once, by the first [settled]. */
    private val load: () -> String,
) {
    private val lock = Any()
    private val waiting = ConcurrentLinkedQueue<(String) -> String?>()
    private var text: String? = null

    /** Queues [change], which gives the new text, or null to leave it as it is. */
    fun edit(change: (String) -> String?) {
        waiting.add(change)
        // A worker that refuses leaves the edit waiting for the next reader or write.
        runCatching { worker.execute { settled() } }
    }

    /** The text with every queued edit in it. */
    fun settled(): String =
        synchronized(lock) {
            var now = text ?: load()
            text = now
            while (true) {
                val change = waiting.poll() ?: break
                now = change(now) ?: now
                text = now
            }
            now
        }

    /** Puts [new] in place of [old], a text [settled] gave; not when an edit has been applied to it since. */
    fun replace(
        old: String,
        new: String,
    ) {
        synchronized(lock) { if (text === old) text = new }
    }
}
