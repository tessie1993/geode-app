package dev.geode.ui

import androidx.annotation.StringRes
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.snapshots.SnapshotStateList
import androidx.compose.runtime.toMutableStateList
import androidx.navigation3.runtime.NavKey
import dev.geode.R

/**
 * The pages of Looks, in tab order. [STYLES] is always the root of the route and
 * every other page sits on it, so system back retraces the route to the styles before it leaves
 * Looks. [SETTINGS] has no tab: it opens over the tab it was opened from.
 */
internal enum class VisualsPage(
    @param:StringRes val titleRes: Int,
) {
    STYLES(R.string.visuals_tab_styles),
    CUSTOMIZE(R.string.visuals_tab_customize),
    PRESETS(R.string.visuals_tab_presets),
    SETTINGS(R.string.visuals_qs_title),
}

internal val VisualsTabs = listOf(VisualsPage.STYLES, VisualsPage.CUSTOMIZE, VisualsPage.PRESETS)

/**
 * One step of the route through Looks: a page. Each has exactly one key, so the route
 * ([VisualsNavState.route]) says where the user is and back can undo each step in turn.
 *
 * Customize's category tabs are not steps (owner, 2026-11-12): switching one is a tap, not a back
 * entry, and the panel keeps the tab and its open groups itself (`CustomizeGroupsStore`). A route
 * saved by an older build with an open category (`customize/<NAME>`) restores without it.
 *
 * [id] is how a key is saved: a page's bare name, the format of the old page-only back stack, so
 * a route saved by an older build restores as it was.
 */
internal sealed interface VisualsKey : NavKey {
    /** The panel page this key is drawn on. */
    val page: VisualsPage

    val id: String

    data class Page(
        override val page: VisualsPage,
    ) : VisualsKey {
        override val id: String get() = page.name
    }

    companion object {
        val root: VisualsKey = Page(VisualsPage.STYLES)

        fun fromId(id: String): VisualsKey? = VisualsPage.entries.firstOrNull { it.name == id }?.let(::Page)

        /**
         * The route as [VisualsNavState] keeps it: Styles first, each key once. Whatever breaks
         * that, from an older build or a renamed page, is dropped rather than restored into a route
         * back could not walk.
         */
        fun sanitize(keys: List<VisualsKey>): List<VisualsKey> {
            val route = mutableListOf(root)
            keys.drop(if (keys.firstOrNull() == root) 1 else keys.size).forEach { key ->
                if (key !in route) route.add(key)
            }
            return route
        }
    }
}

/** Saved by id, like the shell's destination, so reordering the pages cannot restore the wrong one. */
private val VisualsRouteSaver =
    listSaver<SnapshotStateList<VisualsKey>, String>(
        save = { route -> route.map { it.id } },
        restore = { ids -> VisualsKey.sanitize(ids.mapNotNull(VisualsKey::fromId)).toMutableStateList() },
    )

/**
 * Every navigation decision of Looks in one place: the route the user took through its pages (a [NavHistory] of
 * [VisualsKey]s) and what back undoes first. The screens only call these.
 *
 * The route is true history: opening a tab goes forward from wherever the user is, it does not
 * clear back to Styles, so back retraces the way they came (Styles, Presets, Customize, back,
 * Presets, back, Styles). [NavHistory] says why a page already on the route is returned to rather
 * than added twice. Customize's category tabs add no back entries: back from Customize leaves it.
 * After the route the shell leaves Looks.
 */
@Stable
internal class VisualsNavState(
    val route: SnapshotStateList<VisualsKey>,
) {
    private val history = NavHistory(route)

    /** The page on screen. */
    val top: VisualsPage get() = history.top.page

    /** The underlined tab: Settings has none, so the tab it was opened over stays marked. */
    val selectedTab: Int
        get() =
            route
                .map { it.page }
                .lastOrNull { it in VisualsTabs }
                .let { VisualsTabs.indexOf(it ?: VisualsPage.STYLES) }

    /** A page: forward to it, on top of the route so far (or back to it, if it is on it). */
    fun openTab(page: VisualsPage) {
        history.open(VisualsKey.Page(page))
    }

    /**
     * A page a swipe brought in. Swiping looks along the pages, it does not go forward, so however many went by, back
     * from the one it ends on is one step, to Styles.
     */
    fun swipeTo(page: VisualsPage) {
        openTab(VisualsPage.STYLES)
        openTab(page)
    }

    /** One step back along the route; false at Styles, where back leaves Looks. */
    fun pop(): Boolean = history.pop()
}

@Composable
internal fun rememberVisualsNavState(): VisualsNavState {
    val route = rememberSaveable(saver = VisualsRouteSaver) { mutableStateListOf(VisualsKey.root) }
    return remember(route) { VisualsNavState(route) }
}
