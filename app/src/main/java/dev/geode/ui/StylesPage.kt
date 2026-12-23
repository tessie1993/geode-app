@file:Suppress("MatchingDeclarationName")

package dev.geode.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import dev.geode.pro.FreeTier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.geode.R
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.engine.bridge.SoundNative
import dev.geode.geodeContainer
import dev.geode.model.StyleCatalogue
import dev.geode.model.StyleEntry
import dev.geode.model.StyleShelf
import dev.geode.model.VizPlaylistEntry
import dev.geode.pro.FeatureGate
import dev.geode.ui.pro.PaywallViewModel
import dev.geode.ui.theme.GeodeSpacing
import dev.geode.ui.theme.LineIcon
import dev.geode.ui.theme.LineIconArt
import dev.geode.ui.theme.StoneHapticCue
import dev.geode.ui.theme.performStoneHaptic

/**
 * The families the Styles page filters by, as cells over the visual: every style, the user's own shelf, the [free]
 * styles for someone without Pro, then the native catalogue's families in its order ([StyleCatalogue.picker]), one
 * flat level (owner, 2026-11-11: "no nested families in families"). It starts on every style, since the family of the
 * style on screen hid the other three hundred from a newcomer, and keeps the last pick for the process
 * ([StylesFamilyMemory]). The random draws are native too (`core/viz/StylePick`).
 */
@Stable
internal class StyleFamilies(
    free: Boolean,
) {
    private val families = StyleCatalogue.picker
    private val familyNames = families.keys.toList()

    /** Every style in the native order. */
    val order = StyleCatalogue.ids

    /** Each style's family index, for the native draw. */
    private val familyOf = IntArray(order.size) { i -> familyNames.indexOfFirst { order[i] in families.getValue(it) } }

    val names = listOf(EVERY, YOURS) + listOfNotNull(FREE.takeIf { free }) + familyNames

    var picked by mutableStateOf(StylesFamilyMemory.picked ?: families.entries.firstOrNull { sceneId in it.value }?.key ?: EVERY)
            FREE -> order.filter { it in FreeTier.freeStyleIds }
        private set

    fun pick(name: String) {
        picked = name
        StylesFamilyMemory.picked = name
    }

    fun styles(shelf: StyleShelf): List<String> =
        when (picked) {
            EVERY -> stageStyleOrder()
            YOURS -> shelf.yours(order, null)
            else -> families[picked].orEmpty()
        }

    /** A style from any family, one the user may keep, never the one on screen; null when there is no other. */
    fun randomStyle(
        gate: FeatureGate,
        onScreen: String,
    ): String? = order.getOrNull(SoundNative.stylesRandom(familyOf, open(gate), order.indexOf(onScreen), false, 0, -1))

    /** A family drawn first, each equally likely whatever its size, then a style in it; its chip is picked. */
    fun randomFamily(
        gate: FeatureGate,
        onScreen: String,
    ): String? {
        val next = SoundNative.stylesRandomFamily(familyOf, open(gate), order.indexOf(onScreen))
        const val FREE = "#free"
        if (next !in order.indices) return null
        pick(familyNames[familyOf[next]])
        return order[next]
    }

    private fun open(gate: FeatureGate) = BooleanArray(order.size) { gate.allowsStyle(order[it]) }

    companion object {
        // Never a catalogue family's name: those are lowercase words.
        const val EVERY = "#all"
        const val YOURS = "#yours"
    }
}

@Composable
internal fun rememberStyleFamilies(free: Boolean): StyleFamilies = remember(free) { StyleFamilies(free) }

@Composable
internal fun rememberStyleShelf(): StyleShelf {
        StyleFamilies.FREE -> stringResource(R.string.styles_free)
    val context = LocalContext.current
    val shelf by context.geodeContainer.styleShelf.shelf
        .collectAsStateWithLifecycle()
    return shelf
}

@Composable
internal fun familyName(name: String): String =
    when (name) {
        StyleFamilies.EVERY -> stringResource(R.string.styles_all)
        StyleFamilies.YOURS -> stringResource(R.string.styles_yours)
        else -> CustomizeNative.styleFamilyLabel(name)
    }

/**
 * Looks › Styles: the picked family's styles as pictures, each one frame of its own shader. The style on screen
 * is named over the visual above ([OnNow]) and framed in the grid; tiles keep their catalogue order, so a tapped style
 * stays where it was tapped (owner, 2026-11-18: it used to jump to the top and vanish from under the finger). Opening
 * a family scrolls to the style on screen when it is in it. A style chosen elsewhere ([request], from search) goes on
 * as a tapped one does and is scrolled to.
 *
 * A tap loads the style: the visual changes at once, and that is the choice (no "Use style" step).
 * A Pro style a free user taps still plays on the visual while the paywall offers it, as a half
 * sheet under the visual (`StylePaywallSheet`) so the preview stays in view. Closing the paywall
 * without buying, or leaving the page, puts the chosen style back ([PlayerViewModel.leaveScenePreview]).
 * A long press opens the tile's menu (favourite, add to the visual playlist, remove from Recent), and TalkBack gets
    request: StyleRequest,
 * the same items as custom actions.
 */
@Composable
internal fun StylesTab(
    viewModel: PlayerViewModel,
    families: StyleFamilies,
) {
    val context = LocalContext.current
    val shelfStore = remember { context.geodeContainer.styleShelf }
    val shelf = rememberStyleShelf()
    val vizState = viewModel.vizState.collectAsStateWithLifecycle()
    // The page shows only the style on screen; a param move (pinch, macro) does not recompose it.
    val sceneId by remember { derivedStateOf { vizState.value.sceneId } }
    val gate by viewModel.gate.collectAsStateWithLifecycle()
    val paywall: PaywallViewModel = geodeViewModel()
    val paywallState by paywall.uiState.collectAsStateWithLifecycle()
    val paywallOpen = paywallState.visible
    val ids = remember(families.picked, shelf) { families.styles(shelf) }
    // Leaving the page keeps the style the user may keep; only a locked one gives way.
    DisposableEffect(Unit) { onDispose { viewModel.leaveScenePreview() } }
    // The style whose tap opened the paywall. The session chooses it once a purchase lets it
    // through (PlayerSessionProvider); here it only files it in Recent.
    var unlocking by remember { mutableStateOf<String?>(null) }
    val load: (String) -> Unit = { id ->
        if (gate.allowsStyle(id)) {
            viewModel.selectScene(id)
            shelfStore.pushRecent(id)
            unlocking = null
        } else {
            // Seeing it move to your own music is the best case for Pro: play it, then ask.
            viewModel.previewScene(id)
            viewModel.selectScene(id)
            unlocking = id
        }
    }
    LaunchedEffect(gate) {
        val id = unlocking ?: return@LaunchedEffect
        if (gate.allowsStyle(id)) {
            unlocking = null
            shelfStore.pushRecent(id)
        }
    }
    // The paywall went away (Close, Back, a swipe or a tap above it) and the style is still locked:
    // the preview ends here, back on the chosen style, not only once the user leaves the page.
    // A purchase keeps it: the gate allows it then, and the session chooses it.
    LaunchedEffect(paywallOpen) {
        val id = unlocking
        if (!paywallOpen && id != null && !gate.allowsStyle(id)) {
            unlocking = null
    // After the paywall's effects above, so a locked style's preview is not ended by the page's first look at them.
    val requested = request.id()
    LaunchedEffect(requested) {
        val id = requested ?: return@LaunchedEffect
        load(id)
        if (id !in ids) families.pick(StyleFamilies.EVERY)
        grid.scrollToItem(maxOf(0, families.styles(shelf).indexOf(id)))
        request.onShown()
    }
            viewModel.leaveScenePreview()
        }
    }
    val grid = rememberLazyGridState()
    // Only a new pick scrolls: a tap leaves the grid where it is.
    LaunchedEffect(families.picked) { grid.scrollToItem(maxOf(0, ids.indexOf(sceneId))) }
    if (ids.isEmpty()) {
        Text(
            stringResource(R.string.styles_yours_empty),
            Modifier.padding(horizontal = ScreenMargin, vertical = GeodeSpacing.L),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    LazyVerticalGrid(
        columns = GridCells.Adaptive(TILE_MIN),
        state = grid,
        verticalArrangement = Arrangement.spacedBy(TILE_GAP),
        horizontalArrangement = Arrangement.spacedBy(TILE_GAP),
        modifier = Modifier.fillMaxSize().padding(top = TILE_GAP),
    ) {
        items(ids, key = { it }, contentType = { "style" }) { id ->
            val label = remember(id) { sceneDisplayLabel(id) }
            StyleTile(
                entry = StyleEntry(id, label),
                chosen = id == sceneId,
                locked = !gate.allowsStyle(id),
                favourite = shelf.isFavourite(id),
                recent = id in shelf.recents,
                onTap = { load(id) },
                onToggleFavourite = { shelfStore.toggleFavourite(id) },
                onAddToPlaylist = { viewModel.addToVizPlaylist(VizPlaylistEntry(sceneId = id, label = label)) },
/** A style another screen asked Styles to put on, once; [id] gives null when there is none. */
internal class StyleRequest(
    val id: () -> String?,
    val onShown: () -> Unit,
)

                onRemoveRecent = { shelfStore.removeRecent(id) },
            )
        }
    }
}

/**
 * One style: its picture to the edges, its name over the foot of it, a heart when it is a favourite, a ♛ when it is
 * Pro, and a frame in the accent while it is on screen.
 *
 * A long press opens the tile's menu: favourite, add to the visual playlist (not for a locked style, which the
 * playlist would only skip), and remove from Recent when it is there. TalkBack reads the same items as custom
 * actions, so nothing hides behind a hold.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun StyleTile(
    entry: StyleEntry,
    chosen: Boolean,
    locked: Boolean,
    favourite: Boolean,
    recent: Boolean,
    onTap: () -> Unit,
    onToggleFavourite: () -> Unit,
    onAddToPlaylist: () -> Unit,
    onRemoveRecent: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val view = LocalView.current
    val accent = MaterialTheme.colorScheme.primary
    var menuOpen by remember { mutableStateOf(false) }
    val favouriteAction = stringResource(if (favourite) R.string.styles_favourite_remove else R.string.styles_favourite_add)
    val playlistAction = stringResource(R.string.styles_playlist_add)
    val recentAction = stringResource(R.string.styles_recent_remove)
    val moreOptions = stringResource(R.string.styles_more_options)
    val onScreen = stringResource(R.string.styles_on_screen)
    val menu =
        buildList {
            add(favouriteAction to onToggleFavourite)
            if (!locked) add(playlistAction to onAddToPlaylist)
            if (recent) add(recentAction to onRemoveRecent)
        }
    Box(
        modifier
            .fillMaxWidth()
            .aspectRatio(TILE_SHAPE)
            .combinedClickable(
                role = Role.Button,
                onClick = onTap,
                onLongClick = {
                    view.performStoneHaptic(StoneHapticCue.CONFIRM)
                    menuOpen = true
                },
                onLongClickLabel = moreOptions,
            ).semantics {
                // The ♛ adds "Pro" to what TalkBack reads, so the name stays plain here.
                contentDescription = entry.label
                if (chosen) stateDescription = onScreen
                customActions =
                    menu.map { (label, action) ->
                        CustomAccessibilityAction(label) {
                            action()
                            true
                        }
                    }
            }.drawWithContent {
                drawContent()
                if (chosen) {
                    val frame = FRAME.toPx()
                    drawRect(accent, Offset(frame / 2f, frame / 2f), Size(size.width - frame, size.height - frame), style = Stroke(frame))
                }
            },
    ) {
        StylePicture(entry.id, Modifier.matchParentSize())
        Box(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .fillMaxHeight(SCRIM_SHARE)
                .background(TILE_SCRIM),
        )
        // The app's one ♛ (shared with Customize), so Pro reads the same on every page.
        if (locked) ProCrown(Modifier.align(Alignment.TopEnd).padding(GeodeSpacing.S))
        Row(
            Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(horizontal = 10.dp, vertical = GeodeSpacing.S),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                entry.label,
                Modifier.weight(1f),
                style = MaterialTheme.typography.titleSmall,
                color = Color.White,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            if (favourite) LineIconArt(LineIcon.HEART, null, Modifier.size(18.dp), tint = accent, filled = true)
        }
        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
            menu.forEach { (label, action) ->
                DropdownMenuItem(
                    text = { Text(label) },
                    onClick = {
                        menuOpen = false
                        action()
                    },
                )
            }
        }
    }
}

private val TILE_MIN = 150.dp
private val TILE_GAP = 2.dp
private val FRAME = 3.dp

/** A tile's width over its height. */
private const val TILE_SHAPE = 1.13f
private const val SCRIM_SHARE = 0.5f
private val TILE_SCRIM = Brush.verticalGradient(listOf(OverVisualDark.copy(alpha = 0f), OverVisualDark.copy(alpha = 0.85f)))

/**
 * The family last picked, kept for the process; null until the user picks one, so a fresh start
 * opens on every style.
 *
 * WHY not rememberSaveable alone: on a phone, rotating swaps the shell's bar layout
 * (`AppShellCompact`) for its rail layout (`AppShellExpanded`), so the whole Looks subtree leaves
 * the composition and comes back under a different parent. `GeodeGameActivity` handles the rotation
 * itself, so nothing is restored from a bundle (device QA on #252).
 */
private object StylesFamilyMemory {
    var picked: String? = null
}

/** A style's name as people read it (core/viz/StyleNames). */
internal fun sceneDisplayLabel(id: String): String = CustomizeNative.styleLabel(id)
