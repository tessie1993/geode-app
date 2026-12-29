package dev.geode.playback

import android.app.ForegroundServiceStartNotAllowedException
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Bundle
import androidx.annotation.OptIn
import androidx.core.content.ContextCompat
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.CacheBitmapLoader
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.LibraryResult
import androidx.media3.session.MediaLibraryService
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionError
import androidx.media3.session.SessionResult
import com.google.common.collect.ImmutableList
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import dev.geode.RingLog
import dev.geode.appLaunchIntent
import dev.geode.data.SessionStore
import dev.geode.geodeContainer
import dev.geode.util.backgroundThreadFactory
import dev.geode.widget.WidgetPublisher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

@OptIn(UnstableApi::class)
class PlaybackService : MediaLibraryService() {
    private var session: MediaLibrarySession? = null
    private var artworkLoader: SessionBitmapLoader? = null
    private var widget: WidgetPublisher? = null
    private var buttons: NotificationButtons? = null
    private var queueEnd: QueueEnd? = null
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    override fun onCreate() {
        super.onCreate()
        // Android 12+ can refuse the promotion to the foreground (a start from the background with no
        // exemption). Media3 catches that and only tells this listener, so without it the music plays on
        // with no notification and nothing says why.
        setListener(
            object : MediaSessionService.Listener {
                override fun onForegroundServiceStartNotAllowedException() {
                    RingLog.note("PlaybackService", "foreground start not allowed")
                    tellForegroundRefused(this@PlaybackService)
                }
            },
        )
        val loader = SessionBitmapLoader(this)
        artworkLoader = loader
        val player = PlaybackEngine.acquireForService(this).player
        val tree = LibraryTree(this)
        val notificationButtons = NotificationButtons(this, player, scope).also { buttons = it }
        val behaviour = geodeContainer.behaviour
        queueEnd = QueueEnd(player, tree, scope) { behaviour.value.value.queueEnd }.also { player.addListener(it) }
        // Media3's default status-bar icon is a generic note; ours is the mark's silhouette.
        setMediaNotificationProvider(
            DefaultMediaNotificationProvider.Builder(this).build().apply {
                setSmallIcon(dev.geode.R.drawable.ic_stat_muzviz)
            },
        )
        session =
            MediaLibrarySession
                .Builder(this, player, LibraryCallback(this, tree, notificationButtons))
                .setSessionActivity(openAppIntent())
                .setMediaButtonPreferences(notificationButtons.buttons())
                .setBitmapLoader(CacheBitmapLoader(loader))
                .build()
                // The app plays through PlaybackEngine directly, so no MediaController ever
                // connects to fetch the session through onGetSession. Until a session is added,
                // MediaSessionService neither posts the playback notification nor calls
                // startForeground, and a startForegroundService() from ensureRunning() ends in
                // ForegroundServiceDidNotStartInTimeException a few seconds into the track.
                .also { addSession(it) }
        session?.let(notificationButtons::attach)
        player.addListener(notificationButtons)
        widget =
            WidgetPublisher(this, player).also {
                player.addListener(it)
                it.publish()
            }
    }

    /** Browsing answers on the resumption thread: the tree reads files and the MediaStore. */
    private class LibraryCallback(
        private val context: Context,
        private val tree: LibraryTree,
        private val buttons: NotificationButtons,
    ) : MediaLibrarySession.Callback {
        /**
         * Who may browse the library, and who may only press play: [LibraryAccess] decides,
         * and an untrusted caller gets the transport (play, pause, skip, seek) and nothing to read
         * ([TRANSPORT_ONLY]). Media3 then refuses the library commands to it before any callback
         * runs; the checks in the browse callbacks below only back that up.
         */
        override fun onConnect(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
        ): MediaSession.ConnectionResult =
            if (mayBrowse(controller)) {
                MediaSession.ConnectionResult
                    .AcceptedResultBuilder()
                    .setAvailableSessionCommands(buttons.commands(MediaSession.ConnectionResult.DEFAULT_SESSION_AND_LIBRARY_COMMANDS))
                    .setAvailablePlayerCommands(MediaSession.ConnectionResult.DEFAULT_PLAYER_COMMANDS)
                    .build()
            } else {
                MediaSession.ConnectionResult
                    .AcceptedResultBuilder()
                    .setAvailableSessionCommands(MediaSession.ConnectionResult.DEFAULT_UNTRUSTED_SESSION_COMMANDS)
                    .setAvailablePlayerCommands(TRANSPORT_ONLY)
                    .build()
            }

        /**
         * Asked again by every browse and queue callback rather than remembered from
         * [onConnect]: the answer costs two package-manager reads, and a cache keyed by
         * [MediaSession.ControllerInfo] would hang Android Auto's browsing on how Media3 matches
         * a legacy browser's later calls to its connection.
         */
        private fun mayBrowse(controller: MediaSession.ControllerInfo): Boolean {
            if (controller.isTrusted) return true
            val pm = context.packageManager
            val pkg = controller.packageName
            val systemApp =
                runCatching {
                    pm.getApplicationInfo(pkg, 0).flags and
                        (ApplicationInfo.FLAG_SYSTEM or ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) != 0
                }.getOrDefault(false)
            val source = runCatching { pm.getInstallSourceInfo(pkg) }.getOrNull()
            return LibraryAccess.mayBrowse(
                CallerFacts(
                    packageName = pkg,
                    trusted = false,
                    packageVerified = controller.isPackageNameVerified,
                    systemApp = systemApp,
                    installer = source?.installingPackageName,
                    initiator = source?.initiatingPackageName,
                ),
            )
        }

        /** The media notification's extra buttons ([NotificationButtons]); anything else is not ours. */
        override fun onCustomCommand(
            session: MediaSession,
            controller: MediaSession.ControllerInfo,
            customCommand: SessionCommand,
            args: Bundle,
        ): ListenableFuture<SessionResult> =
            buttons.onCustomCommand(customCommand)?.let { Futures.immediateFuture(it) }
                ?: super.onCustomCommand(session, controller, customCommand, args)

        /**
         * Media3 asks this for any controller that presses play on an empty player, whatever
         * [onConnect] gave it, so who may have the saved queue loaded is decided here again. The
         * headset and notification keys arrive as this app's own controller, System UI as a system app.
         */
        @OptIn(UnstableApi::class)
        override fun onPlaybackResumption(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
            isForPlayback: Boolean,
        ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> =
            resumptionFor(mayBrowse(controller)) {
                Futures.submit(
                    java.util.concurrent.Callable {
                        lastPlayedResumption(context)
                            ?: throw UnsupportedOperationException("nothing was ever played")
                    },
                    resumptionExecutor,
                )
            }

        override fun onGetLibraryRoot(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            params: LibraryParams?,
        ): ListenableFuture<LibraryResult<MediaItem>> {
            // A caller that may not browse connects to an empty root: the legacy browser
            // protocol has no "accepted but no library", and an error here reads as a crash.
            if (!mayBrowse(browser)) return Futures.immediateFuture(LibraryResult.ofItem(EMPTY_ROOT, params))
            // Coarse cache invalidation: a browser re-entering at the root (a fresh Android Auto
            // connection, or a manual refresh) is the signal to drop the memoised track list so
            // library edits made elsewhere in the app are picked up.
            tree.invalidate()
            return Futures.immediateFuture(LibraryResult.ofItem(tree.root(), searchSupported(params)))
        }

        /**
         * Search, as Media3 documents it for a library service: [onSearch] answers at once and
         * reports the result count through `notifySearchResultChanged`, then the browser pages
         * the results in through [onGetSearchResult]. Both read [LibraryTree.search], the library
         * screen's folded, ranked match.
         */
        override fun onSearch(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            query: String,
            params: LibraryParams?,
        ): ListenableFuture<LibraryResult<Void>> {
            if (!mayBrowse(browser)) return Futures.immediateFuture(LibraryResult.ofError(SessionError.ERROR_PERMISSION_DENIED))
            // Submitted like the other callbacks, so a throw lands in the future instead of killing the app.
            Futures.submit(
                java.util.concurrent.Callable {
                    val count = tree.search(query).size
                    session.notifySearchResultChanged(browser, query, count, params)
                },
                resumptionExecutor,
            )
            return Futures.immediateFuture(LibraryResult.ofVoid())
        }

        override fun onGetSearchResult(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            query: String,
            page: Int,
            pageSize: Int,
            params: LibraryParams?,
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> =
            Futures.submit(
                java.util.concurrent.Callable {
                    val all = if (mayBrowse(browser)) tree.search(query) else emptyList()
                    LibraryResult.ofItemList(pageOf(all, page, pageSize), params)
                },
                resumptionExecutor,
            )

        override fun onGetChildren(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            parentId: String,
            page: Int,
            pageSize: Int,
            params: LibraryParams?,
        ): ListenableFuture<LibraryResult<ImmutableList<MediaItem>>> =
            Futures.submit(
                java.util.concurrent.Callable {
                    val all = if (mayBrowse(browser)) tree.children(parentId) else emptyList()
                    LibraryResult.ofItemList(pageOf(all, page, pageSize), params)
                },
                resumptionExecutor,
            )

        /**
         * One page of [all]. page * pageSize overflows Int when Media3 passes pageSize =
         * Integer.MAX_VALUE (its "everything" request), which drove `from` negative and crashed
         * subList. Do the multiply in Long, then clamp both ends into 0..all.size.
         */
        private fun pageOf(
            all: List<MediaItem>,
            page: Int,
            pageSize: Int,
        ): ImmutableList<MediaItem> {
            val from = (page.toLong() * pageSize.toLong()).coerceIn(0L, all.size.toLong()).toInt()
            val until = (from.toLong() + pageSize.toLong()).coerceIn(from.toLong(), all.size.toLong()).toInt()
            return ImmutableList.copyOf(all.subList(from, until))
        }

        /**
         * The root's params with search switched on: the legacy browser extra Android Auto reads
         * to show its search box. Media3 hands the root result's extras to legacy browsers as the
         * root hints.
         */
        private fun searchSupported(params: LibraryParams?): LibraryParams {
            val extras = Bundle(params?.extras ?: Bundle.EMPTY).apply { putBoolean(EXTRA_SEARCH_SUPPORTED, true) }
            return LibraryParams
                .Builder()
                .setExtras(extras)
                .setOffline(params?.isOffline ?: false)
                .setRecent(params?.isRecent ?: false)
                .setSuggested(params?.isSuggested ?: false)
                .build()
        }

        override fun onGetItem(
            session: MediaLibrarySession,
            browser: MediaSession.ControllerInfo,
            mediaId: String,
        ): ListenableFuture<LibraryResult<MediaItem>> =
            Futures.submit(
                java.util.concurrent.Callable {
                    when {
                        !mayBrowse(browser) -> LibraryResult.ofError(SessionError.ERROR_PERMISSION_DENIED)
                        else ->
                            tree.item(mediaId)?.let { LibraryResult.ofItem(it, null) }
                                ?: LibraryResult.ofError(SessionError.ERROR_BAD_VALUE)
                    }
                },
                resumptionExecutor,
            )

        override fun onAddMediaItems(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
            mediaItems: List<MediaItem>,
        ): ListenableFuture<List<MediaItem>> =
            Futures.submit(
                java.util.concurrent.Callable {
                    val items =
                        fromCaller(controller, mediaItems).flatMap { item ->
                            VoiceSearch.of(item)?.let { searched(it) } ?: listOf(resolve(controller, item))
                        }
                    playableOrRefuse(items)
                },
                resumptionExecutor,
            )

        /**
         * A row tapped in a browsed folder plays that whole folder from the row, like the library screen does;
         * a voice "play X" plays the library tracks it names, from the first.
         */
        override fun onSetMediaItems(
            mediaSession: MediaSession,
            controller: MediaSession.ControllerInfo,
            mediaItems: List<MediaItem>,
            startIndex: Int,
            startPositionMs: Long,
        ): ListenableFuture<MediaSession.MediaItemsWithStartPosition> =
            Futures.submit(
                java.util.concurrent.Callable {
                    val items = fromCaller(controller, mediaItems)
                    val single = items.singleOrNull()?.takeIf { it.localConfiguration == null }
                    val search = single?.let(VoiceSearch::of)
                    val queued = single?.takeIf { search == null }?.let { tree.queueFor(it.mediaId) }
                    when {
                        search != null -> MediaSession.MediaItemsWithStartPosition(searched(search), 0, C.TIME_UNSET)
                        queued != null ->
                            MediaSession.MediaItemsWithStartPosition(queued.first, queued.second, startPositionMs)
                        else ->
                            MediaSession.MediaItemsWithStartPosition(
                                playableOrRefuse(items.map { resolve(controller, it) }),
                                startIndex,
                                startPositionMs,
                            )
                    }
                },
                resumptionExecutor,
            )

        /**
         * A caller that may not browse queues nothing. ExoPlayer opens a URI with this app's own
         * grants, so a content:// or file path from such a caller would be played, and its tags
         * shown as "now playing", with access the caller never had; and a bare media id, run
         * through our tree, would let it probe the library one guessed id at a time through the
         * current item it may read. Media3 already refuses it the queue commands, so this only
         * backs that up; the failed future goes back to the caller as an error.
         */
        private fun fromCaller(
            controller: MediaSession.ControllerInfo,
            items: List<MediaItem>,
        ): List<MediaItem> {
            if (!mayBrowse(controller)) throw SecurityException("${controller.packageName} may not queue media")
            return items
        }

        /**
         * Voice "play X" (Android Auto, Assistant): the library tracks it names, or the whole library for a
         * blank request. A request that matches nothing fails the future, which Media3 answers the caller
         * with as an error, rather than queueing nothing or an item ExoPlayer cannot open.
         */
        private fun searched(search: VoiceSearch): List<MediaItem> =
            tree.search(search).also { require(it.isNotEmpty()) { "no library track matches the voice search" } }

        /**
         * ExoPlayer's `DefaultMediaSourceFactory` throws on an item without a URI, on the session's thread.
         * An id the tree no longer knows (a deleted track, a stale id) is refused here instead: the request
         * fails as a whole, so a start index never points at the wrong row.
         */
        private fun playableOrRefuse(items: List<MediaItem>): List<MediaItem> {
            require(items.all { it.localConfiguration != null }) { "a requested item has no playable URI" }
            return items
        }

        private fun resolve(
            controller: MediaSession.ControllerInfo,
            item: MediaItem,
        ): MediaItem = requestedItem(item, controller.uid == android.os.Process.myUid(), tree::playable)
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaLibrarySession? = session

    override fun onDestroy() {
        clearListener()
        session?.player?.let { player ->
            buttons?.let(player::removeListener)
            queueEnd?.let(player::removeListener)
        }
        buttons?.detach()
        buttons = null
        queueEnd = null
        scope.cancel()
        widget?.let { publisher ->
            session?.player?.removeListener(publisher)
            publisher.clear()
        }
        widget = null
        session?.release()
        session = null
        artworkLoader?.release()
        artworkLoader = null
        PlaybackEngine.releaseService()
        super.onDestroy()
    }

    private fun openAppIntent(): PendingIntent {
        val launch =
            packageManager.getLaunchIntentForPackage(packageName)
                ?: Intent(Intent.ACTION_MAIN).setPackage(packageName)
        launch.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            this,
            0,
            launch,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        /**
         * `MediaBrowserServiceCompat.BROWSER_SERVICE_EXTRAS_KEY_SEARCH_SUPPORTED`, spelled out:
         * the compat class is not a dependency, and Android Auto reads the key by this string.
         */
        private const val EXTRA_SEARCH_SUPPORTED = "android.media.browse.SEARCH_SUPPORTED"

        /** What a caller that may not browse connects to: a folder with nothing in it. */
        private val EMPTY_ROOT: MediaItem =
            MediaItem
                .Builder()
                .setMediaId("geode:no-library")
                .setMediaMetadata(
                    MediaMetadata
                        .Builder()
                        .setIsBrowsable(true)
                        .setIsPlayable(false)
                        .build(),
                ).build()

        /**
         * An untrusted controller's player commands: the transport a third-party remote needs, and
         * of Media3's read-only set only what names no track (volume, audio attributes). Not the
         * timeline, which is the whole queue, and not the current item or its metadata either:
         * with skip (or a seek to a track's end) a caller that may read "now playing" reads the
         * queue one title at a time. Media3 sends such a controller a placeholder item and empty
         * metadata. Play state, position and duration are not commands and stay readable.
         */
        internal val TRANSPORT_ONLY: Player.Commands =
            MediaSession.ConnectionResult.DEFAULT_UNTRUSTED_PLAYER_COMMANDS
                .buildUpon()
                .removeAll(
                    Player.COMMAND_GET_TIMELINE,
                    Player.COMMAND_GET_CURRENT_MEDIA_ITEM,
                    Player.COMMAND_GET_METADATA,
                    Player.COMMAND_GET_TRACKS,
                    Player.COMMAND_GET_TEXT,
                ).addAll(
                    Player.COMMAND_PLAY_PAUSE,
                    Player.COMMAND_PREPARE,
                    Player.COMMAND_STOP,
                    Player.COMMAND_SEEK_TO_DEFAULT_POSITION,
                    Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM,
                    Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM,
                    Player.COMMAND_SEEK_TO_PREVIOUS,
                    Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM,
                    Player.COMMAND_SEEK_TO_NEXT,
                    Player.COMMAND_SEEK_BACK,
                    Player.COMMAND_SEEK_FORWARD,
                ).build()

        private val resumptionExecutor =
            java.util.concurrent.Executors
                .newSingleThreadExecutor(backgroundThreadFactory("geode-resumption"))

        @OptIn(UnstableApi::class)
        internal fun lastPlayedResumption(context: Context): MediaSession.MediaItemsWithStartPosition? {
            val source = ResumeSource.of(SessionStore(context).load())
            if (source !is ResumeSource.Queue) {
                RingLog.note("PlaybackService.resumption", "no saved session, resuming nothing")
                return null
            }
            return resumptionOf(source.saved)
        }

        /**
         * [saved] as Media3 takes it, to play and to answer System UI's "recent media item" request after a
         * boot: that one goes through [LibraryResult], which refuses an item with no id, or one that does
         * not say whether it is browsable and playable.
         */
        internal fun resumptionOf(saved: SessionStore.Saved): MediaSession.MediaItemsWithStartPosition {
            val items =
                saved.tracks.map { t ->
                    MediaItem
                        .Builder()
                        .setUri(t.uri)
                        // Distinct per track: MediaMetadata.equals ignores extras, so without
                        // this two untitled tracks compare equal and the platform session skips
                        // the metadata update. artworkUri used to supply this discriminator.
                        .setMediaId(t.uri)
                        .setMediaMetadata(
                            MediaMetadata
                                .Builder()
                                .setTitle(t.title)
                                .setArtist(t.artist.ifBlank { null })
                                .setIsBrowsable(false)
                                .setIsPlayable(true)
                                .setExtras(MediaArtwork.embeddedArtExtras(t.uri))
                                .build(),
                        ).build()
                }
            return MediaSession.MediaItemsWithStartPosition(items, saved.index, saved.positionMs)
        }

        fun ensureRunning(context: Context) {
            // A plain start first: it promises nothing, and Media3 starts itself into the foreground
            // once its notification controller sees the player playing. startForegroundService would
            // promise a startForeground that never comes when playback stops before that (a pause, a
            // track that fails or ends at once): ForegroundServiceDidNotStartInTimeException. The
            // platform can refuse the plain start once the app is in the background (this runs from
            // onIsPlayingChanged, which can fire off-screen); only then is the promise made. From the
            // background that start is refused too on API 31+ (ForegroundServiceStartNotAllowedException)
            // unless an exemption holds, such as a media button, so a refusal is noted and the user is told.
            val intent = Intent(context, PlaybackService::class.java)
            runCatching {
                startPromisingOnlyWhenRefused(
                    plain = { context.startService(intent) },
                    promised = { ContextCompat.startForegroundService(context, intent) },
                )
            }.onFailure {
                RingLog.note("PlaybackService.ensureRunning", "service start failed", it)
                if (it is ForegroundServiceStartNotAllowedException) tellForegroundRefused(context)
            }
        }

        /**
         * Says that Android would not let playback run as a foreground service, with a tap that opens the
         * app, where pressing play is allowed again. Posts nothing while notifications are off.
         */
        private fun tellForegroundRefused(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            manager.createNotificationChannel(
                NotificationChannel(
                    REFUSED_CHANNEL_ID,
                    context.getString(dev.geode.R.string.playback_refused_channel_name),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
            val open =
                PendingIntent.getActivity(context, 0, context.appLaunchIntent(), PendingIntent.FLAG_IMMUTABLE)
            val text = context.getString(dev.geode.R.string.playback_refused_text)
            val notification =
                Notification
                    .Builder(context, REFUSED_CHANNEL_ID)
                    .setSmallIcon(dev.geode.R.drawable.ic_stat_muzviz)
                    .setContentTitle(context.getString(dev.geode.R.string.playback_refused_title))
                    .setContentText(text)
                    .setStyle(Notification.BigTextStyle().bigText(text))
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build()
            runCatching { manager.notify(REFUSED_NOTIFICATION_ID, notification) }
                .onFailure { RingLog.note("PlaybackService", "refusal notification failed", it) }
        }

        private const val REFUSED_CHANNEL_ID = "geode-playback-refused"
        private const val REFUSED_NOTIFICATION_ID = 4712

        fun stop(context: Context) {
            runCatching {
                context.stopService(Intent(context, PlaybackService::class.java))
            }
        }
    }
}

/**
 * What [LibraryAccess] needs to know about a controller, read once from the platform:
 * [MediaSession.ControllerInfo] for the first three, the package manager for the rest.
 */
internal data class CallerFacts(
    val packageName: String,
    /** [MediaSession.ControllerInfo.isTrusted]. */
    val trusted: Boolean,
    /** [MediaSession.ControllerInfo.isPackageNameVerified]: the name belongs to the caller's uid. */
    val packageVerified: Boolean,
    /** Preinstalled on the system image, updated or not. */
    val systemApp: Boolean,
    /** The package that installed it; null when sideloaded or unknown. */
    val installer: String?,
    /** The package that started the install; the shell for `adb install`, whatever installer it claims. */
    val initiator: String? = null,
)

/**
 * The saved queue for a controller that may have it ([allowed]), from [load]; for any other a failed
 * future, which Media3 answers by pressing play on the player as it is, with nothing loaded.
 */
internal fun <T> resumptionFor(
    allowed: Boolean,
    load: () -> ListenableFuture<T>,
): ListenableFuture<T> =
    if (allowed) load() else Futures.immediateFailedFuture(SecurityException("this controller may not resume the saved queue"))

/**
 * A queued item as the player gets it. Media3 hands a controller's own uri across processes, and the player
 * opens it with this app's access, so only this app's own controller ([fromThisApp]) keeps the uri it sent; any
 * other caller gets the row its media id names in the browse tree ([rowOf]), or an item with no uri, which
 * [PlaybackService]'s queue callbacks refuse.
 */
internal fun requestedItem(
    item: MediaItem,
    fromThisApp: Boolean,
    rowOf: (String) -> MediaItem?,
): MediaItem =
    when {
        fromThisApp && item.localConfiguration != null -> item
        else -> rowOf(item.mediaId) ?: MediaItem.Builder().setMediaId(item.mediaId).build()
    }

/**
 * Who may browse the library, and who may only press play.
 *
 * [PlaybackService] is exported because System UI, Bluetooth, watches and Android Auto all
 * reach it from other processes, and nothing in the manifest can tell them apart from any other
 * installed app. Left to itself, Media3 1.11 gives an untrusted caller the read-only library
 * commands: any app, with no READ_MEDIA_AUDIO grant of its own, could list every title, artist
 * and folder on the device through us. That is the wrong way round for a music library.
 * Browsing goes only to:
 * - trusted controllers: this app, the system uid, holders of MEDIA_CONTENT_CONTROL (System UI,
 *   Bluetooth) and enabled notification listeners;
 * - apps preinstalled on the system image (Android Auto on Android 10+, an Automotive head
 *   unit's media centre, the OEM's own launcher), when the name is verified;
 * - Android Auto, Wear OS and the Google app installed from the store, recognised by name *and*
 *   by Google Play being the installer. Play never lets anyone else publish under those package
 *   names, and an `adb install -i` that claims Play as installer still shows the shell as the
 *   initiator, so it is refused. A signature check would be stricter in theory, but it needs
 *   those apps' certificates pinned here, and a pin that is wrong or rotated silently cuts
 *   Android Auto off.
 */
internal object LibraryAccess {
    /** Store-installed media surfaces that browse: Android Auto, Wear OS, the Google app (Assistant). */
    private val GOOGLE_BROWSERS =
        setOf(
            "com.google.android.projection.gearhead",
            "com.google.android.wearable.app",
            "com.google.android.googlequicksearchbox",
        )

    private const val PLAY_STORE = "com.android.vending"
    private const val SHELL = "com.android.shell"

    fun mayBrowse(caller: CallerFacts): Boolean =
        caller.trusted ||
            (caller.packageVerified && caller.systemApp) ||
            (
                caller.packageVerified &&
                    caller.packageName in GOOGLE_BROWSERS &&
                    caller.installer == PLAY_STORE &&
                    caller.initiator != SHELL
            )
}

/**
 * Starts a service with [plain] (`startService`: no foreground promise) and falls back to [promised]
 * (`startForegroundService`) only when the platform refuses the plain start, which it does with an
 * IllegalStateException while the app is in the background.
 */
internal inline fun startPromisingOnlyWhenRefused(
    plain: () -> Unit,
    promised: () -> Unit,
) {
    try {
        plain()
    } catch (_: IllegalStateException) {
        promised()
    }
}
