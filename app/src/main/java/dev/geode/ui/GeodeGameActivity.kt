package dev.geode.ui

import android.app.PictureInPictureParams
import android.app.PictureInPictureUiState
import android.app.RemoteAction
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Rect
import android.graphics.drawable.Icon
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.Rational
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.Toast
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.annotation.OptIn
import androidx.annotation.RequiresApi
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.res.stringResource
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.viewModelScope
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.PlaybackPendingIntentBuilder
import androidx.metrics.performance.JankStats
import com.google.androidgamesdk.GameActivity
import dagger.hilt.android.AndroidEntryPoint
import dev.geode.R
import dev.geode.cast.CastController
import dev.geode.engine.bridge.GeodeNative
import dev.geode.model.PresetLink
import dev.geode.model.ScreenRotation
import dev.geode.playback.PlaybackService
import dev.geode.pro.PaywallPrompts
import dev.geode.stage.StageSurfaceController
import dev.geode.ui.theme.isTelevision
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import javax.inject.Inject

/**
 * Picture-in-picture state shared across the Activity/Compose boundary.
 *
 * Compose cannot see the Activity (it only sees a [Context]), and [GeodeGameActivity] cannot see
 * Compose state (the current destination lives inside `AppRoot`'s composition), so both sides
 * read and write this object instead of one holding a reference to the other. Every field is
 * written by exactly one side: [visualizerShowing] by `AppRoot` (true only while Visuals shows
 * the visual on this screen), [inPictureInPicture] by the Activity's own lifecycle callback, and
 * [canvasBoundsPx] by `AppRoot` around Visuals, whose visual fills it. While [inPictureInPicture],
 * Visuals hides its sheet and the shell its chrome, so the window shows the visual alone.
 */
internal object VisualizerPipCoordinator {
    var visualizerShowing by mutableStateOf(false)

    var inPictureInPicture by mutableStateOf(false)
        internal set

    /** A visible Activity can be paused in split-screen/free-form mode and must keep drawing. */
    var inMultiWindow by mutableStateOf(false)
        internal set

    /** Android 15+ starts the PiP animation before the final mode callback; hide chrome immediately. */
    var transitioningToPip by mutableStateOf(false)
        internal set

    /**
     * Window-space bounds of the visualizer canvas, used for the PiP source rect hint and aspect.
     * State, so `AppRoot` re-pushes the PiP params when a rotation or a window resize moves it.
     */
    var canvasBoundsPx by mutableStateOf<Rect?>(null)
}

/**
 * The aspect ratio (numerator, denominator) a PiP window of a [width] x [height] canvas asks for,
 * clamped to the range the platform accepts (roughly 1:2.39 .. 2.39:1), preserving orientation.
 */
internal fun pipAspectFraction(
    width: Int,
    height: Int,
): Pair<Int, Int> {
    val ratio = width.toFloat() / height.toFloat()
    val clamped = ratio.coerceIn(PIP_MIN_ASPECT, PIP_MAX_ASPECT)
    return if (clamped >= ratio) {
        Pair((height * clamped).toInt().coerceAtLeast(1), height)
    } else {
        Pair(width, (width / clamped).toInt().coerceAtLeast(1))
    }
}

/** The platform clamps `PictureInPictureParams.setAspectRatio` to this range. */
internal const val PIP_MIN_ASPECT = 1f / 2.39f
internal const val PIP_MAX_ASPECT = 2.39f

private const val JANK_TAG = "GeodeJank"

private const val NANOS_PER_SECOND = 1_000_000_000f

/**
 * Hands a shared link from the Activity's intent to the UI, which asks before importing
 * ([SharedLinkConfirm], drawn by `AppRoot` inside the theme). Activity-scoped state in a
 * process-wide object, like [VisualizerPipCoordinator]: there is one Activity.
 */
internal object SharedLinkInbox {
    var offer by mutableStateOf<SharedLinkOffer?>(null)
}

/** What an incoming link leads to. Only [Confirm] can ever import, and only through the user. */
internal sealed interface SharedLinkRoute {
    data class Confirm(
        val offer: SharedLinkOffer,
    ) : SharedLinkRoute

    data object UnreadablePreset : SharedLinkRoute

    data object UnreadableTemplate : SharedLinkRoute

    data object NotOurs : SharedLinkRoute
}

/** [offer] as read for the confirm dialog; a preset link is read before a template link, as [VisualsViewModel.offerFor] does. */
internal fun sharedLinkRoute(
    offer: SharedLinkOffer?,
    isPresetLink: Boolean,
    isTemplateLink: Boolean,
): SharedLinkRoute =
    when {
        offer != null -> SharedLinkRoute.Confirm(offer)
        isPresetLink -> SharedLinkRoute.UnreadablePreset
        isTemplateLink -> SharedLinkRoute.UnreadableTemplate
        else -> SharedLinkRoute.NotOurs
    }

/**
 * Where a link longer than any the app mints or accepts leads, from its uri's scheme and host alone:
 * it is reported like any other unreadable link of ours, and its text is never parsed.
 */
internal fun oversizedLinkRoute(
    scheme: String?,
    host: String?,
): SharedLinkRoute =
    when {
        !scheme.equals("geode", ignoreCase = true) -> SharedLinkRoute.NotOurs
        host.equals("preset", ignoreCase = true) -> SharedLinkRoute.UnreadablePreset
        host.equals("template", ignoreCase = true) -> SharedLinkRoute.UnreadableTemplate
        else -> SharedLinkRoute.NotOurs
    }

/**
 * Reads incoming links one at a time, and only the newest: any app can send links as fast as it
 * likes, and each read inflates and parses the link off the main thread. A link that arrives while
 * one is being read waits for it and replaces any link already waiting, so at most one read runs
 * and one waits however many arrive. [read] is not interrupted; [onRoute] runs in [scope] and only
 * for a link nothing replaced.
 */
internal class SharedLinkReads(
    private val scope: CoroutineScope,
    private val read: suspend (String) -> SharedLinkRoute,
) {
    private val oneAtATime = Mutex()
    private var newest: Job? = null

    fun submit(
        data: String,
        onRoute: (SharedLinkRoute) -> Unit,
    ) {
        newest?.cancel()
        newest =
            scope.launch {
                val route = oneAtATime.withLock { read(data) }
                // A read is not interrupted, so one that was replaced still ends here; its route is dropped.
                ensureActive()
                onRoute(route)
            }
    }
}

/** The confirm dialog's text: what the link holds, then, for a look with shader code, that it does. */
internal fun sharedLinkBody(
    body: String,
    shaderNote: String?,
): String = if (shaderNote == null) body else "$body\n\n$shaderNote"

/** "Import shared preset?" / "Replace template?" for the link waiting in [SharedLinkInbox]. */
@Composable
internal fun SharedLinkConfirm() {
    val offer = SharedLinkInbox.offer ?: return
    val visualsViewModel: VisualsViewModel = geodeViewModel()
    val context = LocalContext.current
    val dismiss = { SharedLinkInbox.offer = null }
    val replaces = (offer as? SharedLinkOffer.Template)?.replaces
    val title =
        when {
            offer is SharedLinkOffer.Preset -> R.string.link_offer_preset_title
            replaces != null -> R.string.link_offer_replace_title
            else -> R.string.link_offer_template_title
        }
    val body =
        when {
            offer is SharedLinkOffer.Preset ->
                stringResource(
                    R.string.link_offer_preset_body,
                    offer.name.ifBlank { stringResource(R.string.preset_shared_untitled) },
                )
            replaces != null -> stringResource(R.string.link_offer_replace_body, replaces)
            else ->
                stringResource(
                    R.string.link_offer_template_body,
                    offer.name.ifBlank { stringResource(R.string.link_offer_untitled_template) },
                )
        }
    val confirm =
        when {
            replaces != null -> R.string.link_offer_replace
            else -> R.string.link_offer_import
        }
    val shaderNote = if (offer.hasShader) stringResource(R.string.link_offer_shader_note) else null
    AlertDialog(
        onDismissRequest = dismiss,
        title = { Text(stringResource(title)) },
        text = { Text(sharedLinkBody(body, shaderNote)) },
        confirmButton = {
            TextButton(onClick = {
                dismiss()
                when (offer) {
                    is SharedLinkOffer.Preset -> importSharedPreset(context, visualsViewModel, offer.link)
                    is SharedLinkOffer.Template -> importSharedTemplate(context, visualsViewModel, offer.link)
                }
            }) { Text(stringResource(confirm)) }
        },
        dismissButton = { TextButton(onClick = dismiss) { Text(stringResource(R.string.action_cancel)) } },
    )
}

private fun importSharedPreset(
    context: Context,
    visualsViewModel: VisualsViewModel,
    data: String,
) {
    visualsViewModel.importSharedPreset(data) { result ->
        val message =
            when (result) {
                PresetLinkImport.NotALink -> null
                is PresetLinkImport.Imported -> context.getString(R.string.preset_link_imported, result.name)
                PresetLinkImport.Unreadable -> context.getString(R.string.preset_link_unreadable)
            }
        if (message != null) Toast.makeText(context, message, Toast.LENGTH_LONG).show()
    }
}

private fun importSharedTemplate(
    context: Context,
    visualsViewModel: VisualsViewModel,
    data: String,
) {
    if (!visualsViewModel.isTemplateLink(data)) return
    visualsViewModel.importSharedTemplate(data) { result ->
        val message =
            when (result) {
                is TemplateLinkImport.Imported -> context.getString(R.string.template_link_imported, result.name)
                is TemplateLinkImport.Replaced -> context.getString(R.string.template_link_imported, result.name)
                is TemplateLinkImport.Unreadable -> context.getString(R.string.template_link_unreadable)
            }
        Toast.makeText(context, message, Toast.LENGTH_LONG).show()
    }
}

/**
 * Unwraps to the hosting [GeodeGameActivity], if any — `LocalContext.current` is usually it directly,
 * but is not guaranteed to be.
 */
internal tailrec fun Context.findGeodeGameActivity(): GeodeGameActivity? =
    when (this) {
        is GeodeGameActivity -> this
        is ContextWrapper -> baseContext.findGeodeGameActivity()
        else -> null
    }

@OptIn(UnstableApi::class)
@AndroidEntryPoint
class GeodeGameActivity : GameActivity() {
    companion object {
        init {
            // GameActivity reaches native initialization before AppCompat/Hilt onCreate completes.
            GeodeNative.ensureLoaded()
        }
    }

    private var stageSurface: StageSurfaceController? = null
    private var composeView: ComposeView? = null

    private val settingsViewModel: SettingsViewModel by viewModels()

    private val visualsViewModel: VisualsViewModel by viewModels()

    private val playerViewModel: PlayerViewModel by viewModels()

    private val jankTally = JankTally(LiveFrameBudget::ns) { displayPeriodNs }

    @Volatile
    private var displayPeriodNs = 0L

    private val displayListener =
        object : DisplayManager.DisplayListener {
            override fun onDisplayAdded(displayId: Int) = Unit

            override fun onDisplayRemoved(displayId: Int) = Unit

            override fun onDisplayChanged(displayId: Int) {
                if (displayId == display.displayId) readDisplayPeriod()
            }
        }

    private fun readDisplayPeriod() {
        displayPeriodNs = display.refreshRate.takeIf { it > 0f }?.let { (NANOS_PER_SECOND / it).toLong() } ?: 0L
    }

    private lateinit var jankStats: JankStats

    @Inject
    lateinit var paywallPrompts: PaywallPrompts

    /**
     * Every screen the app opens itself (a file picker, the share sheet, a system settings page) starts
     * here, so the way back from it is not taken for the user returning to the app ([PaywallPrompts]).
     */
    @Suppress("OVERRIDE_DEPRECATION")
    override fun startActivityForResult(
        intent: Intent,
        requestCode: Int,
        options: Bundle?,
    ) {
        paywallPrompts.onOutboundLaunch()
        super.startActivityForResult(intent, requestCode, options)
    }

    // In the view model's scope, as the read always was: a link being read survives the activity being recreated.
    private val sharedLinkReads by lazy {
        SharedLinkReads(visualsViewModel.viewModelScope) { data ->
            withContext(Dispatchers.Default) {
                sharedLinkRoute(
                    visualsViewModel.offerFor(data),
                    PresetLink.isPresetLink(data),
                    visualsViewModel.isTemplateLink(data),
                )
            }
        }
    }

    /**
     * A `geode://preset` or `geode://template` link. Anything can send one, so a readable link
     * is parked in [SharedLinkInbox] for the user to confirm and an unreadable one is only
     * reported: nothing is imported without the confirm button. The intent's data is consumed
     * only when it was one of ours, so anything else is left for the platform. A link past
     * [PresetLink.MAX_LINK_LENGTH] is refused here, before any thread or parser is spent on it.
     */
    private fun receiveSharedLink(intent: Intent?) {
        val uri = intent?.data ?: return
        // Reopened from Recents: Android hands the old link over again, already answered once.
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
        val data = uri.toString()
        val app = applicationContext
        val deliver: (SharedLinkRoute) -> Unit = { route ->
            val ours =
                when (route) {
                    is SharedLinkRoute.Confirm -> {
                        SharedLinkInbox.offer = route.offer
                        true
                    }
                    SharedLinkRoute.UnreadablePreset -> {
                        Toast.makeText(app, R.string.preset_link_unreadable, Toast.LENGTH_LONG).show()
                        true
                    }
                    SharedLinkRoute.UnreadableTemplate -> {
                        Toast.makeText(app, R.string.template_link_unreadable, Toast.LENGTH_LONG).show()
                        true
                    }
                    SharedLinkRoute.NotOurs -> false
                }
            // Read on another thread, so only the link that was read is consumed, not one that replaced it.
            if (ours && intent.data?.toString() == data) intent.data = null
        }
        if (data.length > PresetLink.MAX_LINK_LENGTH) {
            deliver(oversizedLinkRoute(uri.scheme, uri.host))
        } else {
            sharedLinkReads.submit(data, deliver)
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        VisualizerPipCoordinator.inPictureInPicture = isInPictureInPictureMode
        VisualizerPipCoordinator.transitioningToPip = false
        if (isInPictureInPictureMode) stageSurface?.setUiBlurRegion(0f, 0f, 0f, 0f, 0f, 0f)
    }

    @RequiresApi(Build.VERSION_CODES.VANILLA_ICE_CREAM)
    override fun onPictureInPictureUiStateChanged(pipState: PictureInPictureUiState) {
        super.onPictureInPictureUiStateChanged(pipState)
        VisualizerPipCoordinator.transitioningToPip = pipState.isTransitioningToPip
    }

    override fun onMultiWindowModeChanged(
        isInMultiWindowMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onMultiWindowModeChanged(isInMultiWindowMode, newConfig)
        VisualizerPipCoordinator.inMultiWindow = isInMultiWindowMode
    }

    /**
     * Keeps the auto-enter flag and the play/pause remote action current while Visuals is on
     * screen. Cheap to call often: [PictureInPictureParams] is immutable, so this just replaces
     * it — there is no running PiP session to disturb unless the platform is already showing one.
     */
    internal fun refreshPipParams() {
        runCatching { setPictureInPictureParams(buildPipParams()) }
    }

    // Never on a TV: TV PiP must start from the user's own action (TV app quality, TV-IE).
    private fun autoEnterPipEligible(): Boolean =
        !isTelevision() &&
            settingsViewModel.general.value.autoEnterPip &&
            VisualizerPipCoordinator.visualizerShowing &&
            !VisualizerPipCoordinator.transitioningToPip &&
            !ConnectedDisplays.presenting &&
            playerViewModel.uiState.value.isPlaying

    private fun buildPipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder().setActions(pipRemoteActions())
        VisualizerPipCoordinator.canvasBoundsPx?.let { bounds ->
            if (bounds.width() > 0 && bounds.height() > 0) {
                builder.setSourceRectHint(bounds)
                val (num, den) = pipAspectFraction(bounds.width(), bounds.height())
                builder.setAspectRatio(Rational(num, den))
            }
        }
        builder.setAutoEnterEnabled(autoEnterPipEligible())
        return builder.build()
    }

    /**
     * Play/pause and next, delivered to [PlaybackService] as media-button intents through
     * media3's own [PlaybackPendingIntentBuilder], exactly as its media notification does — the
     * PiP window is, in effect, one more remote. Play/pause may start the service in the
     * foreground when nothing is playing, since a paused session can have been stopped.
     */
    private fun pipRemoteActions(): ArrayList<RemoteAction> {
        val playing = playerViewModel.uiState.value.isPlaying
        val playPauseIcon = if (playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play
        val playPauseLabel = getString(if (playing) R.string.action_pause else R.string.action_play)
        val nextLabel = getString(R.string.action_next)
        val actions = ArrayList<RemoteAction>(2)
        val playPause =
            PlaybackPendingIntentBuilder(this, Player.COMMAND_PLAY_PAUSE, PlaybackService::class.java)
                .setStartAsForegroundService(!playing)
                .build()
        val next = PlaybackPendingIntentBuilder(this, Player.COMMAND_SEEK_TO_NEXT, PlaybackService::class.java).build()
        actions += RemoteAction(Icon.createWithResource(this, playPauseIcon), playPauseLabel, playPauseLabel, playPause)
        actions += RemoteAction(Icon.createWithResource(this, R.drawable.ic_widget_next), nextLabel, nextLabel, next)
        return actions
    }

    override fun onStart() {
        super.onStart()
        // A flag left set by a PiP window that ended without its callback would keep the dock away.
        VisualizerPipCoordinator.inPictureInPicture = isInPictureInPictureMode
        VisualizerPipCoordinator.inMultiWindow = isInMultiWindowMode
        playerViewModel.onAppForeground()
    }

    /** Not called while the visualizer is in a PiP window, which is still on screen. */
    override fun onResume() {
        super.onResume()
        readDisplayPeriod()
        getSystemService(DisplayManager::class.java).registerDisplayListener(displayListener, null)
        jankStats.isTrackingEnabled = true
        paywallPrompts.onResumed()
    }

    override fun onPause() {
        jankStats.isTrackingEnabled = false
        getSystemService(DisplayManager::class.java).unregisterDisplayListener(displayListener)
        Log.i(JANK_TAG, jankTally.summary())
        super.onPause()
    }

    override fun onStop() {
        VisualizerPipCoordinator.transitioningToPip = false
        super.onStop()
        if (!isChangingConfigurations) playerViewModel.onAppBackground()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveStudioRequest(intent)
        receiveSharedLink(intent)
        receiveAudioFile(this, intent, playerViewModel)
    }

    /**
     * Settings › Appearance › Screen rotation, live. No recreation follows a forced turn (`configChanges`
     * in the manifest), so Visuals' route and sheet stay as they were. Android ignores the request in
     * multi-window and, from targetSdk 36, on screens 600 dp and wider; a Presentation on a
     * connected display is another display and never turns with it.
     */
    private fun followScreenRotation() {
        lifecycleScope.launch {
            settingsViewModel.general.map { it.screenRotation }.distinctUntilChanged().collect {
                requestedOrientation =
                    when (it) {
                        ScreenRotation.FOLLOW -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                        ScreenRotation.PORTRAIT -> ActivityInfo.SCREEN_ORIENTATION_USER_PORTRAIT
                        ScreenRotation.LANDSCAPE -> ActivityInfo.SCREEN_ORIENTATION_USER_LANDSCAPE
                    }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen().setKeepOnScreenCondition { !settingsViewModel.userDataLoaded.value }
        super.onCreate(savedInstanceState)
        // Cast to TV starts with the app (owner Q38), so a TV picked in the system's output
        // switcher is gated and streamed even before Visuals has shown the Cast button. Posted to
        // the decor view: the first frame's traversal runs ahead of it, so Cast's start-up (Play
        // services, MediaRouter) no longer holds the first frame on a cold start. A session the
        // switcher hands over before then still builds the controller (CastOptionsProvider).
        window.decorView.post { CastController.get(this) }
        // The UI is dark in every system mode, so the bar icons are always light: SystemBarStyle.auto
        // would turn them dark under a light system theme and leave them invisible on black.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        followScreenRotation()
        val contentRoot = findViewById<FrameLayout>(contentViewId)
        // GameActivity makes its surface focusable, so a screen reader stopped on it and had nothing to say. The visual
        // is named by the Compose layer above it.
        mSurfaceView.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        val controller = StageSurfaceController(mSurfaceView, contentRoot)
        stageSurface = controller
        val compose =
            ComposeView(this).apply {
                id = View.generateViewId()
                setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnDetachedFromWindowOrReleasedFromPool)
                setContent { AppRoot(controller) }
            }
        composeView = compose
        // GameActivity created mSurfaceView at index 0. Compose is a transparent sibling above it, never a
        // replacement content view: Activity.setContent would remove the native surface this host renders into.
        // Mixed View/Compose hosting: kb://android/develop/ui/compose/migrate/interoperability-apis/compose-in-views.
        contentRoot.addView(
            compose,
            1,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        jankStats = JankStats.createAndTrack(window, jankTally)
        jankTally.stats = jankStats
        if (savedInstanceState == null) {
            receiveStudioRequest(intent)
            receiveSharedLink(intent)
            receiveAudioFile(this, intent, playerViewModel)
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        stageSurface?.onConfigurationChanged()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // For keys and remotes only. Under touch a button takes no focus but a text field does, so the first one on
        // the page got it, and the keyboard opened by itself when a dialog closed or the user came back to the app.
        if (!hasFocus || window.decorView.isInTouchMode) return
        if (currentFocus == null || currentFocus === mSurfaceView) composeView?.requestFocus()
    }

    override fun onDestroy() {
        // GameActivity's super path destroys the surface and terminates the native host. Release this
        // Activity-generation controller first so it cannot receive or forward a late window callback.
        stageSurface?.release()
        stageSurface = null
        composeView = null
        super.onDestroy()
    }
}
