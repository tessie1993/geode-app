package dev.geode.model

import dev.geode.engine.bridge.ShellNative

/**
 * One preset as the Presets list sees it. The list never needs the look itself (params, shader
 * text), only what decides which rows show, in which order and with which marks;
 * those rules are native's ([PresetFiltering]). The page builds these from `data/Preset`.
 *
 * [forThisStyle] is worked out by the page, since the style families (every Cymatics variant
 * sharing the Cymatics presets) live in the catalogue. [onStage] says the stage shows this
 * preset's look right now: same style, same params. [locked] says its style is Pro and not this user's.
 */
data class PresetEntry(
    val name: String,
    val sceneId: String,
    val builtIn: Boolean,
    val folder: String = "",
    val forThisStyle: Boolean = false,
    val onStage: Boolean = false,
    val locked: Boolean = false,
)

/** Every built-in made for one style: a tile that opens in place. */
data class PresetStyleGroup(
    val sceneId: String,
    val locked: Boolean,
    val presets: List<PresetEntry>,
)

/** What the page draws for one [PresetFilter], in order. An empty section is not drawn. */
data class PresetSections(
    val forStyle: List<PresetEntry> = emptyList(),
    val mine: List<PresetEntry> = emptyList(),
    val styles: List<PresetStyleGroup> = emptyList(),
) {
    val isEmpty: Boolean get() = forStyle.isEmpty() && mine.isEmpty() && styles.isEmpty()
}

/**
 * The Presets page's filters: the shelves the user reaches for first, then each of their folders.
 */
sealed interface PresetFilter {
    data object All : PresetFilter

    data object ThisStyle : PresetFilter

    data object Mine : PresetFilter

    data object BuiltIn : PresetFilter

    data class Folder(
        val name: String,
    ) : PresetFilter
}

/**
 * The Presets list's rules, native's (core/shell/PresetList through [ShellNative]): which filters show, how a
 * filter's presets group into sections and in what order, and the one preset that is lit. Kotlin only hands the
 * rows over and maps the answers back.
 */
object PresetFiltering {
    /** The filters in order: the four shelves, then the user's folders as the store lists them (blank ones dropped, each once). */
    fun filters(folders: List<String>): List<PresetFilter> =
        ShellNative.presetFilters(folders.toTypedArray()).asList().chunked(2).map { (kind, folder) ->
            when (kind) {
                ShellNative.PRESET_FILTER_ALL -> PresetFilter.All
                ShellNative.PRESET_FILTER_THIS_STYLE -> PresetFilter.ThisStyle
                ShellNative.PRESET_FILTER_MINE -> PresetFilter.Mine
                ShellNative.PRESET_FILTER_BUILT_IN -> PresetFilter.BuiltIn
                else -> PresetFilter.Folder(folders[folder])
            }
        }

    /**
     * What [filter] leaves, grouped: the built-ins of the style on stage, the user's own, then the other built-ins
     * by style, the styles this user may keep first. [openStyle] is the group the user has open: it keeps its place
     * when a tap in it puts its style on stage, rather than closing under the finger.
     */
    fun sections(
        entries: List<PresetEntry>,
        filter: PresetFilter,
        openStyle: String? = null,
    ): PresetSections {
        val kind =
            when (filter) {
                PresetFilter.All -> ShellNative.PRESET_FILTER_ALL
                PresetFilter.ThisStyle -> ShellNative.PRESET_FILTER_THIS_STYLE
                PresetFilter.Mine -> ShellNative.PRESET_FILTER_MINE
                PresetFilter.BuiltIn -> ShellNative.PRESET_FILTER_BUILT_IN
                is PresetFilter.Folder -> ShellNative.PRESET_FILTER_FOLDER
            }
        val wire =
            ShellNative.presetSections(
                names(entries),
                entries.map { it.sceneId }.toTypedArray(),
                entries.map { it.folder }.toTypedArray(),
                flags(entries),
                kind,
                (filter as? PresetFilter.Folder)?.name,
                openStyle,
            )
        // The three sizes, the first two sections' rows, then each style's size and rows.
        var at = SECTIONS_HEAD
        val take = { count: Int -> List(count) { entries[wire[at++]] } }
        val forStyle = take(wire[0])
        val mine = take(wire[1])
        val styles =
            List(wire[2]) {
                val rows = take(wire[at++])
                PresetStyleGroup(rows.first().sceneId, rows.first().locked, rows)
            }
        return PresetSections(forStyle, mine, styles)
    }

    /**
     * The one preset that is lit. The preset the user last tapped wins while the stage
     * still shows its look; otherwise the first preset whose look the stage shows, so a look
     * applied from somewhere else (a shared link, auto-visuals) is marked too. Null once the
     * user has changed anything, since no preset is on stage then.
     */
    fun applied(
        entries: List<PresetEntry>,
        lastTapped: String?,
    ): String? = entries.getOrNull(ShellNative.presetApplied(names(entries), flags(entries), lastTapped))?.name

    private fun names(entries: List<PresetEntry>): Array<String> = entries.map { it.name }.toTypedArray()

    private fun flags(entries: List<PresetEntry>): IntArray =
        IntArray(entries.size) { i ->
            val e = entries[i]
            (if (e.builtIn) ShellNative.PRESET_BUILT_IN else 0) or
                (if (e.forThisStyle) ShellNative.PRESET_FOR_THIS_STYLE else 0) or
                (if (e.onStage) ShellNative.PRESET_ON_STAGE else 0) or
                (if (e.locked) ShellNative.PRESET_LOCKED else 0)
        }

    private const val SECTIONS_HEAD = 3
}
