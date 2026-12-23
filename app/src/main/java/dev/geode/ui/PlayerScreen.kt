package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.outlined.Computer
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.audio.CaptureEnd
import dev.geode.geodeContainer
import dev.geode.model.QueueUiState
import dev.geode.model.TourSpot
import dev.geode.pro.ProFeature
import dev.geode.ui.cast.CastButton
import dev.geode.ui.cast.ComputerLinkDoor
import dev.geode.ui.cast.LinkDoor
import dev.geode.ui.cast.running
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.tour.tourTarget
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * The Player: the live visual with the song under it ([PlayerFace] draws it). This reads the app's state for it and
 * holds what opens over it, the queue and the menu. [stage] marks where the shell lays the live visual.
 */
@Composable
internal fun PlayerScreen(
    viewModel: PlayerViewModel,
    stage: Modifier,
    onOpenSearch: () -> Unit,
    onFullScreen: () -> Unit,
    onOpenSettings: () -> Unit,
    // Null where the library is already on screen beside the Player: the button would go nowhere.
    onOpenLibrary: (() -> Unit)?,
    showTimeLeft: Boolean = false,
    showAbLoop: Boolean = true,
) {
    val context = LocalContext.current
    val state by viewModel.uiState.collectAsStateWithLifecycle()
    // Not delegated: only the seek bar and the clock read .value, so a tick recomposes just those.
    val position = viewModel.positionMs.collectAsStateWithLifecycle()
    val viz = viewModel.vizState.collectAsStateWithLifecycle()
    val mic by viewModel.micState.collectAsStateWithLifecycle()
    val external by viewModel.externalAudio.collectAsStateWithLifecycle()
    val abLoop by viewModel.abLoop.collectAsStateWithLifecycle()
    val queue by viewModel.queue.collectAsStateWithLifecycle()
    val favourites by viewModel.favourites.collectAsStateWithLifecycle()
    val studio: StudioViewModel = geodeViewModel()
    val record by studio.recordState.collectAsStateWithLifecycle()
    val gate by viewModel.gate.collectAsStateWithLifecycle()
    val visuals: VisualsViewModel = geodeViewModel()
    val director = remember(context) { context.geodeContainer.autoDirector }
    // Read only by its tile, so an analysis counting up recomposes nothing else.
    val directorStatus = rememberDirectorStatus(viewModel)
    // Derived: only a change of scene recomposes, not every parameter tick.
    val sceneId by remember { derivedStateOf { viz.value.sceneId } }
    // The whole queue: reorder, remove, save as a playlist.
    var queueSheet by rememberSaveable { mutableStateOf(false) }
    // The mic is a layer over playback: with a track loaded the screen stays the track's.
    val roomOnly = mic.active && !state.hasMedia && !external.active
    val hasSource = external.active || roomOnly || state.hasMedia
    val face =
        playerFaceState(state, external, roomOnly).copy(
            styleName = remember(sceneId) { sceneDisplayLabel(sceneId) },
            favourite = state.trackUri?.takeIf { state.hasMedia && !external.active }?.let { it in favourites },
            loop = abLoop,
            showLoop = showAbLoop,
            showTimeLeft = showTimeLeft,
            recordingSince = record.since,
            recordLocked = !gate.allows(ProFeature.STUDIO),
            parts = rememberSongOutline(state.trackUri.takeUnless { external.active })?.parts.orEmpty(),
        )
    val basicsOnly = { !viewModel.gate.value.allows(ProFeature.ADVANCED_CUSTOMIZATION) }
    val trackUri = state.trackUri
    val recording = record.recording
    val actions =
        remember(viewModel, trackUri, recording, onFullScreen) {
            PlayerFaceActions(
                onFullScreen = onFullScreen,
                onStep = { step -> stepStageStyle(viewModel, viewModel.gate.value, step) },
                onFavourite = { trackUri?.let(viewModel::toggleFavourite) },
                onSeek = viewModel::seekTo,
                onLoop = viewModel::cycleAbLoop,
                onShuffle = viewModel::toggleShuffle,
                onPrevious = viewModel::previous,
                onPlayPause = viewModel::togglePlayPause,
                onNext = viewModel::next,
                onRepeat = viewModel::cycleRepeatMode,
                onQueue = { queueSheet = true },
                onRandomLook = { visuals.randomizeEverything(basicsOnly = basicsOnly()) },
                onRecord = { if (recording) studio.stopRecording() else studio.startRecording() },
                onDirector = director::setEnabled,
            )
        }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        PlayerFace(
            state = face,
            positionMs = { position.value },
            actions = actions,
            stage = stage.tourTarget(TourSpot.PLAYER_VISUAL),
            director = { directorStatus.value },
            // Beside each other where both get a usable half: a tablet, a phone on its side.
            wide = maxWidth > maxHeight && maxWidth >= WIDE_MIN_WIDTH,
            corner = {
                Box(Modifier.size(GeodeSpacing.TouchTarget).background(OverVisualFill, CircleShape), contentAlignment = Alignment.Center) {
                    CastButton()
                }
            },
            menu = { PlayerMenu(viewModel, mic.active, external.active, onOpenSearch, onOpenSettings) },
            notice =
                when {
                    external.active -> {
                        { CaptureNote(viewModel, external.sessionUnreadable) }
                    }
                    !hasSource -> {
                        { NothingPlaying(viewModel, onOpenLibrary) }
                    }
                    else -> null
                },
        )
    }
    if (queueSheet) {
        QueueSheet(viewModel, queue, favourites, onDismiss = { queueSheet = false })
    }
}

/** What the title, the line under it and the transport say for the sound source there is. */
@Composable
private fun playerFaceState(
    state: PlayerUiState,
    external: ExternalAudioState,
    roomOnly: Boolean,
): PlayerFaceState {
    val foreign = external.active
    val track = external.nowPlaying?.takeIf { it.title.isNotBlank() }
    // The transport drives the other app while it is the sound source (PlayerViewModel.next and its twins): each
    // button as its session allows, all off while that session cannot be read; never the paused player then.
    val controls = external.driven?.controls
    return PlayerFaceState(
        styleName = "",
        title =
            when {
                foreign -> track?.title ?: stringResource(R.string.title_whatever_is_playing)
                roomOnly -> stringResource(R.string.title_the_room)
                state.hasMedia -> state.title ?: stringResource(R.string.title_untitled)
                else -> stringResource(R.string.title_pick_something)
            },
        subtitle =
            when {
                external.refusedByApp ->
                    stringResource(
                        R.string.subtitle_capture_refused,
                        external.refusingApp ?: stringResource(R.string.subtitle_capture_refused_unknown_app),
                    )
                external.ended == CaptureEnd.SCREEN_LOCKED -> stringResource(R.string.subtitle_capture_ended_locked)
                external.ended != null -> stringResource(R.string.subtitle_capture_ended)
                foreign && external.hearingSilence -> stringResource(R.string.subtitle_capture_silent)
                foreign ->
                    listOfNotNull(track?.artist?.ifBlank { null }, external.nowPlaying?.appLabel)
                        .joinToString(" · ")
                        .ifEmpty { stringResource(R.string.subtitle_captured_from_another_app) }
                roomOnly -> stringResource(R.string.subtitle_microphone_hears)
                state.hasMedia ->
                    state.artist?.takeIf { it.isNotBlank() } ?: stringResource(R.string.subtitle_unknown_artist)
                else -> stringResource(R.string.subtitle_nothing_playing)
            },
        tone =
            when {
                external.refusedByApp -> LineTone.ERROR
                external.ended != null -> LineTone.NOTICE
                else -> LineTone.QUIET
            },
        playing = external.driven?.playing ?: state.isPlaying,
        canPlayPause = if (foreign) controls?.playPause == true else state.hasMedia,
        canPrevious = if (foreign) controls?.previous == true else state.hasMedia,
        canNext = if (foreign) controls?.next == true else state.hasMedia,
        // A track that cannot be sought shows no length, so the bar draws no playhead to drag.
        durationMs = if (foreign) external.driven?.durationMs?.takeIf { controls?.seek == true } ?: 0L else state.durationMs,
        shuffle = state.shuffle,
        repeatMode = state.repeatMode,
        canLoop = state.hasMedia && !foreign,
    )
}

/** Listening to another app: how to stop, and, without notification access, why it cannot be named or driven. */
@Composable
private fun CaptureNote(
    viewModel: PlayerViewModel,
    unreadable: Boolean,
) {
    val context = LocalContext.current
    Column(Modifier.fillMaxWidth().padding(horizontal = ScreenMargin)) {
        if (unreadable) {
            Text(
                stringResource(R.string.ext_session_unreadable),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Actions {
            FilledTonalButton(onClick = viewModel::stopExternalAudio) { Text(stringResource(R.string.action_stop_capture)) }
            if (unreadable) {
                TextButton(onClick = { viewModel.openNotificationAccess(context) }) {
                    Text(stringResource(R.string.ext_allow_reading))
                }
            }
        }
    }
}

/**
 * Whether anything was ever played; null until that is known. Read off the main thread, because the first read waits
 * for the history's file, and saved, so coming back to the Player does not swap its buttons a moment later.
 */
@Composable
private fun rememberHasHistory(viewModel: PlayerViewModel): Boolean? {
    val tick by viewModel.historyTick.collectAsStateWithLifecycle()
    var any by rememberSaveable { mutableStateOf<Boolean?>(null) }
    LaunchedEffect(tick) { any = withContext(Dispatchers.IO) { viewModel.recentlyPlayed().isNotEmpty() } }
    return any
}

@Composable
private fun NothingPlaying(
    viewModel: PlayerViewModel,
    onOpenLibrary: (() -> Unit)?,
) {
    val listen = rememberListenStart(viewModel)
    NothingPlayingActions(
        hasHistory = rememberHasHistory(viewModel),
        onResume = viewModel::resumeLastPlayed,
        onChooseSong = onOpenLibrary,
        onListenToApp = listen.toApp,
        onListenToMic = listen.toMic,
    )
}

/**
 * The way to a first sound. Before anything was ever played ([hasHistory] false) that is choosing a song, filled, with
 * listening to the room or another app beside it; afterwards it is resuming, and choosing a song beside that. While
 * [hasHistory] is not known the row keeps its height and offers nothing, rather than a button that then changes.
 * [onChooseSong] is null where the library is on screen already.
 */
@Composable
internal fun NothingPlayingActions(
    hasHistory: Boolean?,
    onResume: () -> Unit,
    onChooseSong: (() -> Unit)?,
    onListenToApp: () -> Unit,
    onListenToMic: () -> Unit,
) {
    Box(Modifier.padding(horizontal = ScreenMargin)) {
        Actions {
            when (hasHistory) {
                null -> Spacer(Modifier.height(GeodeSpacing.TouchTarget))
                true -> {
                    Button(onClick = onResume) { Text(stringResource(R.string.action_resume_last_played)) }
                    onChooseSong?.let { FilledTonalButton(onClick = it) { Text(stringResource(R.string.player_choose_song)) } }
                }
                false -> {
                    onChooseSong?.let { Button(onClick = it) { Text(stringResource(R.string.player_choose_song)) } }
                    ListenButton(onListenToApp, onListenToMic)
                }
            }
        }
    }
}

/** The sound that is not a song of the app's: another app or the microphone, in the words the empty library uses. */
@Composable
private fun ListenButton(
    onListenToApp: () -> Unit,
    onListenToMic: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val pick = { action: () -> Unit ->
        open = false
        action()
    }
    Box {
        FilledTonalButton(onClick = { open = true }) { Text(stringResource(R.string.library_empty_listen)) }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            MenuLine(Icons.Filled.Apps, stringResource(R.string.library_empty_listen_app)) { pick(onListenToApp) }
            MenuLine(Icons.Filled.Mic, stringResource(R.string.library_empty_listen_mic)) { pick(onListenToMic) }
        }
    }
}

/** Starts listening, with the permission or the consent each source needs first. */
private class ListenStart(
    val toMic: () -> Unit,
    val toApp: () -> Unit,
)

@Composable
private fun rememberListenStart(viewModel: PlayerViewModel): ListenStart {
    // Once Android stops showing the dialog, request() opens the app's Settings page instead, so
    // the item never silently does nothing.
    val micPermission =
        rememberPermissionRequest(android.Manifest.permission.RECORD_AUDIO) { viewModel.setMicEnabled(true) }
    val capture = rememberExternalCaptureLauncher(viewModel)
    return ListenStart(
        toMic = { if (viewModel.hasMicPermission()) viewModel.setMicEnabled(true) else micPermission.request() },
        toApp = { capture.start() },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Actions(content: @Composable () -> Unit) {
    FlowRow(Modifier.padding(vertical = GeodeSpacing.XS), horizontalArrangement = Arrangement.spacedBy(GeodeSpacing.S)) { content() }
}

/** Everything the Player can do that is not on it: search, the other sound sources, sharing, the sleep timer, Settings. */
@Composable
private fun PlayerMenu(
    viewModel: PlayerViewModel,
    micActive: Boolean,
    capturing: Boolean,
    onOpenSearch: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    var open by remember { mutableStateOf(false) }
    val sleep = viewModel.sleepTimerRemainingMs.collectAsStateWithLifecycle()
    // Derived: only running or stopped recomposes, not every timer tick.
    val sleeping by remember { derivedStateOf { sleep.value != null } }
    val canShuffle = rememberHasHistory(viewModel) == true
    val listen = rememberListenStart(viewModel)
    val display = rememberConnectedDisplayControl()
    val pick = { action: () -> Unit ->
        open = false
        action()
    }
    // Outside the menu: the share's sheet stays up once the menu has closed.
    ComputerLinkDoor { door: LinkDoor ->
        Box {
            OverVisualButton(LineIcon.MORE, stringResource(R.string.action_more), { open = true })
            DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
                MenuLine(LineIcon.SEARCH.vector, stringResource(R.string.action_search)) { pick(onOpenSearch) }
                MenuLine(
                    Icons.Filled.Mic,
                    stringResource(if (micActive) R.string.quick_room_on else R.string.source_live_input),
                    on = micActive,
                ) { pick { if (micActive) viewModel.setMicEnabled(false) else listen.toMic() } }
                MenuLine(
                    Icons.Filled.Apps,
                    stringResource(if (capturing) R.string.quick_capturing else R.string.source_other_apps),
                    on = capturing,
                ) { pick { if (capturing) viewModel.stopExternalAudio() else listen.toApp() } }
                // Share to PC: the browser link and its sheet.
                MenuLine(
                    if (door.link.running) Icons.Filled.Computer else Icons.Outlined.Computer,
                    stringResource(if (door.link.running) R.string.quick_pc_on else R.string.link_button),
                    on = door.link.running,
                ) { pick(door.tap) }
                // A connected display (HDMI, USB-C, a wireless display): only while one is there.
                display.display?.let { connected ->
                    MenuLine(Icons.Filled.Tv, stringResource(display.actionRes, connected.name), on = display.on) { pick(display.toggle) }
                }
                MenuLine(
                    Icons.Filled.Bedtime,
                    stringResource(if (sleeping) R.string.quick_sleep_on else R.string.quick_sleep_30m),
                    on = sleeping,
                ) { pick { if (sleeping) viewModel.cancelSleepTimer() else viewModel.startSleepTimer(SLEEP_MINUTES) } }
                MenuLine(LineIcon.SHUFFLE.vector, stringResource(R.string.quick_shuffle_all), enabled = canShuffle) {
                    pick(viewModel::shuffleAllHistory)
                }
                MenuLine(Icons.Filled.Settings, stringResource(R.string.nav_settings)) { pick(onOpenSettings) }
            }
        }
    }
}

/** One line of a screen's ⋮ menu, lit while what it names is on. Without an [icon] it lines up with those that have one. */
@Composable
internal fun MenuLine(
    icon: ImageVector?,
    label: String,
    on: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val tint = if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
    val state = stringResource(R.string.a11y_state_on)
    DropdownMenuItem(
        text = { Text(label, color = if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface) },
        onClick = onClick,
        modifier = Modifier.semantics { if (on) stateDescription = state },
        leadingIcon = { if (icon != null) Icon(icon, null, Modifier.size(22.dp), tint = tint) else Spacer(Modifier.size(22.dp)) },
        enabled = enabled,
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun QueueSheet(
    viewModel: PlayerViewModel,
    queue: QueueUiState,
    favourites: Set<String>,
    onDismiss: () -> Unit,
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        QueuePanel(
            queue = queue,
            favourites = favourites,
            onPlayIndex = viewModel::playQueueIndex,
            onMoveUp = { viewModel.moveQueueItem(it, it - 1) },
            onRemove = viewModel::removeQueueItem,
            modifier = Modifier.fillMaxWidth().fillMaxHeight(QUEUE_SHEET_HEIGHT),
        )
    }
}

private const val QUEUE_SHEET_HEIGHT = 0.85f
private const val SLEEP_MINUTES = 30

/** The least width that gives the visual and the song two usable halves side by side. */
private val WIDE_MIN_WIDTH = 520.dp

internal fun formatClock(ms: Long): String {
    val total = (ms / 1000).coerceAtLeast(0)
    val hours = total / 3600
    val minutes = (total % 3600) / 60
    val seconds = total % 60
    return if (hours > 0) "%d:%02d:%02d".format(hours, minutes, seconds) else "%d:%02d".format(minutes, seconds)
}

/** Settings › Look's "Show time left": what is left of the track after a minus sign; an unknown length reads 0:00. */
internal fun formatTimeLeft(
    positionMs: Long,
    durationMs: Long,
): String = if (durationMs <= 0) formatClock(0) else "\u2212" + formatClock(durationMs - positionMs)
