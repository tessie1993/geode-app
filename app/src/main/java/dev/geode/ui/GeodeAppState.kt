package dev.geode.ui

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import dev.geode.R
import dev.geode.data.BehaviourPrefs
import dev.geode.data.StartScreen
import dev.geode.data.StudioPrefsStore
import dev.geode.geodeContainer
import dev.geode.ui.theme.LineIcon

/**
 * The app's top-level screens. The four with a [tab] are the navigation bar's, in this order. The Player is home: its
 * tab, the mini player and Back open it. Settings opens from every screen's menu, and Back returns to that screen.
 *
 * Each destination carries its own label and icon so the bar is built from this list rather
 * than from a parallel one, and a `when` over these has no `else`, so adding a screen is a
 * compile error until it is handled.
 */
enum class GeodeDestination(
    @param:StringRes val labelRes: Int,
    internal val tab: LineIcon? = null,
) {
    PLAYER(R.string.nav_player, LineIcon.PLAY),
    LIBRARY(R.string.nav_library, LineIcon.LIBRARY),
    VISUALS(R.string.nav_visuals, LineIcon.LOOKS),
    STUDIO(R.string.nav_studio, LineIcon.STUDIO),
    SETTINGS(R.string.nav_settings),
}

/** The navigation bar's screens, in its order. */
internal val GeodeTabs = GeodeDestination.entries.filter { it.tab != null }

/** The pages of the Player side by side: the song, what comes after it, and how it sounds. */
enum class PlayerPage(
    @param:StringRes val labelRes: Int,
) {
    NOW(R.string.library_now_playing),
    UP_NEXT(R.string.queue_up_next),
    SOUND(R.string.nav_sound),
}

/**
 * The tabs of [GeodeDestination.STUDIO], in the order they show. Studio owns everything that makes
 * a video: [RENDER] makes a video of what is playing (Pro and the trial; a free user's Render opens
 * the paywall) and [MY_VIDEOS] lists every finished render and recorded take. Render comes first
 * because it is where a first visit and every free user lands; the last tab used is kept across
 * restarts by `data/StudioPrefsStore`. There was a third tab, Edit, until the owner dropped video
 * editing (#227): [fromName] reads a name saved back then, or any unknown one, as Render.
 */
enum class StudioSection {
    RENDER,
    MY_VIDEOS,
    ;

    companion object {
        /** The tab saved as [name], or null for none; the removed "EDIT" reads as [RENDER]. */
        fun fromName(name: String?): StudioSection? =
            when (name) {
                null -> null
                REMOVED_EDIT -> RENDER
                else -> entries.firstOrNull { it.name == name }
            }

        private const val REMOVED_EDIT = "EDIT"
    }
}

@Stable
class GeodeAppState(
    dest: GeodeDestination = GeodeDestination.PLAYER,
    searching: Boolean = false,
    bootDone: Boolean = false,
    studioSection: StudioSection = StudioSection.RENDER,
) {
    /**
     * The way back from the screen on show, home first: a Navigation 3 back stack. The Player is always at its foot, a
     * tab or Settings lies on it, and Settings or full screen lies on the screen that opened it. One list replaced whole,
     * so nothing ever sees it half changed.
     */
    var route by mutableStateOf(routeTo(dest))
        private set

    /** The screen on show. */
    val dest: GeodeDestination get() = route.last()

    var searching by mutableStateOf(searching)

    /** The back gesture has begun to lift Search, so what lies under it shows again. */
    var searchLifting by mutableStateOf(false)

    /** Search hides the whole screen, the visual included: nothing is worth drawing under it. */
    val searchCovers: Boolean get() = searching && !searchLifting

    var bootDone by mutableStateOf(bootDone)

    var studioSection by mutableStateOf(studioSection)

    /** The Player's open page. Going to the Player always starts at the song. */
    var playerPage by mutableStateOf(PlayerPage.NOW)

    /** Studio's Render page has a play button of its own on its preview. */
    val showsRender: Boolean get() = dest == GeodeDestination.STUDIO && studioSection == StudioSection.RENDER

    val onPlayer: Boolean get() = dest == GeodeDestination.PLAYER

    /**
     * Looks shows the visual alone, with no tab bar and no mini player. Not saved: a restore lands on Looks itself,
     * where the options are.
     */
    var fullScreen by mutableStateOf(false)
        private set

    /** Whether full screen lies on another screen, which leaving it uncovers, and not on Looks itself. */
    private var openedOverAScreen = false

    /** The visual alone on the whole screen; [leaveFullScreen] returns to the screen it was opened from. */
    fun openFullScreen() {
        if (fullScreen) return
        searching = false
        openedOverAScreen = dest != GeodeDestination.VISUALS
        // Out of the route first: Navigation 3 tells screens apart by key, so each is on it once.
        if (openedOverAScreen) route = route - GeodeDestination.VISUALS + GeodeDestination.VISUALS
        fullScreen = true
    }

    fun leaveFullScreen() {
        if (!fullScreen) return
        fullScreen = false
        if (openedOverAScreen) route = route.dropLast(1)
        openedOverAScreen = false
    }

    /** From full screen to the options under the visual, whichever screen opened it. */
    fun showLooks() {
        if (fullScreen) navigateTo(GeodeDestination.VISUALS)
    }

    /** Library is asked for its first page; the screen puts it back to false. */
    var libraryHomeRequest by mutableStateOf(false)

    /** A tab picked in the bar: its screen as it was left, or its first page when it is the one on show already. */
    fun pickTab(tab: GeodeDestination) {
        if (tab == dest && !fullScreen) {
            when (tab) {
                GeodeDestination.LIBRARY -> libraryHomeRequest = true
                GeodeDestination.VISUALS -> visualsPageRequest = VisualsPage.STYLES
                GeodeDestination.STUDIO -> studioSection = StudioSection.RENDER
                GeodeDestination.PLAYER, GeodeDestination.SETTINGS -> Unit
            }
        }
        navigateTo(tab)
    }

    fun openSettings() = navigateTo(GeodeDestination.SETTINGS)

    /** Back from a whole screen: Settings to the one it was opened from, every other to the Player. */
    fun back() {
        if (fullScreen) return leaveFullScreen()
        searching = false
        if (route.size > 1) route = route.dropLast(1)
    }

    fun openSearch() {
        searching = true
    }

    fun closeSearch() {
        searching = false
    }

    /** Every change of destination goes through here, and closes the search overlay over it. */
    fun navigateTo(destination: GeodeDestination) {
        searching = false
        val from = if (fullScreen) GeodeDestination.VISUALS else dest
        fullScreen = false
        openedOverAScreen = false
        if (destination == GeodeDestination.PLAYER) playerPage = PlayerPage.NOW
        route =
            when {
                destination != GeodeDestination.SETTINGS -> routeTo(destination)
                from == GeodeDestination.SETTINGS -> route
                else -> routeTo(from) + GeodeDestination.SETTINGS
            }
    }

    /**
     * A Settings group another screen asked for, opened once by `AppSettingsTab` and then cleared.
     * Not saved: a process-death restore lands on Settings' own remembered group.
     */
    var settingsGroupRequest by mutableStateOf<SettingsGroupKey?>(null)

    /**
     * A page of the Visuals options another screen asked for (the tour's replay, search), opened once by
     * `VisualsHub` and then cleared. Not saved, like [settingsGroupRequest].
     */
    internal var visualsPageRequest by mutableStateOf<VisualsPage?>(null)

    /** Opens Visuals with its options up on [page]. */
    internal fun openVisualsPage(page: VisualsPage) {
        visualsPageRequest = page
        navigateTo(GeodeDestination.VISUALS)
    }

    /**
     * A style search chose, put on once by `StylesTab`, where a locked one plays as a preview over its paywall, and
     * then cleared. Not saved, like [settingsGroupRequest].
     */
    var styleRequest by mutableStateOf<String?>(null)

    /** Puts style [id] on and shows it in Looks › Styles, out of search. */
    fun openStyle(id: String) {
        styleRequest = id
        openVisualsPage(VisualsPage.STYLES)
    }

    /** Opens Settings › Library: where music folders and the short-track filter live. */
    fun openSettingsFolders() {
        settingsGroupRequest = SettingsGroupKey.LIBRARY
        openSettings()
    }

    /** Opens Studio › Render: the one place export, loop render and their defaults live. */
    fun openStudioRender() {
        studioSection = StudioSection.RENDER
        navigateTo(GeodeDestination.STUDIO)
    }

    /** Opens Studio › My videos, where a recording just saved is. */
    fun openMyVideos() {
        studioSection = StudioSection.MY_VIDEOS
        navigateTo(GeodeDestination.STUDIO)
    }

    fun resetToPlayer() = navigateTo(GeodeDestination.PLAYER)

    companion object {
        val Saver: Saver<GeodeAppState, List<Any>> =
            Saver(
                // Saved as the enum names, not their ordinals: reordering the navigation bar then
                // cannot silently restore a process-death survivor onto a different screen.
                save = { state ->
                    // Full screen is not saved: a restore lands on Looks itself, where the options are.
                    val screens = if (state.fullScreen) routeTo(GeodeDestination.VISUALS) else state.route
                    listOf(
                        screens.joinToString(ROUTE_STEP) { it.name },
                        state.searching,
                        state.bootDone,
                        state.studioSection.name,
                        state.playerPage.name,
                    )
                },
                restore = {
                    GeodeAppState(
                        searching = it[1] as Boolean,
                        bootDone = it[2] as Boolean,
                        studioSection = StudioSection.fromName(it.getOrNull(3) as? String) ?: StudioSection.RENDER,
                    ).apply {
                        route = savedRoute(it[0] as String)
                        playerPage = PlayerPage.entries.firstOrNull { page -> page.name == it.getOrNull(4) } ?: PlayerPage.NOW
                    }
                },
            )

        private const val ROUTE_STEP = "/"

        /** The way back from a screen opened from the bar, or on a cold start: straight home. */
        private fun routeTo(screen: GeodeDestination): List<GeodeDestination> = listOf(GeodeDestination.PLAYER, screen).distinct()

        /** A saved route, without what this version does not know; home is always at its foot. */
        private fun savedRoute(names: String): List<GeodeDestination> {
            val known = names.split(ROUTE_STEP).mapNotNull { name -> GeodeDestination.entries.firstOrNull { it.name == name } }
            return (listOf(GeodeDestination.PLAYER) + known).distinct()
        }
    }
}

@Composable
fun rememberGeodeAppState(): GeodeAppState {
    val context = LocalContext.current
    val general = remember(context) { context.geodeContainer.prefsFiles.general }
    val behaviour = remember(context) { context.geodeContainer.behaviour }
    val state =
        rememberSaveable(saver = GeodeAppState.Saver) {
            // A cold start opens on Settings › Appearance's start screen, and Studio on the tab the
            // user last left it on; a process-death restore keeps whatever the saver brought back
            // instead. Both read the general prefs file, already parsed by the Activity's ViewModels.
            val lastTab = StudioPrefsStore(general).lastTab()
            GeodeAppState(
                dest = behaviour.current().startDestination(),
                studioSection = StudioSection.fromName(lastTab) ?: StudioSection.RENDER,
            )
        }
    // "Where you left off" reopens the last screen shown, recorded each time it changes (the
    // repository writes on IO); Settings is never one, so leaving the app there reopens the screen before it.
    LaunchedEffect(state.dest) {
        val screen = state.dest.startScreen ?: return@LaunchedEffect
        behaviour.update { it.copy(lastScreen = screen) }
    }
    return state
}

/**
 * The screen a cold start opens on: Settings › Appearance's "Open on" (#337), with "Where you left
 * off" resolved to the last screen recorded. Pure, so the rule is tested without a device.
 */
internal fun BehaviourPrefs.startDestination(): GeodeDestination =
    when (opensOn) {
        // opensOn never returns LAST_USED (it resolves to lastScreen); Player is the safe floor.
        StartScreen.LAST_USED, StartScreen.PLAYER -> GeodeDestination.PLAYER
        StartScreen.LIBRARY -> GeodeDestination.LIBRARY
        StartScreen.VISUALS -> GeodeDestination.VISUALS
        StartScreen.STUDIO -> GeodeDestination.STUDIO
    }

/** This destination as a start screen; null for Settings, which the app never opens on. */
internal val GeodeDestination.startScreen: StartScreen?
    get() =
        when (this) {
            GeodeDestination.PLAYER -> StartScreen.PLAYER
            GeodeDestination.LIBRARY -> StartScreen.LIBRARY
            GeodeDestination.VISUALS -> StartScreen.VISUALS
            GeodeDestination.STUDIO -> StartScreen.STUDIO
            GeodeDestination.SETTINGS -> null
        }
