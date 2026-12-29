package dev.geode.diag

import android.app.ActivityManager
import android.app.ActivityManager.RunningAppProcessInfo
import android.app.ApplicationExitInfo
import android.content.Context
import androidx.annotation.WorkerThread
import dev.geode.data.AtomicWrite
import dev.geode.engine.bridge.VizNative
import java.io.File
import java.io.InputStream

/** One exit record as the style quarantine reads it: a `VizNative.DEATH_*` [verdict]. */
class StyleDeath(
    val pid: Int,
    val timestamp: Long,
    val verdict: Int,
)

/**
 * How the processes that left the style quarantine's sentinels died (core/viz/gl/StyleQuarantine). Only their exit
 * records are rated, and each verdict is kept in [file] by `timestamp:pid`, so a trace is read once. A crash whose
 * tombstone or trace never comes is let go, without a strike, after [UNKNOWN_TRIES] starts or [UNKNOWN_MS].
 */
internal class StyleVerdicts(
    private val file: File,
    private val now: () -> Long,
) {
    fun rate(
        exits: List<LastExit>,
        suspects: Set<Int>,
    ): List<StyleDeath> {
        val cache = read()
        val kept = LinkedHashMap<String, Entry>()
        val deaths =
            exits.filter { it.pid in suspects }.map { exit ->
                val seen = cache[exit.key]
                val entry = if (seen != null && seen.verdict != VizNative.DEATH_UNKNOWN) seen else rateAgain(exit, seen)
                kept[exit.key] = entry
                StyleDeath(exit.pid, exit.timestamp, entry.verdict)
            }
        if (kept != cache) {
            AtomicWrite.text(file, kept.entries.joinToString("") { (key, e) -> "$key ${e.verdict} ${e.tries} ${e.firstMs}\n" })
        }
        return deaths
    }

    private fun rateAgain(
        exit: LastExit,
        seen: Entry?,
    ): Entry {
        val tries = (seen?.tries ?: 0) + 1
        val firstMs = seen?.firstMs ?: now()
        val verdict = verdictOf(exit)
        val givenUp = verdict == VizNative.DEATH_UNKNOWN && (tries >= UNKNOWN_TRIES || now() - firstMs >= UNKNOWN_MS)
        return Entry(if (givenUp) VizNative.DEATH_OTHER else verdict, tries, firstMs)
    }

    private fun read(): Map<String, Entry> =
        runCatching { file.readLines() }
            .getOrDefault(emptyList())
            .mapNotNull { line ->
                val f = line.split(' ').takeIf { it.size == FIELDS } ?: return@mapNotNull null
                val entry = Entry(f[1].toIntOrNull() ?: -1, f[2].toIntOrNull() ?: 0, f[3].toLongOrNull() ?: 0L)
                entry.takeIf { it.verdict in VizNative.DEATH_UNKNOWN..VizNative.DEATH_CRASH }?.let { f[0] to it }
            }.toMap()

    private data class Entry(
        val verdict: Int,
        val tries: Int,
        val firstMs: Long,
    )

    companion object {
        const val FILE = "style-deaths"
        const val UNKNOWN_TRIES = 3
        const val UNKNOWN_MS = 24L * 60 * 60 * 1000
        private const val FIELDS = 4

        /** Exit records read: a sentinel's own process is usually the newest. */
        private const val RECORDS = 5
        private const val STAGE_FRAMES = 12

        /** The threads that draw styles (core/util/ThreadName.hpp, stage/android/StageThread). HWUI's are not among them. */
        private val RENDER_THREADS = setOf("GeodeStage", "GeodeCast", "GeodeExport", "GeodeShaders")

        /** Worker threads a GPU driver starts in the app's process (Mali, Adreno's kgsl, PowerVR), by name. */
        private val DRIVER_THREAD = Regex("""^(?:mali-|kgsl|adreno|ImgGpu|pvr)""", RegexOption.IGNORE_CASE)
        private val STAGE_CALL = Regex("""^at dev\.geode\.(?:stage\.|engine\.bridge\.StageNative\.)""")
        private val NATIVE_FRAME = Regex("""^native: #\d+ pc [0-9a-fA-F]+\s+(\S+)""")

        /** Tells native once per process, from its start on IO; until then it keeps every leftover sentinel as it was. */
        @WorkerThread
        fun tell(context: Context) {
            val suspects = VizNative.styleQuarantineSuspects(context.cacheDir.absolutePath).toSet()
            val exits =
                if (suspects.isEmpty()) {
                    emptyList()
                } else {
                    val am = context.getSystemService(ActivityManager::class.java) ?: return
                    am.getHistoricalProcessExitReasons(context.packageName, 0, RECORDS).map { ExitReasons.lastExitOf(it) }
                }
            val deaths = StyleVerdicts(File(context.noBackupFilesDir, FILE), System::currentTimeMillis).rate(exits, suspects)
            VizNative.styleQuarantineDeaths(
                IntArray(deaths.size) { deaths[it].pid },
                LongArray(deaths.size) { deaths[it].timestamp },
                IntArray(deaths.size) { deaths[it].verdict },
            )
        }

        /**
         * A crash in the graphics driver on a thread that draws styles, or an ANR while the stage's thread sat in the
         * driver and the main thread waited on the stage, may be a style's doing; anything else is not. Unknown
         * while the tombstone or trace cannot be read.
         */
        internal fun verdictOf(exit: LastExit): Int {
            val verdict =
                when (exit.reason) {
                    ApplicationExitInfo.REASON_CRASH_NATIVE ->
                        runCatching { exit.trace()?.use(Tombstone::parse) }.getOrNull()?.let {
                            if (drawsStyles(it.thread) && inDriver(it.frames)) VizNative.DEATH_CRASH else VizNative.DEATH_OTHER
                        }
                    ApplicationExitInfo.REASON_ANR ->
                        runCatching { exit.trace()?.use { String(it.readCapped(ExitReasons.TRACE_MAX_BYTES), Charsets.UTF_8) } }
                            .getOrNull()
                            ?.let { if (anrOnStage(it)) VizNative.DEATH_CRASH else VizNative.DEATH_OTHER }
                    else -> VizNative.DEATH_OTHER
                }
            return verdict ?: VizNative.DEATH_UNKNOWN
        }

        internal fun drawsStyles(thread: String?): Boolean =
            thread != null && (thread.trim() in RENDER_THREADS || DRIVER_THREAD.containsMatchIn(thread.trim()))

        private fun inDriver(frames: List<Tombstone.Frame>): Boolean =
            ExitReasons.kindOf(
                ApplicationExitInfo.REASON_CRASH_NATIVE,
                RunningAppProcessInfo.IMPORTANCE_FOREGROUND,
                frames,
            ) == ExitKind.DRIVER_CRASH

        internal fun anrOnStage(trace: String): Boolean {
            val lines = trace.lines()
            val stageInDriver =
                threadBlock(lines, "GeodeStage")
                    .mapNotNull { NATIVE_FRAME.find(it)?.groupValues?.get(1) }
                    .take(ExitReasons.DRIVER_FRAMES)
                    .any { ExitReasons.isDriverFile(it) }
            val mainOnStage =
                threadBlock(lines, "main")
                    .filter { it.startsWith("at ") }
                    .take(STAGE_FRAMES)
                    .any { STAGE_CALL.containsMatchIn(it) }
            return stageInDriver && mainOnStage
        }

        /** A thread's lines in an ANR trace, trimmed: from its `"name"` header to the blank line after it. */
        private fun threadBlock(
            lines: List<String>,
            name: String,
        ): List<String> {
            val start = lines.indexOfFirst { it.startsWith("\"$name\"") }
            if (start < 0) return emptyList()
            return lines.drop(start + 1).takeWhile { it.isNotBlank() }.map { it.trim() }
        }

        private fun InputStream.readCapped(cap: Int): ByteArray {
            val buf = ByteArray(cap)
            var read = 0
            while (read < cap) {
                val n = read(buf, read, cap - read)
                if (n < 0) break
                read += n
            }
            return buf.copyOf(read)
        }
    }
}
