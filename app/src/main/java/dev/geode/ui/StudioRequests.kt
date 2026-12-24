package dev.geode.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import dev.geode.export.RenderEndNotice

/** Where a finished render's "Open" goes. */
internal sealed interface StudioRequest {
    data object MyVideos : StudioRequest

    /** Studio › Render, where a failed render is explained and started again. */
    data object Render : StudioRequest

    /** The file itself, for a video My videos does not list. Only the app's own render, never one an intent names. */
    data class Play(
        val video: Uri,
    ) : StudioRequest
}

/** What [StudioRequested] opens next, asked for from outside the shell. Process-wide like [OpenedAudioInbox]. */
internal object StudioInbox {
    var request by mutableStateOf<StudioRequest?>(null)
}

/** Opens what [StudioInbox] holds, once. */
@Composable
internal fun StudioRequested(appState: GeodeAppState) {
    val request = StudioInbox.request ?: return
    val context = LocalContext.current
    LaunchedEffect(request) {
        StudioInbox.request = null
        when (request) {
            StudioRequest.MyVideos -> appState.openMyVideos()
            StudioRequest.Render -> appState.openStudioRender()
            is StudioRequest.Play -> context.viewVideo(request.video)
        }
    }
}

/**
 * A tap on [RenderEndNotice]'s notification. Called from both `onCreate` and `onNewIntent`; the action is consumed, and
 * one replayed from Recents is dropped, so an old notification does not open Studio again.
 */
internal fun receiveStudioRequest(intent: Intent?) {
    if (intent == null) return
    val request =
        when (intent.action) {
            RenderEndNotice.ACTION_MY_VIDEOS -> StudioRequest.MyVideos
            RenderEndNotice.ACTION_STUDIO_RENDER -> StudioRequest.Render
            else -> return
        }
    intent.action = Intent.ACTION_MAIN
    if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0) StudioInbox.request = request
}
