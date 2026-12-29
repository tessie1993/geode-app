package dev.geode.data.backup

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Process
import android.provider.DocumentsContract
import dagger.hilt.android.qualifiers.ApplicationContext
import dev.geode.BuildConfig
import dev.geode.RingLog
import dev.geode.data.GeodePrefsFiles
import dev.geode.data.LfoStore
import dev.geode.data.RestoreGate
import dev.geode.di.IoDispatcher
import dev.geode.engine.bridge.BackupNative
import dev.geode.engine.bridge.ModulationNative
import dev.geode.export.StudioClips
import dev.geode.model.ImportLimits
import dev.geode.util.bestEffort
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.isActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.IOException
import java.nio.file.Files
import javax.inject.Inject
import javax.inject.Singleton

/** What an inspected backup holds, for the screen that asks which parts to restore. */
data class BackupPreview(
    val createdAtMs: Long,
    val appVersionCode: Int,
    val sections: Set<BackupSection>,
)

/**
 * The manual backup: a zip the user saves and opens through the system file picker, so nothing
 * here needs a network or a permission. The rules (what goes in, where it lives, what a restore
 * accepts, the caps, the migration) are core/backup's and arrive as plans through [BackupNative];
 * this class and [BackupArchive] only move bytes between the picker, filesDir and SharedPreferences, on [io].
 *
 * A restore is two calls. [inspect] copies the chosen file in, unpacks it into a staging
 * directory and runs every check, touching no app data. [restore] then swaps the chosen
 * sections in, one at a time: each section's directories are renamed aside, the staged ones
 * renamed into place, and the old ones deleted only once all of that section's renames have
 * worked. Prefs are written with commit() after the files. Staging lives in noBackupFilesDir,
 * on the same filesystem as filesDir so the renames are renames, and outside Auto Backup.
 *
 * Stores and controllers read their files once and keep them in memory, so a restore restarts the
 * app instead of trying to reload twenty owners in place. The next save from any of them (a track
 * change, a minute of listening) would write the old copy back, so [RestoreGate] holds every store's
 * writes from the first swap, and the restart is done here: a screen that asked for the restore may
 * be stopped or gone by the time it ends.
 */
@Singleton
class BackupRepository
    @Inject
    constructor(
        @ApplicationContext private val context: Context,
        @IoDispatcher private val io: CoroutineDispatcher,
    ) {
        private val filesDir: File get() = context.filesDir
        private val workDir: File get() = File(context.noBackupFilesDir, "backup-restore")
        private val stagedDir: File get() = File(workDir, "staged")
        private val asideDir: File get() = File(workDir, "aside")

        private val layout by lazy { BackupLayout.read() }

        @Volatile private var staged: BackupPreview? = null

        /** One inspect or restore at a time: an inspect that was called off still unwinds over the same staging. */
        private val staging = Mutex()

        /** Native's reading of reaction routes; a seam for JVM tests, which have no libgeode. */
        internal var readReactions: (String) -> String? = { ModulationNative.modReactionsRead(it) }

        /** Ends the process and starts the app afresh; a seam for JVM tests, which would end with it. */
        internal var restart: () -> Unit = ::restartApp

        /** Writes every section to [destination]. */
        suspend fun export(destination: Uri) =
            withContext(io) {
                guarded("export") {
                    val plan = exportPlan()
                    val now = System.currentTimeMillis()
                    // Packed aside first: opening the destination in "wt" truncates the previous backup at
                    // once, so it is touched only after the new zip is whole.
                    val temp = File.createTempFile("backup", ".zip", context.cacheDir)
                    try {
                        val entries =
                            temp.outputStream().use {
                                BackupArchive.pack(
                                    it,
                                    plan.sources,
                                    plan.budget,
                                    layout.manifestPath,
                                    BuildConfig.VERSION_CODE,
                                    now,
                                ) { path -> openOrNull(File(filesDir, path)) }
                            }
                        val out =
                            context.contentResolver.openOutputStream(destination, "wt")
                                ?: fail(BackupProblem.IO_FAILED, "no output stream for the chosen file")
                        try {
                            temp.inputStream().use { src -> out.use { src.copyTo(it) } }
                        } catch (e: IOException) {
                            // The destination was truncated on open; a half-copied zip has no manifest
                            // (it goes in last), so it could never be restored. Removing it keeps it from
                            // passing for a backup.
                            bestEffort(TAG, "delete partial backup") {
                                DocumentsContract.deleteDocument(context.contentResolver, destination)
                            }
                            throw e
                        }
                        RingLog.note(TAG, "exported $entries files")
                    } finally {
                        temp.delete()
                    }
                }
            }

        /** Reads and checks [source] into staging. Nothing outside staging changes. */
        suspend fun inspect(source: Uri): BackupPreview =
            onStaging {
                guarded("inspect") {
                    discardStaging()
                    val archive = File(workDir, "import.zip")
                    try {
                        copyIn(source, archive) { isActive }
                        val unpacked = BackupArchive.unpack(archive, stagedDir, layout)
                        // A section the archive names but holds nothing of is not offered: there is nothing to restore.
                        val held = stagedSections(stagedDir, layout.sections)
                        val sections = unpacked.sections.filter { it in held }.mapNotNullTo(HashSet(), BackupSection::fromId)
                        if (sections.isEmpty()) fail(BackupProblem.DAMAGED, "the backup holds nothing to restore")
                        BackupPreview(unpacked.createdAtMs, unpacked.appVersionCode, sections).also { staged = it }
                    } finally {
                        archive.delete()
                        // Any failure, checked or not, leaves no half-unpacked staging behind.
                        if (staged == null) workDir.deleteRecursively()
                    }
                }
            }

        /**
         * Replaces [sections] with what [inspect] staged, drops the staging directory and restarts the app. It
         * throws only when nothing was replaced; the app then goes on as it was.
         */
        suspend fun restore(sections: Set<BackupSection>) =
            onStaging {
                guarded("restore") {
                    try {
                        val plan = restorePlan(staged, sections)
                        // Before the first swap: what My videos lists now is the app's own, what a backup brings is not.
                        StudioClips.seedFrom(context)
                        replaceWith(plan)
                    } finally {
                        discardStaging()
                    }
                }
            }

        /** Swaps the sections of [plan] in and restarts the app, also when only some of them went in. */
        internal fun replaceWith(plan: List<SectionPlan>) {
            var wrote = false
            try {
                RestoreGate.restoring { restored ->
                    for (section in plan) {
                        swapFiles(section)
                        // Files are on disk from here: the stores still hold the old copy in memory.
                        wrote = true
                        restored()
                        section.prefs.forEach(::restorePrefs)
                        RingLog.note(TAG, "restored ${section.id}")
                    }
                }
            } catch (e: BackupException) {
                RingLog.note(TAG, "restore stopped part-way", e)
                throw e
            } finally {
                if (wrote) {
                    discardStaging()
                    restart()
                }
            }
        }

        /**
         * Android starts the new screen only while the app has a visible one; left in the background, the
         * process just ends, music included, and the app opens on the restored data the next time.
         */
        private fun restartApp() {
            bestEffort(TAG, "start the app again") {
                val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
                launch?.component?.let { context.startActivity(Intent.makeRestartActivityTask(it)) }
            }
            // Not exitProcess: that runs native's static destructors under the render and audio threads.
            Process.killProcess(Process.myPid())
        }

        suspend fun discard() = onStaging { discardStaging() }

        private suspend fun <T> onStaging(block: suspend CoroutineScope.() -> T): T = withContext(io) { staging.withLock { block() } }

        private fun discardStaging() {
            staged = null
            returnAside()
            workDir.deleteRecursively()
        }

        /**
         * A swap the process did not outlive leaves the user's originals in the aside directory. Whatever
         * has no file at its place in filesDir goes back before the work directory is deleted.
         */
        private fun returnAside() {
            val aside = asideDir
            if (!aside.isDirectory) return
            aside
                .walkTopDown()
                .filter { it.isFile }
                .forEach { file ->
                    val home = File(filesDir, file.relativeTo(aside).path)
                    if (home.exists()) return@forEach
                    runCatching {
                        home.parentFile?.mkdirs()
                        file.renameTo(home)
                    }.onFailure { RingLog.note(TAG, "could not return ${file.name} from ${aside.path}", it) }
                }
        }

        private class ExportPlan(
            val budget: Long,
            val sources: List<BackupArchive.Source>,
        )

        /** Hands native every prefs value the phone holds and every regular file under the roots; it answers what goes in. */
        private fun exportPlan(): ExportPlan {
            val prefs = arrayListOf(layout.prefsFiles.size.toString())
            for (name in layout.prefsFiles) {
                val all = prefsFile(name).all
                prefs += listOf(name, all.size.toString())
                all.forEach { (key, value) -> prefs.addPref(key, value) }
            }
            val found = ArrayList<String>()
            for (section in layout.sections) {
                for (root in section.roots) {
                    File(filesDir, root)
                        .walkTopDown()
                        .filter { it.isFile && !Files.isSymbolicLink(it.toPath()) }
                        .forEach { found += listOf(section.id, it.relativeTo(filesDir).invariantSeparatorsPath) }
                }
            }
            val answer = BackupWire.of(BackupNative.planExport(prefs.toTypedArray(), found.toTypedArray()))
            answer.failure()
            val budget = answer.long()
            val sources =
                List(answer.int()) {
                    val path = answer.str()
                    val inline = answer.flag()
                    val bytes = answer.str()
                    BackupArchive.Source(path, if (inline) bytes.toByteArray(Charsets.UTF_8) else null)
                }
            return ExportPlan(budget, sources)
        }

        private fun openOrNull(file: File): FileInputStream? =
            try {
                FileInputStream(file)
            } catch (ignored: FileNotFoundException) {
                null
            }

        private fun copyIn(
            source: Uri,
            archive: File,
            isActive: () -> Boolean,
        ) {
            archive.parentFile?.mkdirs()
            // The archive itself is compressed, so it can only exceed the uncompressed cap by
            // zip overhead; native's cap includes the slack that keeps an honest backup of
            // incompressible files inside it.
            val hashed =
                BackupArchive.copyFromProvider(archive, layout.maxArchiveBytes, isActive = isActive) {
                    context.contentResolver.openInputStream(source)
                }
            if (hashed.overBudget) fail(BackupProblem.TOO_LARGE, "over the size cap")
        }

        internal class PrefsPlan(
            val file: String,
            val remove: List<String>,
            val put: List<Pair<String, Any?>>,
        )

        internal class SectionPlan(
            val id: String,
            val targets: List<String>,
            val carryOver: List<String>,
            val ensureDirs: List<String>,
            val prefs: List<PrefsPlan>,
        )

        /** Hands native what was staged, what the user ticked and the keys the phone holds; it answers per section what to do. */
        private fun restorePlan(
            preview: BackupPreview?,
            sections: Set<BackupSection>,
        ): List<SectionPlan> {
            val request = arrayListOf(if (preview != null) "1" else "0")
            val stagedIds = preview?.sections.orEmpty().map { it.id }
            request += stagedIds.size.toString()
            request += stagedIds
            request += sections.size.toString()
            request += sections.map { it.id }
            val stagedPrefs =
                layout.sections
                    .flatMap {
                        it.prefs.map { (_, path) ->
                            path
                        }
                    }.distinct()
                    .filter { File(stagedDir, it).isFile }
            request += stagedPrefs.size.toString()
            val texts = BackupArchive.TextBudget()
            stagedPrefs.forEach { request += listOf(it, texts.read(File(stagedDir, it))) }
            for (name in layout.prefsFiles) {
                val keys = prefsFile(name).all.keys
                request += listOf(name, keys.size.toString())
                request += keys
            }
            val answer = BackupWire.of(BackupNative.planRestore(request.toTypedArray()))
            answer.failure()
            return List(answer.int()) {
                SectionPlan(
                    id = answer.str(),
                    targets = answer.strs(),
                    carryOver = answer.strs(),
                    ensureDirs = answer.strs(),
                    prefs =
                        List(answer.int()) {
                            val file = answer.str()
                            answer.str() // the staged path, which the plan already read
                            PrefsPlan(file, answer.strs(), List(answer.int()) { answer.prefValue() })
                        },
                )
            }
        }

        /**
         * Renames every target of [section] the backup holds aside, then the staged one into place. If a
         * rename fails part-way, what was placed is removed and what was set aside goes back, so
         * the section is either all old or all new. Cache subtrees ([SectionPlan.carryOver]) move
         * from the old copy into the new one before the old one is deleted.
         *
         * A target the backup holds nothing of stays as it is on the phone: an archive that names a section and
         * leaves it empty would otherwise delete everything the section holds.
         */
        internal fun swapFiles(section: SectionPlan) {
            val targets = section.targets.filter { File(stagedDir, it).exists() }
            val setAside = mutableListOf<String>()
            val placed = mutableListOf<String>()
            try {
                for (target in targets.filter { File(filesDir, it).exists() }) {
                    move(File(filesDir, target), File(asideDir, target))
                    setAside += target
                }
                for (target in targets) {
                    move(File(stagedDir, target), File(filesDir, target))
                    placed += target
                }
            } catch (e: BackupException) {
                placed.forEach { File(filesDir, it).deleteRecursively() }
                setAside.forEach { target ->
                    runCatching { move(File(asideDir, target), File(filesDir, target)) }
                        .onFailure { RingLog.note(TAG, "rollback left $target in ${asideDir.path}", it) }
                }
                throw e
            }
            for (subtree in section.carryOver) {
                val old = File(asideDir, subtree)
                if (old.exists()) {
                    runCatching { move(old, File(filesDir, subtree)) }
                        .onFailure { RingLog.note(TAG, "cache not carried over: $subtree", it) }
                }
            }
            section.ensureDirs.forEach { File(filesDir, it).mkdirs() }
            setAside.forEach { File(asideDir, it).deleteRecursively() }
        }

        private fun move(
            from: File,
            to: File,
        ) {
            to.parentFile?.mkdirs()
            if (to.exists()) to.deleteRecursively()
            if (!from.renameTo(to)) fail(BackupProblem.IO_FAILED, "could not move ${from.name}")
        }

        /**
         * Writes one prefs file's part of a restore: removes the keys native named, then puts the backup's values.
         * A value of another type than its key's ([BackupFormat.hasDeclaredType]) is skipped, so the key reads as
         * its default. commit(), not apply(): the restore must know the write landed before it reports success.
         */
        @SuppressLint("ApplySharedPref")
        private fun restorePrefs(plan: PrefsPlan) {
            val editor = prefsFile(plan.file).edit()
            plan.remove.forEach(editor::remove)
            for ((key, value) in restorablePrefs(plan.file, plan.put, readReactions)) {
                if (value == null || !BackupFormat.hasDeclaredType(plan.file, key, value)) continue
                when (value) {
                    is String -> editor.putString(key, value)
                    is Int -> editor.putInt(key, value)
                    is Long -> editor.putLong(key, value)
                    is Float -> editor.putFloat(key, value)
                    is Boolean -> editor.putBoolean(key, value)
                    is Set<*> -> editor.putStringSet(key, value.filterIsInstance<String>().toSet())
                }
            }
            if (!editor.commit()) fail(BackupProblem.IO_FAILED, "could not write ${plan.file}")
        }

        // The framework caches one instance per name for the process, so this is the same object
        // GeodePrefsFiles wraps for every store: a commit here is what they read, and does not pass the
        // RestoreGate that holds their writes.
        private fun prefsFile(name: String): SharedPreferences = context.getSharedPreferences(name, Context.MODE_PRIVATE)

        /** Turns platform failures into [BackupException]s, so callers handle one type. */
        private inline fun <T> guarded(
            what: String,
            block: () -> T,
        ): T =
            try {
                block()
            } catch (e: IOException) {
                RingLog.note(TAG, "$what failed", e)
                throw BackupException(BackupProblem.IO_FAILED, "$what: ${e.message}", e)
            } catch (e: SecurityException) {
                RingLog.note(TAG, "$what failed", e)
                throw BackupException(BackupProblem.IO_FAILED, "$what: no access to the chosen file", e)
            } catch (e: NumberFormatException) {
                RingLog.note(TAG, "$what failed", e)
                throw BackupException(BackupProblem.DAMAGED, "$what: a number in the backup does not read", e)
            }

        internal companion object {
            private const val TAG = "Backup"

            /** The ids of [sections] that [stagedDir] holds at least one file of: a settings file, or a file under a root. */
            fun stagedSections(
                stagedDir: File,
                sections: List<BackupLayout.Section>,
            ): Set<String> =
                sections
                    .filter { section ->
                        section.prefs.any { (_, path) -> File(stagedDir, path).isFile } ||
                            section.roots.any { root -> File(stagedDir, root).walkTopDown().any { it.isFile } }
                    }.mapTo(HashSet()) { it.id }

            /**
             * [put] as a restore writes it to [file]. Reaction routes are text native parses at every start, so
             * routes past [ImportLimits] are left out, and routes [readReactions] cannot read are kept under
             * [LfoStore.KEY_REACTIONS_UNREAD] with their hand mask dropped, as [LfoStore.loadHandMask] would.
             */
            fun restorablePrefs(
                file: String,
                put: List<Pair<String, Any?>>,
                readReactions: (String) -> String?,
            ): List<Pair<String, Any?>> {
                if (file != GeodePrefsFiles.GENERAL) return put
                val sized =
                    put.filterNot { (key, value) ->
                        key in REACTION_TEXT_KEYS && value is String && !ImportLimits.acceptsReactionText(value)
                    }
                val routes = sized.firstOrNull { it.first == LfoStore.KEY_REACTIONS }?.second as? String
                if (routes != null && readReactions(routes) != null) return sized
                // No routes left (or none that read): their mask must not outlive them.
                val rest = sized.filterNot { it.first == LfoStore.KEY_REACTIONS || it.first == LfoStore.KEY_REACTIONS_HAND }
                if (routes == null) return rest
                return rest.filterNot { it.first == LfoStore.KEY_REACTIONS_UNREAD } + (LfoStore.KEY_REACTIONS_UNREAD to routes)
            }

            private val REACTION_TEXT_KEYS = setOf(LfoStore.KEY_REACTIONS, LfoStore.KEY_REACTIONS_UNREAD)
        }
    }
