package dev.geode

import android.app.Application
import dev.geode.di.MemoryTrim
import dev.geode.diag.ExitReasons
import java.io.File

/**
 * Shared [Application] base used by both production [GeodeApp] and the Hilt test application
 * (`GeodeHiltTestApplication_Application`), so instrumented tests retain [GeodeContainer]
 * while supporting `@HiltAndroidTest` dependency replacement.
 */
open class GeodeBaseApplication : Application() {
    val container: GeodeContainer by lazy { GeodeContainer(this) }

    override fun onCreate() {
        super.onCreate()
        // The crash file first: everything after this (the stores below load libgeode and call into it)
        // is then caught by it.
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            runCatching {
                File(filesDir, ExitReasons.CRASH_FILE).writeText(
                    "BeatRealms ${BuildConfig.VERSION_NAME}\n" +
                        "Thread: ${thread.name}\n\n" +
                        android.util.Log.getStackTraceString(throwable) +
                        "\n\n-- recent non-fatal failures --\n" +
                        RingLog.dump(),
                )
            }
            previous?.uncaughtException(thread, throwable)
        }
        if (BuildConfig.DEBUG) {
            // Logcat echo is a debug convenience; release keeps failures in the
            // ring buffer alone, where the crash report already includes them.
            RingLog.echo = { tag, line -> android.util.Log.w(tag, line) }
        }
        // Builds the container now: it starts the IO load of every settings repository, the prefs the
        // playback session reads while it is constructed on main, and the process-wide engine
        // configuration (the macro bank, the auto-director), which reaches native
        // as each read is back, before a surface (the app, an export) needs it.
        container
    }

    /**
     * Memory pressure (#854). The one process serves the app, so this one
     * callback covers the whole process. Kotlin only forwards: see [MemoryTrim].
     */
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        MemoryTrim.onTrim(level)
    }
}
