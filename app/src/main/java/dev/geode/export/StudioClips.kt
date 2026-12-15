package dev.geode.export

import android.content.Context
import android.net.Uri
import androidx.annotation.WorkerThread
import dev.geode.data.AtomicWrite
import dev.geode.data.EditorProjectJson
import dev.geode.data.EditorProjectStore
import java.io.File

/**
 * The finished files My videos lists, and which of them the app made. A project lists its renders by URI, and a
 * project folder can come from a backup, so a listed URI alone proves nothing: it may name any document or
 * library row the app happens to hold a grant for. Only a URI noted here when the app itself added the render
 * ([created]) is deleted, played or shared; for any other, My videos drops the entry and leaves the file alone.
 *
 * One URI per line in `no_backup/render-outputs`, outside every backup. The first use notes what the projects
 * list at that moment ([seedFrom]), which is before any restore: a restore seeds first.
 */
object StudioClips {
    private const val FILE = "render-outputs"
    private val LOCK = Any()

    /** Notes [uri] as a file the app just wrote and listed. */
    @WorkerThread
    fun created(
        context: Context,
        uri: String,
    ) = synchronized(LOCK) {
        if (uri.lines().size == 1) write(context, read(context) + uri)
    }

    @WorkerThread
    fun isAppCreated(
        context: Context,
        uri: String,
    ): Boolean = synchronized(LOCK) { uri in read(context) }

    /** Makes sure the renders listed now are noted, once; a no-op ever after. */
    @WorkerThread
    fun seedFrom(context: Context) {
        synchronized(LOCK) { read(context) }
    }

    /** Deletes a render's file when it is the app's own; false (and nothing touched) for any other URI. */
    @WorkerThread
    fun delete(
        context: Context,
        uri: String,
    ): Boolean {
        if (!isAppCreated(context, uri)) return false
        val deleted = runCatching { context.contentResolver.delete(Uri.parse(uri), null, null) > 0 }.getOrDefault(false)
        if (deleted) synchronized(LOCK) { write(context, read(context) - uri) }
        return deleted
    }

    private fun file(context: Context): File = File(context.noBackupFilesDir, FILE)

    private fun read(context: Context): Set<String> {
        val file = file(context)
        if (file.isFile) return runCatching { file.readLines().filterTo(LinkedHashSet()) { it.isNotEmpty() } }.getOrDefault(emptySet())
        return listed(File(context.filesDir, EditorProjectStore.PROJECTS_DIR)).also { write(context, it) }
    }

    // Written even when empty: the file's existence is what says the seed has run.
    private fun write(
        context: Context,
        uris: Set<String>,
    ) {
        AtomicWrite.text(file(context), uris.joinToString("\n"))
    }

    /** Every render the project folders under [projectsDir] list, read without native. */
    internal fun listed(projectsDir: File): Set<String> =
        projectsDir
            .listFiles { f -> f.isDirectory }
            .orEmpty()
            .flatMapTo(LinkedHashSet()) { folder ->
                runCatching { EditorProjectJson.renderUris(File(folder, EditorProjectStore.PROJECT_FILE)) }
                    .getOrDefault(emptyList())
                    .filter { it.isNotEmpty() && it.lines().size == 1 }
            }
}
