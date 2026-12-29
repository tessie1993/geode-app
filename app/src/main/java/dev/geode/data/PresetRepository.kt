package dev.geode.data

import android.content.Context
import androidx.annotation.VisibleForTesting
import androidx.annotation.WorkerThread
import dev.geode.engine.bridge.LooksNative
import dev.geode.model.ImportLimits
import dev.geode.model.SceneParams
import dev.geode.model.StyleCatalogue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import java.io.File

/** A preset as native read it (core/viz/LookFiles): what the screens list and a look applies. */
data class Preset(
    val name: String,
    val sceneId: String,
    val attack: Float,
    val decay: Float,
    val customShader: String? = null,
    val params: SceneParams = SceneParams.DEFAULT,
    /** The modulation matrix saved with the look ("" for none); null leaves the modulation as it is. */
    val modulation: String? = null,
)

/**
 * The preset folders (files/presets and its sub-folders): bytes and
 * folders only. A preset's text both ways, every file name and the list's order are native (core/viz/LookFiles).
 */
class PresetStore(
    context: Context,
) {
    private val dir = File(context.filesDir, "presets").apply { mkdirs() }

    private var migrated = false

    /**
     * Renames files saved under older name rules, once, before the first read or write of the folder. It reads every
     * preset, so it runs on whichever thread first uses the store (the session's IO listing at start), not in the
     * constructor, which the session runs on the main thread.
     */
    @Synchronized
    private fun ensureMigrated() {
        if (migrated) return
        migrated = true
        jsonFiles().forEach { f ->
            val stem = runCatching { safeFileName(readFile(f).name) }.getOrNull() ?: return@forEach
            val target = File(f.parentFile, "$stem.json")
            if (f.nameWithoutExtension == stem || target.exists()) return@forEach
            f.renameTo(target)
        }
    }

    /** The folder of every listed preset, from one walk of the folders. */
    @WorkerThread
    fun folderByPreset(): Map<String, String> {
        ensureMigrated()
        val files = jsonFiles()
        return folderByName(dir, files, readAll(files).map { it.name })
    }

    @WorkerThread
    fun folders(): List<String> {
        ensureMigrated()
        val all =
            dir
                .walkTopDown()
                .filter { it.isDirectory && it != dir }
                .map { it.relativeTo(dir).path }
                .toList()
        return LooksNative.looksOrder(all.toTypedArray(), false).map { all[it] }
    }

    fun addFolder(path: String) {
        ensureMigrated()
        folderDir(path)
    }

    fun renameFolder(
        from: String,
        to: String,
    ) {
        ensureMigrated()
        val old = LooksNative.presetFolderName(from)
        val new = LooksNative.presetFolderName(to)
        // Neither may be blank: that names the presets folder itself.
        if (old.isNotEmpty() && new.isNotEmpty()) File(dir, old).takeIf { it.isDirectory }?.renameTo(File(dir, new))
    }

    @WorkerThread
    fun moveToFolder(
        name: String,
        folder: String,
    ) {
        ensureMigrated()
        val f = findFile(name) ?: return
        f.renameTo(File(folderDir(folder), f.name))
    }

    fun fileOf(name: String): File? {
        ensureMigrated()
        return findFile(name)
    }

    @WorkerThread
    fun list(): List<Preset> {
        ensureMigrated()
        val read = readAll(jsonFiles())
        return LooksNative.looksOrder(read.map { it.name }.toTypedArray(), false).map { read[it] }
    }

    private fun readAll(files: List<File>): List<Preset> =
        files.mapNotNull { f ->
            runCatching { readFile(f) }
                .onFailure { dev.geode.RingLog.note("PresetStore", "unreadable preset skipped: ${f.name}", it) }
                .getOrNull()
        }

    @WorkerThread
    fun save(
        preset: Preset,
        folder: String = "",
    ): Boolean {
        ensureMigrated()
        val dest = File(folderDir(folder), safeFileName(preset.name) + ".json")
        val previous = findFile(preset.name)?.takeIf { it != dest }
        val written = AtomicWrite.text(dest, toJson(preset))
        if (written) previous?.delete()
        return written
    }

    /** Deletes the preset [name]. */
    @WorkerThread
    fun delete(name: String) {
        ensureMigrated()
        findFile(name)?.delete()
    }

    private fun jsonFiles(): List<File> = dir.walkTopDown().filter { it.isFile && it.extension == "json" }.toList()

    private fun findFile(name: String): File? {
        val stem = safeFileName(name)
        return jsonFiles().firstOrNull { it.nameWithoutExtension == stem }
    }

    private fun folderDir(folder: String): File =
        if (folder.isEmpty()) dir else File(dir, LooksNative.presetFolderName(folder)).apply { mkdirs() }

    companion object {
        fun toJson(p: Preset): String =
            checkNotNull(
                LooksNative.presetWrite(
                    p.name,
                    p.sceneId,
                    p.attack,
                    p.decay,
                    p.customShader,
                    p.params.frame(),
                    p.params.customPaletteId,
                    p.modulation,
                ),
            )

        /**
         * A preset's text as native reads it; throws when it is no preset, or names a style this build does
         * not have (a look saved by a build that had one more), so callers skip it.
         */
        fun fromJson(json: String): Preset {
            val frame = FloatArray(SceneParams.FIELDS)
            val strings = arrayOfNulls<String>(5)
            val envelope = FloatArray(2)
            require(LooksNative.presetRead(json, frame, strings, envelope)) { "not a preset" }
            require(strings[1].orEmpty() in StyleCatalogue.ids) { "no such style" }
            return Preset(
                name = strings[0].orEmpty(),
                sceneId = strings[1].orEmpty(),
                attack = envelope[0],
                decay = envelope[1],
                customShader = strings[2],
                params = SceneParams.read(frame, strings[3].orEmpty()),
                modulation = strings[4],
            )
        }

        /**
         * [file] as a preset the folder lists. The folder is also what a backup restores into, so a file is held
         * to what a picked one is ([ReadCap.PRESET], [ImportLimits]) before it is read whole or its shader is
         * listed; one past either throws, and callers skip it like any other unreadable preset.
         */
        internal fun readFile(
            file: File,
            parse: (String) -> Preset = ::fromJson,
        ): Preset {
            require(file.length() <= ReadCap.PRESET.bytes) { "larger than a preset file" }
            return parse(file.readText()).also { require(ImportLimits.acceptsShader(it.customShader)) { "its shader code is too long" } }
        }

        /** Each of [names] with its file's folder under [dir]; of two files with one name the first counts, as in [fileOf]. */
        internal fun folderByName(
            dir: File,
            files: List<File>,
            names: List<String>,
        ): Map<String, String> {
            val byStem = HashMap<String, String>(files.size)
            files.forEach { f -> f.parentFile?.let { byStem.putIfAbsent(f.nameWithoutExtension, it.relativeTo(dir).path) } }
            return names.associateWith { byStem[safeFileName(it)].orEmpty() }
        }

        fun safeFileName(name: String): String = fileStem(name)

        /** Native's file stem rule (`geode_file_safe_name`); a seam for JVM tests of the other stores, which have no libgeode. */
        @VisibleForTesting
        internal var fileStem: (String) -> String = { LooksNative.fileSafeName(it) }
    }
}

data class PresetFolders(
    val folders: List<String> = emptyList(),
    val folderByPreset: Map<String, String> = emptyMap(),
) {
    fun folderOf(preset: String): String = folderByPreset[preset].orEmpty()
}

interface PresetRepository {
    val folders: StateFlow<PresetFolders>

    suspend fun list(): List<Preset>

    /** True when the file was written. */
    suspend fun save(
        preset: Preset,
        folder: String = "",
    ): Boolean

    /** Deletes the preset [name]. */
    suspend fun delete(name: String)

    suspend fun addFolder(path: String)

    suspend fun renameFolder(
        from: String,
        to: String,
    )

    suspend fun moveToFolder(
        name: String,
        folder: String,
    )

    suspend fun refreshFolders()

    fun fileOf(name: String): File?
}

class FilePresetRepository(
    private val store: PresetStore,
) : PresetRepository {
    private val _folders = MutableStateFlow(PresetFolders())
    override val folders: StateFlow<PresetFolders> = _folders.asStateFlow()

    override suspend fun list(): List<Preset> = withContext(Dispatchers.IO) { store.list() }

    override suspend fun save(
        preset: Preset,
        folder: String,
    ): Boolean {
        val written = withContext(Dispatchers.IO) { store.save(preset, folder) }
        refreshFolders()
        return written
    }

    override suspend fun delete(name: String) {
        withContext(Dispatchers.IO) { store.delete(name) }
        refreshFolders()
    }

    override suspend fun addFolder(path: String) {
        withContext(Dispatchers.IO) { store.addFolder(path) }
        refreshFolders()
    }

    override suspend fun renameFolder(
        from: String,
        to: String,
    ) {
        withContext(Dispatchers.IO) { store.renameFolder(from, to) }
        refreshFolders()
    }

    override suspend fun moveToFolder(
        name: String,
        folder: String,
    ) {
        withContext(Dispatchers.IO) { store.moveToFolder(name, folder) }
        refreshFolders()
    }

    override suspend fun refreshFolders() {
        _folders.value =
            withContext(Dispatchers.IO) {
                PresetFolders(
                    folders = store.folders(),
                    folderByPreset = store.folderByPreset(),
                )
            }
    }

    override fun fileOf(name: String): File? = store.fileOf(name)
}
