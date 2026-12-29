package dev.geode.export

import android.content.Context
import android.net.Uri
import android.system.Os
import android.text.format.Formatter
import dev.geode.R
import dev.geode.RingLog
import dev.geode.engine.bridge.ExportNative

/** The free space a video takes while it is made: on the phone, and on the card or drive it goes to. */
internal data class RoomNeeded(
    val phone: Long,
    val card: Long,
) {
    companion object {
        /**
         * For a video of [bytes] in the place of a document of [replaced] bytes. A new document (0) is written
         * directly. One that holds something, or does not say, gets the video only once it is whole
         * ([PickedOutput]), so the phone keeps a copy in its cache until then.
         */
        fun of(
            bytes: Long,
            replaced: Long?,
            onCard: Boolean,
        ): RoomNeeded {
            val copy = if (replaced == 0L) 0L else bytes
            val placed = (bytes - (replaced ?: 0L)).coerceAtLeast(0L)
            return if (onCard) RoomNeeded(copy, placed) else RoomNeeded(copy + placed, 0L)
        }
    }
}

/** Asks the storage before a long render rather than have it fail at the end. What cannot be told refuses nothing. */
internal class ExportRoom(
    private val context: Context,
) {
    /**
     * What to tell the user when a video of [bytes] has no room at [destination] (null: the Videos library), or null
     * when it fits. [scratch] is what the render writes to the phone's cache besides.
     */
    fun refusal(
        bytes: Long,
        destination: Uri?,
        scratch: Long = 0L,
    ): String? {
        val onCard = destination != null && PickedOutput.onCard(destination)
        val replaced = if (destination == null) 0L else PickedOutput.sizeOf(context.contentResolver, destination)
        val needed = RoomNeeded.of(bytes, replaced, onCard)
        return short(needed.phone + scratch, context.cacheDir.usableSpace)
            ?: destination?.takeIf { onCard }?.let { card -> freeAt(card)?.let { short(needed.card, it) } }
    }

    private fun short(
        bytes: Long,
        free: Long,
    ): String? {
        val room = ExportNative.exportRoomBytes(bytes)
        if (bytes <= 0L || room <= free) return null
        val (needs, has) = listOf(room, free).map { Formatter.formatFileSize(context, it) }
        return context.getString(R.string.export_error_no_room, needs, has)
    }

    /** What is free on the card or drive [document] is on; null when it does not say. */
    private fun freeAt(document: Uri): Long? =
        runCatching {
            context.contentResolver.openFileDescriptor(document, "r")?.use { Os.fstatvfs(it.fileDescriptor) }
        }.onFailure { RingLog.note(TAG, "the card's free space is not known", it) }
            .getOrNull()
            ?.takeIf { it.f_blocks > 0 }
            ?.let { it.f_bavail * it.f_frsize }

    private companion object {
        const val TAG = "ExportRoom"
    }
}
