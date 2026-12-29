package dev.geode.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import dev.geode.R
import dev.geode.audio.CaptureFailure
import dev.geode.cast.CastMirror
import dev.geode.data.AutoVisualsPrefsStore
import dev.geode.data.BackgroundPrefsStore
import dev.geode.data.EditorProjectStore
import dev.geode.data.FavouritesRepository
import dev.geode.data.FilePresetRepository
import dev.geode.data.FileSessionRepository
import dev.geode.data.LfoStore
import dev.geode.data.LibraryState
import dev.geode.data.LookSource
import dev.geode.data.Lyrics
import dev.geode.data.LyricsLoader
import dev.geode.data.MusicLibraryRepository
import dev.geode.data.OpenedAudioSource
import dev.geode.data.PlayerPrefs
import dev.geode.data.Preset
import dev.geode.data.PresetRepository
import dev.geode.data.PresetStore
import dev.geode.data.SessionRepository
import dev.geode.data.SessionStore
import dev.geode.data.SharedPrefsFavouritesRepository
import dev.geode.data.SmartPlaylist
import dev.geode.data.SmartPlaylistStore
import dev.geode.data.SystemMotion
import dev.geode.data.TemplateImport
import dev.geode.data.TemplateLook
import dev.geode.data.TemplateRepository
import dev.geode.data.TemplateWrite
import dev.geode.data.UnfinishedOutputs
import dev.geode.data.VideoTemplate
import dev.geode.data.VizStateStore
import dev.geode.data.VizUiState
import dev.geode.data.persistGrant
import dev.geode.data.prefs.PrefsSettingsRepository
import dev.geode.data.releaseGrant
import dev.geode.engine.bridge.DirectorNative
import dev.geode.engine.bridge.IngestNative
import dev.geode.engine.bridge.ParamsNative
import dev.geode.engine.bridge.SoundNative
import dev.geode.engine.bridge.VizNative
import dev.geode.export.ExportAspect
import dev.geode.export.ExportCodec
import dev.geode.export.ExportRange
import dev.geode.export.ExportRun
import dev.geode.export.PickedOutput
import dev.geode.export.SceneFactory
import dev.geode.export.StudioClips
import dev.geode.geodeContainer
import dev.geode.model.DeviceTrack
import dev.geode.model.LibraryTrack
import dev.geode.model.QueueTrack
import dev.geode.model.QueueUiState
import dev.geode.model.SceneParams
import dev.geode.model.StyleCatalogue
import dev.geode.playback.PlaybackEngine
import dev.geode.playback.PlaybackErrors
import dev.geode.playback.PlaybackQueue
import dev.geode.playback.PlaybackService
import dev.geode.util.bestEffort
import dev.geode.widget.WidgetStyles
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.job
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.random.Random

@OptIn(UnstableApi::class)
class PlayerSession internal constructor(
    private val application: Application,
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val playback = PlaybackEngine.acquireForUi(application)

    @OptIn(ExperimentalCoroutinesApi::class)
    private val storeScope = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))

    internal val container = application.geodeContainer

    private val prefsFiles = container.prefsFiles

    private val favouritesRepository: FavouritesRepository =
        SharedPrefsFavouritesRepository(prefsFiles.favourites, storeScope)

    private val sessionRepository: SessionRepository = FileSessionRepository(SessionStore(application))

    private val presetRepository: PresetRepository = FilePresetRepository(PresetStore(application))

    internal val captureController: CaptureController =
        CaptureController(
            application,
            scope,
            playback.sampleRing,
            playback.micRing,
            object : CaptureController.Host {
                override fun pausePlayback() = this@PlayerSession.pausePlayback()

                override fun resetSound(playerOwnsRing: Boolean) {
                    // The tap first: once this returns it writes nothing while another source has the ring.
                    playback.tap.owns = playerOwnsRing
                    IngestNative.pcmRingBeginEpoch(playback.sampleRing)
                    bestEffort("PlayerSession", "player source") { SoundNative.soundSetPlayerSource(playerOwnsRing) }
                }

                override fun setMicReactivePref(on: Boolean) {
                    settings.update(container.soundInput) { it.copy(micReactive = on) }
                }

                override val micReactivePref: Boolean get() = container.soundInput.value.value.micReactive
            },
        )

    val externalAudio: StateFlow<ExternalAudioState> get() = captureController.externalAudio

    fun setMicEnabled(
        enabled: Boolean,
        onOpened: () -> Unit = {},
    ): CaptureFailure? = captureController.setMicEnabled(enabled, onOpened)

    fun stopExternalAudio() = captureController.stopExternalAudio()

    internal val presetLibrary: PresetLibraryController =
        PresetLibraryController(
            application,
            presetRepository,
            container.mediaStore,
            scope,
            storeScope,
            object : PresetLibraryController.Host {
                override val vizState: StateFlow<VizUiState> get() = _vizState

                override fun updatePresets(transform: (List<Preset>) -> List<Preset>) {
                    _vizState.update { it.copy(presets = transform(it.presets)) }
                }

                override val presetMirrorUri: String? get() = container.library.value.value.presetMirrorUri

                override val modulationMatrix: String get() = modulation.matrix.value
            },
        )

    private val templateRepository: TemplateRepository = TemplateRepository.from(application)

    internal val templateLibrary: TemplateController =
        TemplateController(
            application,
            templateRepository,
            container.mediaStore,
            scope,
            storeScope,
            object : TemplateController.Host {
                override val vizState: StateFlow<VizUiState> get() = _vizState

                // Through the session's own applyPreset, not straight to the visual controller: that
                // is where the Pro style gate sits, so a template on a locked style is refused and
                // opens the paywall exactly as the same look saved as a preset would (PRO-1).
                override fun applyLook(
                    look: TemplateLook,
                    name: String,
                ) = applyPreset(look.toPreset(name))
            },
        )

    private val autoVisualsPrefsStore = AutoVisualsPrefsStore(prefsFiles.viz)
    internal val vizStateStore = VizStateStore(prefsFiles.viz, scope, autoVisualsPrefsStore)

    internal val settings: PlayerSettingsController =
        PlayerSettingsController(
            playback.playerPrefs,
            container.appScope,
            playback.player,
            playback.audioFx,
            object : PlayerSettingsController.Host {
                override fun refreshUi() = refresh()

                override fun applyPlaybackPrefs(prefs: PlayerPrefs) = playback.applyPrefs(prefs)
            },
        )

    internal val visual: VisualSettingsController =
        VisualSettingsController(
            vizStateStore,
            object : VisualSettingsController.Host {
                override val presetMorphSeconds: Float get() = container.visuals.value.value.presetMorphSeconds

                override val customShadersAllowed: Boolean get() = allowsCustomShaders()
            },
            ::basicsOfLook,
        )

    val player: Player = playback.player

    private val _uiState = MutableStateFlow(PlayerUiState())
    val uiState: StateFlow<PlayerUiState> = _uiState

    private val _positionMs = MutableStateFlow(0L)
    val positionMs: StateFlow<Long> = _positionMs

    private val _vizState get() = vizStateStore.state
    val vizState: StateFlow<VizUiState> get() = vizStateStore.state

    /** The music library: tracks, folders, playlists and tags. [LibraryViewModel] calls it directly. */
    internal val musicLibrary = MusicLibraryRepository(application, prefsFiles.library, scope)

    val library: StateFlow<LibraryState> get() = musicLibrary.library

    fun setPlayerPrefs(prefs: PlayerPrefs) = settings.setPlayerPrefs(prefs)

    internal val modulation: ModulationController =
        ModulationController(
            LfoStore(prefsFiles.general),
            container.keepSet,
            object : ModulationController.Host {
                override val params: SceneParams get() = _vizState.value.params

                override val sceneId: String get() = _vizState.value.sceneId

                override fun setSceneParams(params: SceneParams) = visual.setSceneParams(params)
            },
            scope,
        )

    val handMask: StateFlow<Int> get() = modulation.handMask
    val paramHistory: StateFlow<ParamHistoryState> get() = modulation.history

    private var currentUri: Uri? = null

    internal val listening: ListeningTracker =
        ListeningTracker(
            playback.history,
            playback.listenTime,
            favouritesRepository,
            sessionRepository,
            storeScope,
            object : ListeningTracker.Host {
                override val player: Player get() = this@PlayerSession.player

                override fun mediaItemFor(uri: Uri) = queueController.mediaItemFor(uri)

                override fun mediaItemFor(track: QueueTrack) = queueController.mediaItemFor(track)
            },
        )

    val favourites: StateFlow<Set<String>> get() = listening.favourites

    private val recordPrefs = dev.geode.data.RecordPrefsStore(prefsFiles.general)

    /** Settings › Watermark & buttons › Watermark; the provider folds it into [renderLimits]. */
    internal val watermarkPrefs: dev.geode.data.WatermarkPrefsRepository =
        PrefsSettingsRepository(prefsFiles.general, dev.geode.data.WatermarkPrefsCodec, storeScope)
    private val exportPrefs = dev.geode.data.ExportPrefsStore(prefsFiles.general)

    internal val record: RecordController =
        RecordController(
            application,
            container.appScope,
            dev.geode.data.RecordFiles(application),
            object : RecordController.Host {
                override fun canRecord(): Boolean = allowsRecording()

                override fun onRecordLocked() = onRecordingLocked()

                override fun prefs() = recordPrefs.load(exportPrefs.loadFor(dev.geode.data.ExportDestination.CUSTOM))

                override fun limits() = renderLimits()

                override fun track(): dev.geode.editor.TrackRef? =
                    currentUri?.let { uri ->
                        dev.geode.editor.TrackRef(
                            uri.toString(),
                            player.mediaMetadata.title
                                ?.toString()
                                .orEmpty(),
                            trackDurationMs(),
                        )
                    }

                override fun keep(
                    track: dev.geode.editor.TrackRef?,
                    render: dev.geode.editor.ProjectRender,
                ) = editor.keepRecording(track, render)
            },
        )

    internal val trackColor: TrackColorController =
        TrackColorController(
            application,
            scope,
            object : TrackColorController.Host {
                override val currentUri: Uri? get() = this@PlayerSession.currentUri
                override val params: SceneParams get() = _vizState.value.params

                override fun commitSceneParams(params: SceneParams) = modulation.commitSceneParams(params)
            },
        )

    private val _lyrics = MutableStateFlow<Lyrics?>(null)

    val lyrics: StateFlow<Lyrics?> = _lyrics

    private fun loadLyricsFor(uri: Uri?) {
        _lyrics.value = null
        if (uri == null) return
        scope.launch(Dispatchers.IO) {
            val found = LyricsLoader.load(application, uri)
            withContext(Dispatchers.Main) { if (currentUri == uri) _lyrics.value = found }
        }
    }

    /** Keeps the .lrc at [source] as the playing track's lyrics (Settings › Lyrics) and shows it. */
    fun attachLyrics(source: Uri) {
        val uri = currentUri ?: return
        scope.launch(Dispatchers.IO) {
            if (LyricsLoader.attach(application, uri, source)) withContext(Dispatchers.Main) { loadLyricsFor(uri) }
        }
    }

    private var playerListener: Player.Listener? = null

    // One pending pass for the idle poll: a player event, a capture or mic change, the app coming back on screen.
    private val pollWake = Channel<Unit>(Channel.CONFLATED)

    private fun refresh() {
        val uri = player.currentMediaItem?.localConfiguration?.uri
        // While another app is the source and its session is followed, the playhead shown is its.
        _positionMs.value = captureController.externalPositionMs() ?: player.currentPosition.coerceAtLeast(0)
        _uiState.value =
            PlayerUiState(
                isPlaying = player.isPlaying,
                durationMs = player.duration.coerceAtLeast(0),
                artist = player.mediaMetadata.artist?.toString(),
                title =
                    (player.mediaMetadata.title ?: player.mediaMetadata.displayTitle)?.toString()
                        ?: uri
                            ?.lastPathSegment
                            ?.substringAfterLast('/')
                            ?.substringBeforeLast('.'),
                hasMedia = player.currentMediaItem != null,
                trackUri = uri?.toString(),
                queueSize = player.mediaItemCount,
                queueIndex = player.currentMediaItemIndex,
                shuffle = player.shuffleModeEnabled,
                repeatMode = player.repeatMode,
            )
    }

    private val sleepTimer = playback.sleepTimer

    private val fades: PlaybackFades =
        PlaybackFades(
            scope,
            object : PlaybackFades.Host {
                override val player: Player get() = this@PlayerSession.player
                override val fadeMs: Int get() = settings.playerPrefs.value.fadeMs

                override fun rampTo(
                    audible: Boolean,
                    ms: Int,
                ) = playback.rampUiFade(audible, ms)
            },
        )

    val sleepTimerRemainingMs: StateFlow<Long?> = sleepTimer.remainingMs

    fun startSleepTimer(minutes: Int) {
        if (minutes <= 0) {
            cancelSleepTimer()
            return
        }
        setPlayerPrefs(settings.playerPrefs.value.copy(sleepTimerMinutes = minutes))
        sleepTimer.start(minutes, settings.playerPrefs.value.sleepFinishTrack)
    }

    fun cancelSleepTimer() {
        sleepTimer.cancel()
    }

    internal val autoVisuals: AutoVisualsController =
        AutoVisualsController(
            autoVisualsPrefsStore,
            object : AutoVisualsController.Host {
                override val vizState: StateFlow<VizUiState> get() = _vizState

                override fun updateViz(transform: (VizUiState) -> VizUiState) = _vizState.update(transform)

                // Auto holds while nobody sees the visual: the app stopped and no cast showing it.
                override val soundPlaying: Boolean
                    get() =
                        (uiStarted || CastMirror.streaming.value) &&
                            soundPlaying(_uiState.value.isPlaying, externalAudio.value, captureController.micState.value)

                // Auto-visuals only cycles through styles the user may keep; it never opens the
                // paywall on its own.
                override fun selectScene(sceneId: String) {
                    if (allowsStyle(sceneId)) visual.selectScene(sceneId)
                }

                override fun allowsStyle(sceneId: String) = this@PlayerSession.allowsStyle(sceneId)

                override fun applyPreset(preset: Preset) {
                    if (allowsStyle(preset.sceneId)) putUp(preset)
                }
            },
        )

    val deviceTracks: StateFlow<List<DeviceTrack>> get() = musicLibrary.deviceTracks

    fun playPlaylist(
        playlist: String,
        startIndex: Int = 0,
    ) {
        val uris =
            library.value.playlists
                .firstOrNull { it.name == playlist }
                ?.trackUris
                .orEmpty()
        if (uris.isEmpty()) return
        val tracks = PlaybackQueue.playlistTracks(uris, library.value.tracks, deviceTracks.value)
        playFrom(tracks, uris[startIndex.coerceIn(0, uris.size - 1)])
    }

    /** The favourites still on the device, newest first: Library's Favourites list. */
    fun favouriteTracks(): List<DeviceTrack> = LibraryBrowse.favouriteTracks(favourites.value, deviceTracks.value)

    fun playFavourites() {
        val tracks = favouriteTracks().map(PlaybackQueue::queueTrack)
        if (tracks.isNotEmpty()) playFrom(tracks, tracks.first().uri)
    }

    /** Off the caller's thread: it hands native every track of the library, and may be the first to read the history's file. */
    suspend fun resolveSmartPlaylist(playlist: SmartPlaylist): List<DeviceTrack> =
        withContext(Dispatchers.IO) {
            SmartPlaylistStore.resolve(playlist, deviceTracks.value, listening.historyText(), favourites.value)
        }

    // The smart playlist about to play; a second tap replaces it, and so does any other queue started meanwhile.
    private var smartPlay: Job? = null

    fun playSmartPlaylist(playlist: SmartPlaylist) {
        smartPlay?.cancel()
        smartPlay =
            scope.launch {
                queueController.playLoaded { resolveSmartPlaylist(playlist).map(PlaybackQueue::queueTrack) }
            }
    }

    fun currentTrackUri(): String? = currentUri?.toString()

    fun toggleFavourite(uri: String? = null) {
        listening.toggleFavourite(uri ?: currentUri?.toString() ?: return)
    }

    val abLoop: StateFlow<AbLoop?> get() = queueController.abLoop

    fun clearAbLoop() = queueController.clearAbLoop()

    val queue: StateFlow<QueueUiState> get() = queueController.queue

    fun togglePlayPauseFaded() = fades.togglePlayPauseFaded()

    fun resumeLastPlayed() {
        if (player.currentMediaItem != null) {
            player.play()
            return
        }
        val last = listening.recentlyPlayed(1).firstOrNull() ?: return
        playTrack(last.uri)
    }

    fun shuffleAllHistory() {
        playAll(listening.recentlyPlayed(100).map { QueueTrack(it.uri, it.title) }, shuffled = true)
    }

    internal val queueController: QueueController =
        QueueController(
            application,
            container.mediaStore,
            object : QueueController.Host {
                override val player: Player get() = this@PlayerSession.player
                override val libraryTracks: List<LibraryTrack> get() = library.value.tracks
                override val deviceTracks: List<DeviceTrack> get() = musicLibrary.deviceTracks.value

                override fun onQueueStarted(startUri: Uri) {
                    currentUri = startUri
                    onTrackChanged()
                }

                override fun skipFaded(action: () -> Unit) = fades.skipFaded(action)

                override fun refreshUi() = refresh()
            },
        )

    fun playTrack(uri: String) = queueController.playTrack(uri)

    fun playFrom(
        tracks: List<QueueTrack>,
        startUri: String,
    ) = queueController.playFrom(tracks, startUri)

    // Completed once attachPlayback has run, so a file opened on a cold start is not replaced by the restore.
    private val playbackAttached = CompletableDeferred<Unit>()

    /**
     * Plays an audio file another app opened ("Open with") as a one-item queue, after
     * [dev.geode.data.OpenedAudioSource] has checked the uri off the main thread. [onResult] is false
     * when it was refused.
     */
    fun openAudio(
        uri: Uri,
        readGrantDelivered: Boolean,
        onResult: (Boolean) -> Unit,
    ) {
        scope.launch {
            val inspection = container.openedAudio.inspect(uri, readGrantDelivered)
            if (inspection !is OpenedAudioSource.Inspection.Playable) {
                onResult(false)
                return@launch
            }
            playbackAttached.await()
            queueController.playOpened(uri, inspection.name ?: application.getString(dev.geode.R.string.opened_audio_untitled))
            onResult(true)
        }
    }

    fun playAll(
        tracks: List<QueueTrack>,
        shuffled: Boolean = false,
    ) = queueController.playAll(tracks, shuffled)

    fun togglePlayPause() {
        if (settings.playerPrefs.value.fadeMs > 0) {
            togglePlayPauseFaded()
        } else if (player.isPlaying) {
            player.pause()
        } else {
            // play() alone is a no-op once the track has ENDED (repeat off); this rewinds first.
            Util.handlePlayButtonAction(player)
        }
    }

    /** Pauses the music for something else with sound of its own. Nothing starts it again but the user. */
    fun pausePlayback() = player.pause()

    private fun onTrackChanged() {
        clearAbLoop()
        loadLyricsFor(currentUri)
    }

    private val _playbackNotice = MutableStateFlow<String?>(null)

    val playbackNotice: StateFlow<String?> = _playbackNotice

    fun clearPlaybackNotice() {
        _playbackNotice.value = null
    }

    /**
     * The Pro style gate, set by [dev.geode.di.PlayerSessionProvider] from the entitlement use
     * case. Open until set, so a session built outside the provider (a test) behaves as before.
     */
    internal var allowsStyle: (String) -> Boolean = { true }

    /** What a refused style does: the provider opens the paywall. */
    internal var onStyleLocked: () -> Unit = {}

    /**
     * The Pro gate for a preset's custom shader, the shader code editor's, set by the provider like
     * [allowsStyle]; open until set. Asked where the shader is handed to the stage, so every way a
     * preset is applied (a tap, a template, Auto, Randomize) passes it.
     */
    internal var allowsCustomShaders: () -> Boolean = { true }

    /** What a preset applied without its shader does: the provider opens the paywall. */
    internal var onCustomShaderLocked: () -> Unit = {}

    /**
     * The entitlement's export limits for a recording (Record's cap), set by the provider like
     * [allowsStyle]; open until set.
     */
    internal var renderLimits: () -> dev.geode.pro.RenderLimits = { dev.geode.pro.RenderLimits.NONE }

    /** The Pro gate for Record (part 2D), set by the provider like [allowsStyle]; open until set. */
    internal var allowsRecording: () -> Boolean = { true }

    /** What a refused recording does: the provider opens the paywall. */
    internal var onRecordingLocked: () -> Unit = {}

    fun selectScene(sceneId: String) {
        pendingUnlockSceneId = null
        if (allowsStyle(sceneId)) {
            visual.selectScene(sceneId)
            autoVisuals.noteHandPick(sceneId)
        } else {
            // Kept so that buying Pro from this paywall ends on the style that asked for it.
            pendingUnlockSceneId = sceneId
            onStyleLocked()
        }
    }

    /**
     * The locked style whose choice opened the paywall, if any. The provider chooses it once the
     * entitlement lets it through: someone who pressed "Unlock with Pro" on a previewed style and
     * paid wants that style, not a second trip to the grid. Any other choice clears it.
     */
    @Volatile
    internal var pendingUnlockSceneId: String? = null

    /**
     * Previews are not gated: seeing a Pro style move to your own music is the best case for it.
     * Choosing one is, through [selectScene]; the preview stays up behind the paywall.
     */
    fun previewScene(sceneId: String) {
        pendingUnlockSceneId = null
        visual.previewScene(sceneId)
    }

    /** The Styles grid closed over a preview: keep it if the gate allows, else back to the chosen style. */
    fun leaveScenePreview() = visual.leavePreview(allowsStyle)

    /** The chosen style, which a preview on the stage does not change (see [previewScene]). */
    val chosenSceneId: String get() = visual.chosenSceneId

    private val liquidModeState = MutableStateFlow(0)

    /** What Liquid mode ran last frame in the in-app renderer (`liquid::Mode` as an int); see [reportLiquidMode]. */
    val liquidMode: StateFlow<Int> get() = liquidModeState

    /** The live view's renderer copies its native liquid mode here (`AppRoot` binds it), so Compose can read a GL-thread fact. */
    fun reportLiquidMode(mode: Int) {
        liquidModeState.value = mode
    }

    fun applyPreset(preset: Preset) = applyPreset(preset, shaderUpsell = true)

    /** A preset's look, and its modulation where it carries one and this user may keep one. */
    private fun putUp(preset: Preset) {
        val matrix = preset.modulation?.takeIf { allowsCustomShaders() && it != modulation.matrix.value }
        // Recorded before the matrix changes, so one Undo takes back both.
        val recorded = visual.applyPreset(preset)
        if (matrix != null) modulation.loadMatrix(matrix, record = !recorded)
    }

    private fun applyPreset(
        preset: Preset,
        shaderUpsell: Boolean,
    ) {
        pendingUnlockSceneId = null
        if (allowsStyle(preset.sceneId)) {
            putUp(preset)
            autoVisuals.noteHandPick(preset.sceneId)
            // The look is applied with the style's own shader; the paywall says what was left out.
            if (shaderUpsell && preset.customShader != null && !allowsCustomShaders()) onCustomShaderLocked()
        } else {
            onStyleLocked()
        }
    }

    /**
     * Randomize everything, the two-circle gesture: a new style, a preset for it, every Customize
     * category rolled. Native decides all of it from one seed (core/viz/RandomizeAll): the style among
     * those [allowsStyle] lets the user keep (Auto's rule, so the paywall never opens), a saved or
     * bundled preset made for it, then the roll over that look with
     * Customize's kept controls held. This only lists what the shell knows and applies the pick through
     * [applyPreset] or [selectScene]. [basicsOnly] (no Pro) is the dice's free rule: the free Basics roll.
     *
     * The app then names the new style and offers Undo, which puts the whole look back. The panel's own Undo
     * cannot: it steps within one style, and this changes the style.
     */
    fun randomizeEverything(basicsOnly: Boolean) {
        val seed = Random.nextLong()
        val viz = _vizState.value
        val matrix = modulation.matrix.value
        val locked = StyleCatalogue.ids.filterNot(allowsStyle)
        val picks = IntArray(1)
        val style =
            ParamsNative.randomizeAllPick(
                seed,
                chosenSceneId,
                locked.joinToString("\n"),
                viz.presets.joinToString("\n") { it.sceneId },
                picks,
            ) ?: return
        val preset = viz.presets.getOrNull(picks[0])
        // No paywall interrupts the gesture: a preset's shader a free user may not draw is just left out.
        if (preset != null) applyPreset(preset, shaderUpsell = false) else selectScene(style)
        // A kept style knob stays at the new style's own value, not at the last style's.
        modulation.randomizeAllRoll(viz.onStyle(_vizState.value.sceneId).params, seed, basicsOnly)
        application.geodeContainer.notes.show(
            AppNote(
                application.getString(R.string.random_look_now, sceneDisplayLabel(_vizState.value.sceneId)),
                application.getString(R.string.action_undo),
            ) {
                visual.restoreLook(viz)
                if (modulation.matrix.value != matrix) modulation.loadMatrix(matrix, record = false)
                autoVisuals.noteHandPick(viz.sceneId)
            },
        )
    }

    fun importPresetFile(
        uri: Uri,
        onResult: (String?) -> Unit,
    ) = presetLibrary.importPresetFile(uri, onResult)

    /** Renames a user preset and keeps its place in the visual playlist. */
    fun renamePreset(
        from: String,
        to: String,
    ): String? = presetLibrary.renamePreset(from, to)?.also { autoVisuals.renamePresetInPlaylist(from, it) }

    fun saveCurrentAsTemplate(
        name: String,
        customShader: String?,
        onResult: (TemplateWrite) -> Unit,
    ) = templateLibrary.saveCurrentAsTemplate(name, customShader, onResult)

    fun adoptTemplate(
        starter: VideoTemplate,
        onResult: (TemplateImport) -> Unit,
    ) = templateLibrary.adopt(starter, onResult)

    fun importTemplateText(
        text: String,
        allowReplace: Boolean = true,
        onResult: (TemplateImport) -> Unit,
    ) = templateLibrary.importTemplateText(text, allowReplace, onResult)

    fun importTemplateFile(
        uri: Uri,
        onResult: (TemplateImport) -> Unit,
    ) = templateLibrary.importTemplateFile(uri, onResult)

    internal val exportController: ExportController =
        ExportController(
            application,
            scope,
            object : ExportController.Host {
                override val exportUri: Uri? get() = currentUri
                override val sceneId: String get() = _vizState.value.sceneId
                override val look =
                    LookSource {
                        val m = modulation
                        liveLook(
                            _vizState.value,
                            m.matrix.value,
                            "",
                            m.reactions.value,
                            container.soundInput.value.value.soundTuning,
                            SystemMotion.isReduced(application.contentResolver),
                        )
                    }

                override fun allowsStyle(sceneId: String) = this@PlayerSession.allowsStyle(sceneId)

                override fun onStyleLocked() = this@PlayerSession.onStyleLocked()
            },
        )

    internal val editor: EditorController =
        EditorController(EditorProjectStore(application), storeScope) { StudioClips.created(application, it) }.also { it.start(scope) }

    // W02: the background image behind the scene - see BackgroundController for why it takes no Host.
    internal val backgroundController: BackgroundController =
        BackgroundController(application, storeScope, BackgroundPrefsStore(prefsFiles.background), container.mediaStore).also { it.start() }

    val backgroundPush: StateFlow<BackgroundPushState> get() = backgroundController.push

    fun trackDurationMs(): Long = player.duration.coerceAtLeast(0L)

    val playbackRepository: PlaybackRepository = SessionPlaybackRepository(this)

    val visualizerRepository: VisualizerRepository = SessionVisualizerRepository(this)

    fun startExport(
        aspect: ExportAspect,
        fps: Int,
        sceneFactory: SceneFactory,
        destination: Uri? = null,
        range: ExportRange? = null,
        codec: ExportCodec = ExportCodec.H264,
        watermark: dev.geode.model.WatermarkChoice = dev.geode.model.WatermarkChoice.NONE,
    ) = exportController.startExport(aspect, fps, sceneFactory, destination, range, codec, watermark)

    /**
     * Follows the render just started (only when [ExportRun] runs one) on the app's scope, so a render
     * that outlives this screen is still followed. The file it writes at a picked [destination] it created is
     * noted ([UnfinishedOutputs], with a grant that outlives the process) until it ends, so one the process
     * does not outlive is deleted at the next start. Once it ends, however it ends, the read grants on
     * the loop render's [clips] go back, except a song the library holds.
     */
    fun followRender(
        destination: Uri?,
        clips: List<Uri> = emptyList(),
    ) {
        if (!ExportRun.running || (destination == null && clips.isEmpty())) return
        container.appScope.launch(Dispatchers.IO) {
            val unfinished = UnfinishedOutputs(application)
            // Only a document the picker just created is the render's to delete; one that was already there is
            // written last, from a staged copy (PickedOutput), and is never noted for deletion.
            val created = destination?.takeIf { PickedOutput.isNew(application.contentResolver, it) }
            created?.let {
                application.contentResolver.persistGrant(it, RENDER_GRANT)
                unfinished.begin(it.toString())
            }
            ExportRun.state.first { !it.running }
            created?.let {
                unfinished.end(it.toString())
                application.contentResolver.releaseGrant(it, RENDER_GRANT)
            }
            container.mediaStore.releaseReadAccess(clips, library.value.tracks.mapTo(HashSet()) { it.uri })
        }
    }

    fun deleteStudioClip(
        uri: String,
        onResult: (Boolean) -> Unit,
    ) = exportController.deleteStudioClip(uri, onResult)

    /** Takes the video off the lists and deletes the file itself. */
    private fun deleteRender(uri: String) {
        editor.removeRender(uri)
        deleteStudioClip(uri) {}
    }

    /**
     * My videos' deletes waiting out their Undo snackbar. They wait in the session, not in the tab's
     * composition or a ViewModel, and [shutdown] commits those still waiting, so leaving the tab or
     * the app mid-snackbar still deletes the item (#322) instead of bringing it back.
     */
    internal val videoDeletes =
        PendingDeletes<VideoDelete>(scope, keyOf = VideoDelete::key) { deleteRender(it.uri) }

    /**
     * Tears the session down. Called only by [dev.geode.di.PlayerSessionProvider], on behalf of the
     * one ViewModel that owns the session — never from a screen.
     */
    internal fun shutdown() {
        // My videos' deletes still in their Undo window go now, while the scopes they use still run.
        videoDeletes.commitAll()
        // Queue every outstanding write BEFORE the pending set is snapshotted below, or the store
        // scope's cancellation races the very writes this teardown exists to preserve.
        listening.flushListenTime()
        storeScope.launch {
            vizStateStore.flushIfDirty()
            backgroundController.flush()
            modulation.flush()
        }
        val pendingStoreWrites =
            storeScope.coroutineContext.job.children
                .toList()

        record.stop()
        fades.release()
        captureController.shutdown()
        playerListener?.let { player.removeListener(it) }
        queueController.release()
        playerListener = null
        if (!playback.playbackWanted) PlaybackService.stop(application)
        PlaybackEngine.releaseUi()
        scope.cancel()

        drainStoreWrites(pendingStoreWrites)
    }

    /**
     * Lets the queued store writes finish, then retires the scope that owns them.
     *
     * This runs on the app scope's IO dispatcher rather than the caller's thread. `shutdown()` is
     * reached from `PlayerViewModel.onCleared()`, which is the main thread: the previous version
     * spent its whole [STORE_FLUSH_BUDGET_MS] budget there, between a blocking `Future.get` and a
     * `runBlocking`, so a slow disk stalled Activity teardown for up to two seconds.
     *
     * The budget and the ordering are unchanged; only the thread that waits them out is different.
     * The trade is that durability past this point is best-effort — the process could in principle
     * be killed mid-drain — but the writes are already queued on a serialised IO dispatcher, and
     * blocking the main thread bought only the window between destroy and death.
     */
    private fun drainStoreWrites(pending: List<Job>) {
        container.appScope.launch(Dispatchers.IO) {
            withTimeoutOrNull(STORE_FLUSH_BUDGET_MS) {
                listening.awaitHistoryWrites(STORE_FLUSH_BUDGET_MS)
                pending.joinAll()
            }
            storeScope.cancel()
        }
    }

    init {
        // Last init block in the class, so every field above is assigned by now — which is what
        // the capture controller needs before it may call back into this session.
        captureController.start()
        musicLibrary.refreshNumericTitles()
        presetLibrary.refreshInitial()
        templateLibrary.refreshInitial()
        musicLibrary.refresh()
        // The saved look's own shader comes back with it; noted, so a lapsed entitlement still takes it away.
        vizStateStore.savedShader?.let { (sceneId, source) ->
            DirectorNative.shaderOverrideSet(sceneId, source)
            PresetShaders.process.note(VizApply(customShader = source, sceneId = sceneId))
        }
        // The home-screen widget shows the chosen style, and its style buttons step it like the stage swipe.
        // Only the style a burst of changes lands on: each publish is a prefs write and a widget redraw.
        scope.launch {
            vizState.map { chosenSceneId }.distinctUntilChanged().collectLatest {
                delay(WIDGET_STYLE_SETTLE_MS)
                WidgetStyles.publish(application, it)
                VizNative.stylesAhead(stylesAround(it, allowsStyle).joinToString("\n"))
            }
        }
        scope.launch {
            WidgetStyles.steps(application).collect { step ->
                // The widget has no tab: it steps the styles, by the stage's native walk.
                val order = stageStyleOrder()
                val next =
                    SoundNative.stageStepIndex(BooleanArray(order.size) { allowsStyle(order[it]) }, order.indexOf(chosenSceneId), step)
                if (next >= 0) selectScene(order[next])
            }
        }
        // The playback session records plays (#371); this only tells history screens to re-read.
        scope.launch { playback.playsRecorded.drop(1).collect { listening.onPlayRecorded() } }
        scope.launch {
            try {
                attachPlayback()
            } finally {
                playbackAttached.complete(Unit)
            }
            pollPlaybackState()
        }
    }

    private suspend fun attachPlayback() {
        val pp = settings.loadedPlayerPrefs()
        settings.applyPlaybackPrefs(pp)
        val alreadyLoaded = player.currentMediaItem != null
        if (alreadyLoaded) {
            currentUri = player.currentMediaItem?.localConfiguration?.uri
        } else if (pp.autoResume) {
            listening.prepareLastPlayed()?.let { currentUri = it }
        }
        val listener =
            object : Player.Listener {
                override fun onEvents(
                    player: Player,
                    events: Player.Events,
                ) {
                    refresh()
                    pollWake.trySend(Unit)
                    if (events.contains(Player.EVENT_MEDIA_ITEM_TRANSITION)) {
                        currentUri = player.currentMediaItem?.localConfiguration?.uri
                        onTrackChanged()
                    }
                }

                override fun onAudioSessionIdChanged(audioSessionId: Int) {
                    settings.refreshAudioFx()
                }

                override fun onPlayerError(error: PlaybackException) {
                    // The session has already skipped or stopped (PlaybackErrorRecovery); say what happened.
                    val failure = playback.errors.last ?: return
                    _playbackNotice.value = PlaybackErrors.describe(failure.errorCode, failure.title, failure.action)
                }

                override fun onIsPlayingChanged(isPlaying: Boolean) {
                    if (!isPlaying) return
                    if (externalAudio.value.holdsSource) stopExternalAudio()
                    fades.ensureAudibleAfterExternalPlay()
                    PlaybackService.ensureRunning(application)
                }
            }
        playerListener = listener
        player.addListener(listener)
        settings.refreshAudioFx()
        // A restored song too: it was queued before the listener, so no transition will name it.
        if (currentUri != null) onTrackChanged()
    }

    @Volatile
    private var uiStarted = false

    /** The app left the screen (the Activity stopped): what a quiet period would have written goes to disk now. */
    internal fun onUiStopped() {
        uiStarted = false
        storeScope.launch {
            vizStateStore.flushIfDirty()
            backgroundController.flush()
            modulation.flush()
        }
    }

    /** The app is on screen again: what it shows is read now rather than at the poll's next pass. */
    internal fun onUiStarted() {
        if (!uiStarted) {
            uiStarted = true
            // The look left on screen gets its whole wait, not a switch the moment the app is back.
            if (!CastMirror.streaming.value) {
                val now = SystemClock.elapsedRealtime()
                SoundNative.autoTimerRestart(SoundNative.AUTO_TIMER_PLAYLIST, now)
                SoundNative.autoTimerRestart(SoundNative.AUTO_TIMER_RANDOM, now)
            }
        }
        if (playerListener != null) refresh()
        pollWake.trySend(Unit)
    }

    /**
     * Ticks while something plays or is captured ([pollWanted]); otherwise it sleeps until [pollWake], since the
     * player's listener already publishes every change of a paused player. One pass always follows a wake, so the
     * pause itself, a stale queue and a capture's end are still seen, and passes stay a poll's interval apart.
     */
    private suspend fun pollPlaybackState(): Nothing {
        scope.launch { merge(externalAudio, captureController.micState).collect { pollWake.trySend(Unit) } }
        while (true) {
            refresh()
            queueController.enforceAbLoop()
            queueController.refreshQueue()
            captureController.refreshExternalAudio()
            captureController.refreshMicState()
            autoVisuals.advanceVizPlaylist()
            autoVisuals.advanceRandomMode()
            delay(POLL_INTERVAL_MS)
            if (!pollWanted(player.isPlaying, externalAudio.value, captureController.micState.value)) pollWake.receive()
        }
    }

    private companion object {
        const val STORE_FLUSH_BUDGET_MS = 2_000L
        const val POLL_INTERVAL_MS = 500L
        const val WIDGET_STYLE_SETTLE_MS = 400L

        /** A picked render destination's grant, kept while it renders so the next start can delete a broken one. */
        const val RENDER_GRANT = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    }
}
