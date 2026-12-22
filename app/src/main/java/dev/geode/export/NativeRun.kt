package dev.geode.export

import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** How often a native job is asked for its progress and told of a cancel. */
private const val POLL_MS = 50L

/**
 * Runs a native job: [run] blocks this worker thread to the job's end, while a poll on another thread calls
 * [onPoll] and passes a cancel on through [cancelJob], whether [isCancelled] says so or the caller was cancelled.
 */
internal suspend fun <T> runPolled(
    cancelJob: () -> Unit,
    isCancelled: () -> Boolean,
    onPoll: () -> Unit,
    run: () -> T,
): T =
    coroutineScope {
        // UNDISPATCHED: the poll is entered even when the caller was cancelled just before this, while the job was
        // still being set up. A default start would skip the body, its `finally` too, and the job would run on.
        val poll =
            launch(start = CoroutineStart.UNDISPATCHED) {
                try {
                    while (isActive) {
                        if (isCancelled()) cancelJob()
                        onPoll()
                        delay(POLL_MS)
                    }
                } finally {
                    // A cancel of the caller ends this poll while the run below still blocks its
                    // thread: only this stops the job. After the run has ended it changes nothing.
                    cancelJob()
                }
            }
        val result = run()
        poll.cancelAndJoin()
        result
    }
