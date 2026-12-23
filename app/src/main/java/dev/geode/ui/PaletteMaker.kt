package dev.geode.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.geode.data.CustomPalette
import dev.geode.data.PaletteStore
import dev.geode.data.SavedPaletteFiles
import dev.geode.data.withSavedPalette
import dev.geode.engine.bridge.CustomizeNative
import dev.geode.model.SceneParams
import dev.geode.ui.theme.GeodeSpacing
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** One lane for every palette read and write, so a save, a delete and the list after them stay in order. */
@OptIn(ExperimentalCoroutinesApi::class)
private val paletteIo: CoroutineDispatcher = Dispatchers.IO.limitedParallelism(1)

/**
 * The saved palettes a Customize control shows. Nothing here touches the disk on the caller's
 * thread: the store is opened (it migrates old ids on open), listed and written in [io], and
 * [items] is empty until [load] has answered. [sanitize] and the store default to native's
 * ([PaletteStore]); a JVM test, where libgeode is not loaded, hands stand-ins for both.
 */
@Stable
internal class SavedPalettes(
    private val scope: CoroutineScope,
    private val io: CoroutineDispatcher = paletteIo,
    private val sanitize: (CustomPalette) -> CustomPalette = { PaletteStore.sanitized(it) },
    openStore: () -> SavedPaletteFiles,
) {
    /** Opened by its first use, which is always inside [io]. */
    private val store by lazy(openStore)

    var items: List<CustomPalette> by mutableStateOf(emptyList())
        private set

    suspend fun load() {
        items = withContext(io) { store.list() }
    }

    /** The palette as it will be stored, at once; the file and the new list follow from [io]. */
    fun save(palette: CustomPalette): CustomPalette {
        val clean = sanitize(palette)
        write { store.save(clean) }
        return clean
    }

    fun delete(id: String) = write { store.delete(id) }

    /**
     * Started inside the tap and not cancellable once queued: the control that asked can leave the
     * composition (its section closes) before [io] runs, and the user's save must still be written.
     */
    private fun write(edit: () -> Unit) {
        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            items =
                withContext(io + NonCancellable) {
                    edit()
                    store.list()
                }
        }
    }
}

@Composable
internal fun rememberSavedPalettes(): SavedPalettes {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val palettes = remember(context) { SavedPalettes(scope) { PaletteStore(context) } }
    LaunchedEffect(palettes) { palettes.load() }
    return palettes
}

/** An opaque Compose colour from a packed 0xRRGGBB. */
internal fun packedColour(rgb: Int): Color = Color(OPAQUE or rgb)

private const val OPAQUE = 0xFF000000.toInt()

/** Native's strip ("RRGGBB" joined by ',') as the colours a [PaletteSwatch] draws. */
internal fun swatchColours(text: String): List<Color> =
    text
        .split(',')
        .mapNotNull { it.toIntOrNull(HEX) }
        .map(::packedColour)

private const val HEX = 16

/** A native row's fields, one row a line. */
internal fun nativeRows(text: String): List<List<String>> = text.lines().filter { it.isNotEmpty() }.map { it.split('|') }

/**
 * [texts] as the one-a-line list native takes. A palette file can come from a backup, so its name is whatever
 * its author wrote: a line break in one would shift every row after it, and a '|' would cut its row short.
 */
internal fun rowList(texts: List<String>): String =
    texts.joinToString("\n") { text -> text.map { if (it == '|' || it.isISOControl()) ' ' else it }.joinToString("") }

/**
 * What picking [row] of the palette list makes of [p]: a built-in by its index, else the saved palette at the
 * place native names. Null when the row names neither, so a row that does not match [saved] picks nothing.
 */
internal fun pickedPalette(
    p: SceneParams,
    row: List<String>,
    saved: List<CustomPalette>,
): SceneParams? {
    val own = row.getOrNull(2)?.toIntOrNull() ?: return null
    if (own >= 0) return saved.getOrNull(own)?.let { p.withSavedPalette(it) }
    return row.getOrNull(1)?.toFloatOrNull()?.let { p.with("palette", it).withoutCustomPalette() }
}

@Composable
internal fun PaletteSwatch(
    colours: List<Color>,
    modifier: Modifier = Modifier,
) {
    val brush = if (colours.size > 1) Brush.horizontalGradient(colours) else Brush.horizontalGradient(colours + colours)
    Box(modifier.height(18.dp).clip(RoundedCornerShape(4.dp)).background(brush))
}

/**
 * The one palette list on the styles the stack does not draw (UI V2 rule 2: a dropdown, not a chip wall):
 * the built-in palettes and the user's own as native lists them, with what the look's palette paints under it.
 */
@Composable
internal fun PaletteDropdown(
    lockKey: String,
    p: SceneParams,
    onChange: (SceneParams) -> Unit,
    palettes: SavedPalettes,
) {
    val saved = palettes.items
    val rows =
        remember(p, saved) {
            val ids = rowList(saved.map { it.id })
            nativeRows(CustomizeNative.paletteListView(p.frame(), p.customPaletteId, ids, rowList(saved.map { it.name })))
        }
    val head = rows.firstOrNull() ?: return
    val options = rows.drop(1)
    Column {
        DropdownRow(
            name = lockKey,
            options = options.map { it.getOrNull(3).orEmpty() },
            selectedIndex = head.getOrNull(2)?.toIntOrNull() ?: -1,
            lockKey = lockKey,
            placeholder = cellText(head.getOrNull(3).orEmpty()),
        ) { i ->
            // Native names the pick: a built-in by its index, else one of the saved palettes by its place.
            options.getOrNull(i)?.let { pickedPalette(p, it, saved) }?.let(onChange)
        }
        PaletteSwatch(swatchColours(head.getOrNull(4).orEmpty()), Modifier.fillMaxWidth())
    }
}

/**
 * Your colours (Customize › Colour, Pro): up to eight colour stops (native's cap) made the Photoshop way, a
 * square and a hue strip and a hex field. Every change plays on the
 * visual at once (the stops are scene params, so Cast, export and presets carry
 * them as they carry any palette); Save names them and lists them beside the built-ins. The editor is
 * native's (core/viz/PalettePanel): the stops, the selected one, the limits and the words; this draws it.
 */
@Composable
internal fun YourColoursCard(
    p: SceneParams,
    onChange: (SceneParams) -> Unit,
    palettes: SavedPalettes,
) {
    var state by remember { mutableStateOf(CustomizeNative.paletteMakerStart(p.frame())) }
    // When the look changes under the editor (another style, preset or undo), it starts over from the look's colours
    // instead of committing its stale stops. The editor's own commits leave the look with the editor's stops.
    val lookStops = remember(p) { CustomizeNative.paletteMakerStops(CustomizeNative.paletteMakerStart(p.frame())).toList() }
    LaunchedEffect(lookStops) {
        if (CustomizeNative.paletteMakerStops(state).toList() != lookStops) {
            state = CustomizeNative.paletteMakerStart(p.frame())
        }
    }
    var name by rememberSaveable { mutableStateOf("") }
    val rows = remember(state) { nativeRows(CustomizeNative.paletteMakerView(state)) }
    val head = rows.first()
    val stops = rows.drop(1)
    val commit = { next: String ->
        state = next
        onChange(p.withStops(CustomizeNative.paletteMakerStops(next).toList(), ""))
    }
    val edit = { op: Int, arg: Int -> commit(CustomizeNative.paletteMakerEdit(state, op, arg)) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        PaletteSwatch(swatchColours(head[5]), Modifier.fillMaxWidth())
        StopsRow(
            stops,
            removable = head[3] == "1",
            addable = head[4] == "1",
            onSelect = { state = CustomizeNative.paletteMakerEdit(state, CustomizeNative.PALETTE_MAKER_SELECT, it) },
            onAdd = { edit(CustomizeNative.PALETTE_MAKER_ADD, 0) },
            onRemove = { edit(CustomizeNative.PALETTE_MAKER_REMOVE, 0) },
        )
        ColourPicker(rgb = stops[head[2].toInt()][2].toInt(HEX), onChange = { edit(CustomizeNative.PALETTE_MAKER_SET, it) })
        TextButton(onClick = { commit(CustomizeNative.paletteMakerFromLook(p.frame())) }) {
            Text(panelText("palette_from_current"))
        }
        OutlinedTextField(
            value = name,
            onValueChange = { name = it },
            singleLine = true,
            label = { Text(panelText("palette_name_label")) },
            modifier = Modifier.fillMaxWidth(),
        )
        OutlinedButton(
            onClick = {
                val stored = palettes.save(PaletteStore.create(name, CustomizeNative.paletteMakerStops(state).toList()))
                name = ""
                onChange(p.withSavedPalette(stored))
            },
            enabled = name.isNotBlank(),
        ) { Text(panelText("palette_save")) }
        SavedPaletteList(palettes, onEdit = { palette ->
            name = palette.name
            commit(CustomizeNative.paletteMakerOpen(palette.stops.toIntArray(), palette.baseHue, palette.hueSpan))
        }, onDelete = { palette ->
            palettes.delete(palette.id)
            onChange(p.forgetPalette(palette.id))
        })
    }
}

/**
 * The stops as native lists them (`stop|<index>|<RRGGBB>|<selected>|<label>`), then remove and add. The row
 * wraps: up to eight swatches and the two buttons do not fit one line on a phone.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun StopsRow(
    stops: List<List<String>>,
    removable: Boolean,
    addable: Boolean,
    onSelect: (Int) -> Unit,
    onAdd: () -> Unit,
    onRemove: () -> Unit,
) {
    FlowRow(itemVerticalAlignment = Alignment.CenterVertically) {
        stops.forEach { f ->
            val on = f[3] == "1"
            val heard = cellText(f[4])
            Box(
                Modifier
                    .size(GeodeSpacing.TouchTarget)
                    .clickable(role = Role.Tab) { onSelect(f[1].toInt()) }
                    .semantics {
                        contentDescription = heard
                        selected = on
                    },
                contentAlignment = Alignment.Center,
            ) {
                val ring = if (on) MaterialTheme.colorScheme.onSurface else Color.Transparent
                Box(
                    Modifier
                        .size(34.dp)
                        .border(2.dp, ring, CircleShape)
                        .padding(4.dp)
                        .clip(CircleShape)
                        .background(packedColour(f[2].toInt(HEX))),
                )
            }
        }
        IconButton(onClick = onRemove, enabled = removable) {
            Icon(Icons.Filled.Remove, contentDescription = panelText("palette_stop_remove"))
        }
        IconButton(onClick = onAdd, enabled = addable) {
            Icon(Icons.Filled.Add, contentDescription = panelText("palette_stop_add"))
        }
    }
}

@Composable
private fun SavedPaletteList(
    palettes: SavedPalettes,
    onEdit: (CustomPalette) -> Unit,
    onDelete: (CustomPalette) -> Unit,
) {
    Text(
        panelText("palette_saved_heading"),
        style = MaterialTheme.typography.labelSmall,
        modifier = Modifier.semantics { heading() },
    )
    if (palettes.items.isEmpty()) {
        Text(panelText("palette_none_yet"), style = MaterialTheme.typography.labelSmall)
    }
    palettes.items.forEach { palette ->
        val swatch =
            remember(palette) {
                swatchColours(CustomizeNative.paletteSavedSwatch(palette.stops.toIntArray(), palette.baseHue, palette.hueSpan))
            }
        Row(Modifier.fillMaxWidth().heightIn(min = GeodeSpacing.TouchTarget), verticalAlignment = Alignment.CenterVertically) {
            Text(palette.name, style = MaterialTheme.typography.labelSmall, modifier = Modifier.weight(1f))
            PaletteSwatch(swatch, Modifier.width(64.dp))
            TextButton(onClick = { onEdit(palette) }) {
                Text(panelText("palette_edit"), style = MaterialTheme.typography.labelSmall)
            }
            TextButton(onClick = { onDelete(palette) }) {
                Text(panelText("palette_delete"), style = MaterialTheme.typography.labelSmall)
            }
        }
    }
}
