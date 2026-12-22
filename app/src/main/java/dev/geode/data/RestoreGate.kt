package dev.geode.data

import android.content.SharedPreferences
import java.util.concurrent.locks.ReentrantReadWriteLock
import kotlin.concurrent.read
import kotlin.concurrent.write

/**
 * Keeps a restore's data from the stores that still hold the old copy in memory. Every file write
 * ([AtomicWrite]) and every write to a prefs file a backup covers ([GatedPrefs]) passes here.
 *
 * While a restore swaps data in, writes wait for its outcome. Once it has put something in place no
 * write lands again in this process, which is about to end; a restore that changed nothing lets them
 * through as before.
 */
internal object RestoreGate {
    private val lock = ReentrantReadWriteLock()
    private var closed = false

    /** Runs [body], a store's write, and answers what it answers; false, without running it, once data was restored. */
    fun write(body: () -> Boolean): Boolean = lock.read { !closed && body() }

    /** Runs [body], a restore's swap, with no store write under way; it calls its argument once restored data is in place. */
    fun restoring(body: (restored: () -> Unit) -> Unit) = lock.write { body { closed = true } }

    /** For tests, whose process goes on after a restore. */
    internal fun reopen() = lock.write { closed = false }
}

/** [prefs] with its writes behind the [RestoreGate]; reads and listeners are the file's own. */
internal class GatedPrefs(
    private val prefs: SharedPreferences,
) : SharedPreferences by prefs {
    override fun edit(): SharedPreferences.Editor = GatedEditor(prefs.edit())

    // Each put answers this editor, not the wrapped one: a chained apply() must end up here.
    private class GatedEditor(
        private val editor: SharedPreferences.Editor,
    ) : SharedPreferences.Editor {
        override fun putString(
            key: String,
            value: String?,
        ) = apply { editor.putString(key, value) }

        override fun putStringSet(
            key: String,
            values: MutableSet<String>?,
        ) = apply { editor.putStringSet(key, values) }

        override fun putInt(
            key: String,
            value: Int,
        ) = apply { editor.putInt(key, value) }

        override fun putLong(
            key: String,
            value: Long,
        ) = apply { editor.putLong(key, value) }

        override fun putFloat(
            key: String,
            value: Float,
        ) = apply { editor.putFloat(key, value) }

        override fun putBoolean(
            key: String,
            value: Boolean,
        ) = apply { editor.putBoolean(key, value) }

        override fun remove(key: String) = apply { editor.remove(key) }

        override fun clear() = apply { editor.clear() }

        override fun commit(): Boolean = RestoreGate.write { editor.commit() }

        override fun apply() {
            RestoreGate.write {
                editor.apply()
                true
            }
        }
    }
}
