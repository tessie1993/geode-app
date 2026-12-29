package dev.geode.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue

/**
 * What Customize has open besides its tab and groups: the search, the tips, a question and the modulation screens.
 * Looks holds it, not the panel, because the heading above the visual turns these on and off ([CustomizeMenuLines]).
 */
@Stable
internal class CustomizeState(
    val modulation: ModScreenState,
    searching: Boolean = false,
    query: String = "",
    showTips: Boolean = false,
) {
    /** The field and its results have the whole page; the visual's band is away meanwhile ([LooksLayout]). */
    var searching by mutableStateOf(searching)
        private set
    var query by mutableStateOf(query)
    var showTips by mutableStateOf(showTips)

    /** Reset everything was asked for and waits for its answer ([ResetEverythingDialog]). */
    var confirmingReset by mutableStateOf(false)

    fun openSearch() {
        modulation.close()
        searching = true
    }

    fun closeSearch() {
        searching = false
        query = ""
    }

    companion object {
        fun saver(modulation: ModScreenState) =
            listSaver<CustomizeState, Any>(
                save = { listOf(it.searching, it.query, it.showTips) },
                restore = { CustomizeState(modulation, it[0] as Boolean, it[1] as String, it[2] as Boolean) },
            )
    }
}

@Composable
internal fun rememberCustomizeState(): CustomizeState {
    val modulation = rememberSaveable(saver = ModScreenState.Saver) { ModScreenState() }
    return rememberSaveable(modulation, saver = CustomizeState.saver(modulation)) { CustomizeState(modulation) }
}

/** What Customize offers on one style, as native says ([CustomizeMapTable.shownOn]): built once a style, not on each pass. */
@Stable
internal class CustomizeOffer(
    private val shown: Set<String>,
) {
    val categories: List<CustomizeCategory> = CustomizeCategory.entries.filter { it.name in shown }

    private val sections: Map<CustomizeCategory, List<CustomizeSection>> =
        CustomizeCategory.entries.associateWith { c ->
            CustomizeMapTable.sectionsOf(c).filter { it.path in shown && it.drawsSomething() }
        }

    /** Every control on the style, in panel order: what a search looks through. */
    val controls: List<String> = categories.flatMap(::sectionsOf).flatMap { it.controls }

    fun sectionsOf(category: CustomizeCategory): List<CustomizeSection> = sections.getValue(category)

    /** The groups of [category] that open and close; its Basics are always drawn. */
    fun foldsOf(category: CustomizeCategory): List<CustomizeSection> = sectionsOf(category).filterNot { it.basics }

    /** Whether shuffling [category] has anything to move here. */
    fun rolls(category: CustomizeCategory): Boolean = category == CustomizeCategory.QUICK_KNOBS || "${category.name}:roll" in shown

    /** The tab saved as [name], or the first one on a style without it (Style extras after leaving Fluid). */
    fun tab(name: String?): CustomizeCategory =
        categories.firstOrNull { it.name == name } ?: categories.firstOrNull() ?: CustomizeCategory.QUICK_KNOBS
}

@Composable
internal fun rememberCustomizeOffer(sceneId: String): CustomizeOffer =
    remember(sceneId) { CustomizeOffer(CustomizeMapTable.shownOn(sceneId)) }
