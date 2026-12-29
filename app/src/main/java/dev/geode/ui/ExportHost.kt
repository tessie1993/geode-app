package dev.geode.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.data.ExportDefaults
import dev.geode.data.RenderListing
import dev.geode.data.RenderPlay
import dev.geode.data.StudioPrefsStore
import dev.geode.export.ExportAspect
import dev.geode.export.ExportCodec
import dev.geode.export.TimeOfDayDrift
import dev.geode.geodeContainer
import dev.geode.stage.StageView

private val PendingExportSaver =
    listSaver<PendingExport?, Any>(
        save = { req ->
            if (req == null) {
                emptyList()
            } else {
                listOf(
                    req.aspect.width,
                    req.aspect.height,
                    req.aspect.bitRate,
                    req.fps,
                    req.sceneId,
                    req.rangeStartMs,
                    req.rangeDurationMs,
                    req.codec.name,
                    req.play.takePath,
                    req.play.newSeed,
                    req.play.song.orEmpty(),
                )
            }
        },
        restore = { saved ->
            if (saved.isEmpty()) {
                null
            } else {
                PendingExport(
                    aspect = ExportAspect(saved[0] as Int, saved[1] as Int, saved[2] as Int),
                    fps = saved[3] as Int,
                    sceneId = saved[4] as String,
                    rangeStartMs = saved[5] as Long,
                    rangeDurationMs = saved[6] as Long,
                    codec = ExportCodec.valueOf(saved[7] as String),
                    play = RenderPlay(saved[8] as String, saved[9] as Boolean, (saved[10] as String).ifEmpty { null }),
                )
            }
        },
    )

/** [LoopRenderRequest], flattened to primitives so it survives a configuration change. */
private data class PendingLoopExport(
    val width: Int,
    val height: Int,
    val bitRate: Int,
    val codec: String,
    val fps: Int,
    val loopMs: Long,
    val crossfadeMs: Long,
    val driftHueTurns: Float,
    val driftWarmth: Float,
    val driftStops: Int,
    val audioClips: List<String>,
) {
    companion object {
        fun from(request: LoopRenderRequest): PendingLoopExport =
            PendingLoopExport(
                width = request.aspect.width,
                height = request.aspect.height,
                bitRate = request.aspect.bitRate,
                codec = request.codec.name,
                fps = request.fps,
                loopMs = request.loopMs,
                crossfadeMs = request.crossfadeMs,
                driftHueTurns = request.drift.hueTurns,
                driftWarmth = request.drift.warmth,
                driftStops = request.drift.stops,
                audioClips = request.audioClips.map { it.toString() },
            )
    }
}

private val PendingLoopExportSaver =
    listSaver<PendingLoopExport?, Any>(
        save = { req ->
            if (req == null) {
                emptyList()
            } else {
                listOf(
                    req.width,
                    req.height,
                    req.bitRate,
                    req.codec,
                    req.fps,
                    req.loopMs,
                    req.crossfadeMs,
                    req.driftHueTurns,
                    req.driftWarmth,
                    req.driftStops,
                    req.audioClips.size,
                ) + req.audioClips
            }
        },
        restore = { saved ->
            if (saved.isEmpty()) {
                null
            } else {
                val clipCount = saved[10] as Int
                PendingLoopExport(
                    width = saved[0] as Int,
                    height = saved[1] as Int,
                    bitRate = saved[2] as Int,
                    codec = saved[3] as String,
                    fps = saved[4] as Int,
                    loopMs = saved[5] as Long,
                    crossfadeMs = saved[6] as Long,
                    driftHueTurns = saved[7] as Float,
                    driftWarmth = saved[8] as Float,
                    driftStops = saved[9] as Int,
                    audioClips = (0 until clipCount).map { saved[11 + it] as String },
                )
            }
        },
    )

/**
 * Asks for POST_NOTIFICATIONS once, right as the first render starts, with one rationale dialog
 * first. On API 33+ a render's progress notification (ExportService, foreground since it must
 * survive the Activity going away) is silently suppressed for anyone who has never granted it, and
 * nothing else in the app asks unless audio capture is turned on. The render proceeds either way.
 * Returns the ask; the rationale dialog is drawn where this is called.
 */
@Composable
internal fun rememberRenderNotificationAsk(): () -> Unit =
    rememberNotificationAsk(R.string.export_notification_permission_title, R.string.export_notification_permission_body)

/**
 * Asks once per screen for the notification permission behind [body]; once Android stops showing
 * its dialog, the same rationale offers the app's Settings page instead.
 */
@Composable
internal fun rememberNotificationAsk(
    @StringRes title: Int,
    @StringRes body: Int,
): () -> Unit {
    var asked by rememberSaveable { mutableStateOf(false) }
    var rationaleVisible by rememberSaveable { mutableStateOf(false) }
    val permission = rememberPermissionRequest(android.Manifest.permission.POST_NOTIFICATIONS)
    if (rationaleVisible) {
        val settings = permission.status == PermissionStatus.PERMANENTLY_DENIED
        PermissionRationales.Shown()
        AlertDialog(
            onDismissRequest = { rationaleVisible = false },
            title = { Text(stringResource(title)) },
            text = { Text(stringResource(body)) },
            confirmButton = {
                TextButton(
                    onClick = {
                        rationaleVisible = false
                        permission.request()
                    },
                ) { Text(stringResource(if (settings) R.string.permission_open_settings else R.string.action_ok)) }
            },
            dismissButton = {
                TextButton(onClick = { rationaleVisible = false }) {
                    Text(stringResource(R.string.export_notification_permission_skip))
                }
            },
        )
    }
    return {
        if (!asked && !permission.granted) {
            asked = true
            rationaleVisible = true
        }
    }
}

/**
 * Starts one visualizer export of the current track through [PlayerViewModel.startExport] (which
 * holds the Pro gates). Passing true first asks where to save; otherwise the render is saved into
 * the Videos library without asking. [onStartTried] runs once the start was tried, or once the
 * folder picker came back with no folder, so the caller can tell a render that started from one
 * that did not.
 */
@Composable
internal fun rememberVisualizerExport(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    onStartTried: () -> Unit = {},
): (PendingExport, Boolean) -> Unit {
    val askNotifications = rememberRenderNotificationAsk()
    val context = LocalContext.current
    var pendingExport by rememberSaveable(stateSaver = PendingExportSaver) {
        mutableStateOf<PendingExport?>(null)
    }
    val start: (PendingExport, Uri?) -> Unit = { req, dest ->
        viewModel.startExport(
            req.aspect,
            req.fps,
            visualizerView.stage.exportSceneFactory(req.sceneId, req.play),
            destination = dest,
            range = req.range,
            codec = req.codec,
        )
    }
    val destinationPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("video/mp4")) { dest ->
            val req = pendingExport
            pendingExport = null
            if (dest != null && req != null) start(req, dest)
            onStartTried()
        }
    return { req, toFolder ->
        askNotifications()
        if (toFolder) {
            pendingExport = req
            if (!destinationPicker.launchPicker(context, "beatrealms_${System.currentTimeMillis()}.mp4")) {
                pendingExport = null
                onStartTried()
            }
        } else {
            start(req, null)
            onStartTried()
        }
    }
}

/**
 * The loop render sheet, opened from Studio › Render. A loop render already under way, finished
 * or failed reopens onto its own state; the standard export lives on the Render page itself.
 * [options] are the shape, size, frames and codec that page shows.
 */
@Composable
fun ExportHost(
    viewModel: PlayerViewModel,
    visualizerView: StageView,
    options: ExportDefaults,
    onDismiss: () -> Unit,
) {
    val studioViewModel: StudioViewModel = geodeViewModel()
    val viz by viewModel.vizState.collectAsStateWithLifecycle()
    val loop by studioViewModel.loopState.collectAsStateWithLifecycle()
    val player by viewModel.uiState.collectAsStateWithLifecycle()
    val askNotifications = rememberRenderNotificationAsk()
    val context = LocalContext.current
    // Right after a start: a loop is listed in My videos and its end said as any render's is.
    val startTried = {
        val listed = StudioPrefsStore(context.geodeContainer.prefsFiles.general).renderListing() != RenderListing.NEVER
        val track = studioViewModel.currentTrack(viewModel.uiState.value.title)
        studioViewModel.loopStartTried(track.takeIf { listed }, viz.sceneId)
    }
    var pendingLoopExport by rememberSaveable(stateSaver = PendingLoopExportSaver) {
        mutableStateOf<PendingLoopExport?>(null)
    }
    val loopDestinationPicker =
        rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("video/mp4")) { dest ->
            val req = pendingLoopExport
            pendingLoopExport = null
            if (dest != null && req != null) {
                viewModel.startLoopRender(
                    ExportAspect(req.width, req.height, req.bitRate),
                    ExportCodec.valueOf(req.codec),
                    req.fps,
                    visualizerView.stage.exportSceneFactory(viz.sceneId),
                    req.loopMs,
                    req.crossfadeMs,
                    TimeOfDayDrift(req.driftHueTurns, req.driftWarmth, req.driftStops),
                    req.audioClips.map { Uri.parse(it) },
                    destination = dest,
                )
                startTried()
            }
        }
    LoopRenderSheet(
        state = loop,
        options = options,
        hasSong = player.hasMedia,
        onStart = { req ->
            askNotifications()
            viewModel.startLoopRender(
                req.aspect,
                req.codec,
                req.fps,
                visualizerView.stage.exportSceneFactory(viz.sceneId),
                req.loopMs,
                req.crossfadeMs,
                req.drift,
                req.audioClips,
            )
            startTried()
        },
        onStartToDestination = { req ->
            // Asked first: the picker makes the file, and a locked render would leave it empty in the user's folder.
            if (viewModel.loopRenderAllowed(req.aspect, req.fps)) {
                askNotifications()
                pendingLoopExport = PendingLoopExport.from(req)
                val opened = loopDestinationPicker.launchPicker(context, "beatrealms_loop_${System.currentTimeMillis()}.mp4")
                if (!opened) pendingLoopExport = null
            }
        },
        onCancel = studioViewModel::cancelLoopRender,
        onDismiss = {
            studioViewModel.clearLoopResult()
            onDismiss()
        },
    )
}
