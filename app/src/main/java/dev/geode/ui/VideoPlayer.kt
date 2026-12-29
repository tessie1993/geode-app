package dev.geode.ui

import android.content.Context
import android.net.Uri
import android.view.KeyEvent
import android.view.View
import android.view.accessibility.AccessibilityManager
import androidx.annotation.OptIn
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.keepScreenOn
import androidx.compose.ui.platform.LocalAccessibilityManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.LifecycleStartEffect
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.compose.ContentFrame
import androidx.media3.ui.compose.SURFACE_TYPE_TEXTURE_VIEW
import androidx.media3.ui.compose.state.rememberErrorState
import androidx.media3.ui.compose.state.rememberPlayPauseButtonState
import androidx.media3.ui.compose.state.rememberProgressStateWithTickInterval
import dev.geode.R
import dev.geode.playback.localFilesOnly
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LocalGeodeMotion
import dev.geode.ui.theme.LocalTelevision
import kotlinx.coroutines.delay

/**
 * One finished video over the whole app, in a window of its own, so it covers whatever opened it and Back closes it.
 *
 * It has its own player, never the app's: the music's queue, its MediaSession and the live stage stay as they are.
 * [onPlaying] is told each time the video starts to play, for the caller to pause the music; nothing starts it again.
 * The player lives while the app is on screen. Away from it the decoder is given back, and the video waits, paused, where
 * it was; only an Activity made anew (another language, a new text size) plays on.
 */
@OptIn(UnstableApi::class)
@Composable
internal fun VideoPlayerDialog(
    video: Uri,
    title: String?,
    onPlaying: () -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val started by rememberUpdatedState(onPlaying)
    var player by remember { mutableStateOf<ExoPlayer?>(null) }
    var positionMs by rememberSaveable(video) { mutableLongStateOf(0L) }
    var plays by rememberSaveable(video) { mutableStateOf(true) }
    // Out here and not in the Dialog, so the start and stop it follows are the Activity's.
    LifecycleStartEffect(video) {
        val opened = videoPlayer(context) { started() }
        opened.setMediaItem(MediaItem.fromUri(video), positionMs)
        opened.playWhenReady = plays
        opened.prepare()
        player = opened
        onStopOrDispose {
            positionMs = opened.currentPosition
            plays = opened.playWhenReady && context.findActivity()?.isChangingConfigurations == true
            player = null
            // In this order, as BootIntro does: released with its surface attached, the decoder posts to a dead thread.
            opened.clearVideoSurface()
            opened.stop()
            opened.release()
        }
    }
    val button = rememberPlayPauseButtonState(player)
    val progress = rememberProgressStateWithTickInterval(player, TICK_MS)
    val failure = rememberErrorState(player)
    val name = title?.takeIf { it.isNotBlank() } ?: stringResource(R.string.video_player_title)
    Dialog(
        onDismissRequest = onClose,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false, windowTitle = name),
    ) {
        VideoPlayerFace(
            title = name,
            playing = !button.showPlay,
            problem = failure.error?.let(::videoProblem),
            positionMs = { progress.currentPositionMs },
            durationMs = progress.durationMs.coerceAtLeast(0L),
            onPlayPause = button::onClick,
            onSeek = { share -> player?.let { it.seekTo((it.duration.coerceAtLeast(0L) * share).toLong()) } },
            onOpenElsewhere = {
                player?.pause()
                context.viewVideo(video)
            },
            onClose = onClose,
        ) {
            // A TextureView: a second SurfaceView would share the place under the window with the live stage's.
            ContentFrame(player, Modifier.fillMaxSize(), surfaceType = SURFACE_TYPE_TEXTURE_VIEW)
        }
    }
}

/** Asks for the audio focus like any video app, so another app's sound stops too. */
@OptIn(UnstableApi::class)
private fun videoPlayer(
    context: Context,
    onPlaying: () -> Unit,
): ExoPlayer =
    ExoPlayer
        .Builder(context, DefaultMediaSourceFactory(localFilesOnly(context)))
        .setAudioAttributes(
            AudioAttributes
                .Builder()
                .setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                .build(),
            true,
        ).setHandleAudioBecomingNoisy(true)
        .build()
        .apply {
            addListener(
                object : Player.Listener {
                    override fun onPlayWhenReadyChanged(
                        playWhenReady: Boolean,
                        reason: Int,
                    ) {
                        if (playWhenReady) onPlaying()
                    }
                },
            )
        }

/** Why a video does not play, as far as the user can do something about it. */
internal enum class VideoProblem { MISSING, UNPLAYABLE }

internal fun videoProblem(error: PlaybackException): VideoProblem =
    if (error.errorCode == PlaybackException.ERROR_CODE_IO_FILE_NOT_FOUND) VideoProblem.MISSING else VideoProblem.UNPLAYABLE

/**
 * [picture] with its controls over it. A tap on the picture hides them and brings them back; while the video plays they also
 * go by themselves, but never under a finger, on a TV or with a screen reader, which would lose its place.
 */
@Composable
internal fun VideoPlayerFace(
    title: String,
    playing: Boolean,
    problem: VideoProblem?,
    positionMs: () -> Long,
    durationMs: Long,
    onPlayPause: () -> Unit,
    onSeek: (Float) -> Unit,
    onOpenElsewhere: () -> Unit,
    onClose: () -> Unit,
    picture: @Composable () -> Unit,
) {
    val context = LocalContext.current
    val television = LocalTelevision.current
    val a11y = LocalAccessibilityManager.current
    var shown by remember { mutableStateOf(true) }
    var touched by remember { mutableStateOf(false) }
    LaunchedEffect(playing) { if (!playing) shown = true }
    LaunchedEffect(shown, playing, touched) {
        if (!shown || !playing || touched) return@LaunchedEffect
        if (television || context.screenReaderOn()) return@LaunchedEffect
        delay(a11y?.calculateRecommendedTimeoutMillis(CONTROLS_MS, containsIcons = true, containsControls = true) ?: CONTROLS_MS)
        shown = false
    }
    MediaKeys(playing, onPlayPause)
    val fade = LocalGeodeMotion.current.defaultEffectsSpec<Float>()
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black)
            .then(if (playing) Modifier.keepScreenOn() else Modifier)
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) touched = awaitPointerEvent(PointerEventPass.Initial).changes.any { it.pressed }
                }
            },
    ) {
        Box(
            Modifier
                .fillMaxSize()
                // On a TV the controls stay, and from the whole screen the remote's arrows find no way on to them.
                .focusProperties { canFocus = !television }
                .clickable(
                    interactionSource = null,
                    indication = null,
                    onClickLabel = stringResource(if (shown) R.string.video_player_hide_controls else R.string.video_player_show_controls),
                ) { shown = !shown },
        ) { picture() }
        if (problem != null) VideoProblemNote(problem, onOpenElsewhere, Modifier.align(Alignment.Center))
        AnimatedVisibility(shown, Modifier.align(Alignment.TopCenter), enter = fadeIn(fade), exit = fadeOut(fade)) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .background(OverVisualPill)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
                    .padding(horizontal = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LineIconButton(LineIcon.CLOSE, stringResource(R.string.action_close), onClose, tint = Color.White)
                Text(
                    title,
                    Modifier.weight(1f).padding(horizontal = GeodeSpacing.S),
                    style = MaterialTheme.typography.titleSmall,
                    color = Color.White,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                // A file that is gone is gone for every app.
                if (problem != VideoProblem.MISSING) {
                    IconButton(onClick = onOpenElsewhere) {
                        Icon(Icons.AutoMirrored.Filled.OpenInNew, stringResource(R.string.video_open_elsewhere), tint = Color.White)
                    }
                }
            }
        }
        AnimatedVisibility(
            shown && problem == null,
            Modifier.align(Alignment.BottomCenter),
            enter = fadeIn(fade),
            exit = fadeOut(fade),
        ) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(OverVisualPill)
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal)),
            ) {
                SongSeekLine(
                    positionMs,
                    durationMs,
                    emptyList(),
                    onSeek,
                    Modifier.fillMaxWidth().padding(horizontal = ScreenMargin),
                    unplayed = Color.White.copy(alpha = 0.4f),
                )
                Row(
                    Modifier.fillMaxWidth().padding(start = 6.dp, end = ScreenMargin),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    LineIconButton(
                        if (playing) LineIcon.PAUSE else LineIcon.PLAY,
                        stringResource(if (playing) R.string.action_pause else R.string.action_play),
                        onPlayPause,
                        tint = Color.White,
                        iconSize = 28.dp,
                    )
                    PositionClock(
                        positionMs,
                        style = MaterialTheme.typography.labelMedium.copy(color = Color.White),
                    ) { "${formatClock(it)} / ${formatClock(durationMs)}" }
                }
            }
        }
    }
}

/** Whether the video plays once this key is pressed; null for a key that is not the player's. */
internal fun videoPlaysAfter(
    keyCode: Int,
    playing: Boolean,
): Boolean? =
    when (keyCode) {
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE -> !playing
        KeyEvent.KEYCODE_MEDIA_PLAY -> true
        KeyEvent.KEYCODE_MEDIA_PAUSE, KeyEvent.KEYCODE_MEDIA_STOP -> false
        else -> null
    }

/**
 * A remote's or a keyboard's play and pause keys work the video. Left alone they go on to the music's session and start the
 * music. Heard at the window, since a Compose key handler hears nothing until something in it has the focus.
 */
@Composable
private fun MediaKeys(
    playing: Boolean,
    onPlayPause: () -> Unit,
) {
    val view = LocalView.current
    val nowPlaying by rememberUpdatedState(playing)
    val toggle by rememberUpdatedState(onPlayPause)
    DisposableEffect(view) {
        val listener =
            View.OnUnhandledKeyEventListener { _, event ->
                val wanted = videoPlaysAfter(event.keyCode, nowPlaying) ?: return@OnUnhandledKeyEventListener false
                if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0 && wanted != nowPlaying) toggle()
                true
            }
        view.addOnUnhandledKeyEventListener(listener)
        onDispose { view.removeOnUnhandledKeyEventListener(listener) }
    }
}

@Composable
private fun VideoProblemNote(
    problem: VideoProblem,
    onOpenElsewhere: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier.padding(ScreenMargin).widthIn(max = NOTE_MAX),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(GeodeSpacing.M),
    ) {
        Text(
            stringResource(if (problem == VideoProblem.MISSING) R.string.video_player_missing else R.string.video_player_unplayable),
            Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            style = MaterialTheme.typography.bodyLarge,
            color = Color.White,
            textAlign = TextAlign.Center,
        )
        if (problem == VideoProblem.UNPLAYABLE) PanelButton(stringResource(R.string.video_open_elsewhere), onOpenElsewhere)
    }
}

private fun Context.screenReaderOn(): Boolean =
    getSystemService(AccessibilityManager::class.java)?.run { isEnabled && isTouchExplorationEnabled } == true

private const val CONTROLS_MS = 3_000L
private const val TICK_MS = 250L
private val NOTE_MAX = 420.dp
