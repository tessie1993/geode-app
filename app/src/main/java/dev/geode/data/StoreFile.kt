package dev.geode.data

import java.io.File
import java.io.IOException

/**
 * How large one of the app's own files may be when it is read whole. The files a backup restores hold whatever the
 * archive held, and some are read at every start, so one too large to read would stop the app each time it opens.
 * Every cap is far past what the app writes. Native bounds what the text may build (core/library/JsonRead.hpp).
 */
enum class StoreFile(
    val bytes: Long,
) {
    /** The track library, the play history and the saved session: a line for every track the user has. */
    TRACKS(48L * MIB),
    PLAYLIST(16L * MIB),
    SMART_PLAYLIST(1L * MIB),
    PALETTE(1L * MIB),
    TEMPLATE(4L * MIB),
    ;

    fun tooLarge(file: File): Boolean = file.length() > bytes

    /** [file]'s text; throws [IOException], before reading any of it, when the file is past the cap. */
    fun text(file: File): String {
        if (tooLarge(file)) throw IOException("${file.name} is larger than a ${name.lowercase()} file")
        return file.readText()
    }
}

private const val MIB = 1024L * 1024L
