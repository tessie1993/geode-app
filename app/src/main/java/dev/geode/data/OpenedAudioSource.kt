package dev.geode.data

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.CancellationSignal
import android.os.Process
import android.provider.OpenableColumns
import dev.geode.model.OpenedAudio
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.Semaphore

/**
 * The platform checks for an audio file another app opened ([OpenedAudio]), main-safe: each call hops
 * to [io] itself. It reads no byte of the file; the player streams it from the uri on its own threads.
 *
 * The display-name query goes to the sender's provider, which may never answer, so it runs through
 * [names]: outside the caller's scope, cancelled and given up after [NAME_TIMEOUT_MS], and never more
 * than [NAME_LOOKUPS] at once, so providers that hang cost that many parked IO threads at most, never
 * the main thread or the play.
 */
class OpenedAudioSource(
    private val context: Context,
    private val io: CoroutineDispatcher,
) {
    sealed interface Inspection {
        data object Refused : Inspection

        /** [name] is already sanitised; null when the provider gave none in time. */
        data class Playable(
            val name: String?,
        ) : Inspection
    }

    private val names = BoundedLookups(CoroutineScope(SupervisorJob() + io), NAME_LOOKUPS, NAME_TIMEOUT_MS)

    /**
     * [readGrantDelivered] is whether the intent that carried [uri] had `FLAG_GRANT_READ_URI_PERMISSION`.
     * The system refuses to deliver that flag from a sender that cannot read the uri itself, so it is
     * the proof the sender could; without it the app's own media permission would open, on the
     * sender's word, a file the sender has no access to.
     */
    suspend fun inspect(
        uri: Uri,
        readGrantDelivered: Boolean,
    ): Inspection {
        if (!readGrantDelivered || withContext(io) { refusesSentUri(context, uri) }) return Inspection.Refused
        val signal = CancellationSignal()
        val raw = names.lookup(signal::cancel) { displayName(uri, signal) }
        return Inspection.Playable(OpenedAudio.displayName(raw))
    }

    private fun displayName(
        uri: Uri,
        signal: CancellationSignal,
    ): String? =
        runCatching {
            context.contentResolver
                .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null, signal)
                ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        }.getOrNull()

    private companion object {
        const val NAME_TIMEOUT_MS = 2_000L
        const val NAME_LOOKUPS = 2
    }
}

/**
 * Blocking lookups against another app's provider, which answers when it likes or never. Each runs in
 * [scope], is asked to stop ([lookup]'s `cancel`) and given up after [timeoutMs] or when the caller
 * is cancelled, and at most [limit] are in flight: cancelling does not always interrupt a binder
 * call, so a lookup holds its place until its call really returns, and one asked for with every
 * place taken is not started and answers null.
 */
internal class BoundedLookups(
    private val scope: CoroutineScope,
    limit: Int,
    private val timeoutMs: Long,
) {
    private val places = Semaphore(limit)

    suspend fun <T : Any> lookup(
        cancel: () -> Unit,
        block: () -> T?,
    ): T? {
        if (!places.tryAcquire()) return null
        // ATOMIC: the body runs even when cancelled before it starts, so the place is always given back.
        val running =
            scope.async(start = CoroutineStart.ATOMIC) {
                try {
                    block()
                } finally {
                    places.release()
                }
            }
        try {
            return withTimeoutOrNull(timeoutMs) { running.await() }
        } finally {
            if (!running.isCompleted) {
                cancel()
                running.cancel()
            }
        }
    }
}

/**
 * The checks of "Abuse based on untrusted content:// URI" (developer.android.com, ContentResolver risks)
 * for a uri another app handed over: used for opened audio, so it cannot
 * be steered at the app's own providers or at a uri nobody granted. Blocking: call it off the main thread.
 */
internal fun refusesSentUri(
    context: Context,
    uri: Uri,
): Boolean {
    val authority = uri.authority
    val provider =
        authority?.let {
            runCatching { context.packageManager.resolveContentProvider(it, PackageManager.ComponentInfoFlags.of(0L)) }
                .getOrNull()
        }
    val granted =
        runCatching {
            context.checkUriPermission(uri, Process.myPid(), Process.myUid(), Intent.FLAG_GRANT_READ_URI_PERMISSION) ==
                PackageManager.PERMISSION_GRANTED
        }.getOrDefault(false)
    return OpenedAudio.refuses(uri.scheme, authority, context.packageName, provider?.packageName, granted)
}
