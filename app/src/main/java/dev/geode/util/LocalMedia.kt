package dev.geode.util

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import java.io.IOException

/**
 * Media the app opens is on the device. A track's or a clip's address can come out of a restored backup, and Android's
 * readers fetch an `http` one, which would tell a server of the file maker's choice that this user opened it.
 */
object LocalMedia {
    // Null is a plain path. A name not listed here (http, https, rtsp, udp, whatever a library learns next) is not opened.
    private val SCHEMES = setOf(null, "content", "file", "android.resource")

    fun isLocal(scheme: String?): Boolean = scheme in SCHEMES

    /** [uri] itself; throws [IOException] when it is not on this device. */
    fun require(uri: Uri): Uri = if (isLocal(uri.scheme)) uri else throw IOException("not a file on this device: ${uri.scheme}")
}

/** [MediaMetadataRetriever.setDataSource] for a file on this device; throws [IOException] for any other address. */
fun MediaMetadataRetriever.setLocalSource(
    context: Context,
    uri: Uri,
) = setDataSource(context, LocalMedia.require(uri))
