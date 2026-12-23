package dev.geode.data

import android.content.Context
import android.content.SharedPreferences
import dev.geode.data.prefs.PrefType
import dev.geode.data.prefs.PrefsCodec
import dev.geode.data.prefs.SettingsRepository
import dev.geode.data.prefs.prefKeys
import dev.geode.engine.bridge.LooksNative
import dev.geode.engine.bridge.PaletteNative
import dev.geode.model.SceneParams
import dev.geode.util.bestEffort
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import java.io.File

/** A palette of the native library, by its place in it. */
data class PalettePick(
    val index: Int,
    val name: String,
)

/** The stack as Customize › Colour draws it; every field is read from native's editor text. */
data class PaletteStackState(
    val text: String = "",
    val layers: List<String> = emptyList(),
    val room: Int = 0,
    val blend: String = "",
    val picks: List<PalettePick> = emptyList(),
)

/**
 * The palette stack (Customize › Colour › Palettes): the palettes every style takes its colours from, in
 * order, process-wide like the macro bank. The stack is native's text and every edit is a native call;
 * this store keeps the text and hands it to native on load and after each edit. An unset stack draws
 * the look's own palette. Each layer's amount is the look's (its `paletteAmount0..7` params).
 */
class PaletteStackStore internal constructor(
    private val repository: SettingsRepository<String>,
    private val scope: CoroutineScope,
    private val push: (String) -> Unit = { text -> bestEffort(TAG, "push palette stack") { PaletteNative.paletteStackSet(text) } },
    private val editorOf: (String) -> String = { PaletteNative.paletteStackEditor(it) },
) {
    private val _state = MutableStateFlow(PaletteStackState())
    val state: StateFlow<PaletteStackState> = _state

    // Set once the saved stack is read: an edit before it would start from "" and save over the real one.
    @Volatile private var loaded = false

    init {
        scope.launch {
            val saved = repository.loaded()
            _state.value = stateOf(saved)
            push(saved)
            loaded = true
        }
    }

    fun add(libraryIndex: Int) = edit { PaletteNative.paletteStackAddLibrary(it, libraryIndex) }

    fun addColours(
        name: String,
        rgb: List<Int>,
    ) = edit { PaletteNative.paletteStackAddColours(it, name, rgb.toIntArray()) }

    fun remove(layer: Int) = edit { PaletteNative.paletteStackRemove(it, layer) }

    fun move(
        layer: Int,
        delta: Int,
    ) = edit { PaletteNative.paletteStackMove(it, layer, delta) }

    fun setBlend(blend: String) = edit { PaletteNative.paletteStackSetBlend(it, blend) }

    internal fun edit(change: (String) -> String) {
        if (!loaded) return
        val text = runCatching { change(_state.value.text) }.getOrNull() ?: return
        if (text == _state.value.text) return
        _state.value = stateOf(text)
        push(text)
        scope.launch { repository.update { text } }
    }

    private fun stateOf(text: String): PaletteStackState = parse(text, runCatching { editorOf(text) }.getOrDefault(""))

    companion object {
        private const val TAG = "PaletteStackStore"
        internal const val KEY_STACK = "palette_stack"

        /** A backup files the stack under Creative, with the looks it colours. */
        internal val KEYS: Set<String> = setOf(KEY_STACK)

        internal val PREF_KEYS = prefKeys(GeodePrefsFiles.GENERAL) { portable(PrefType.STRING, KEY_STACK) }

        /** Splits native's editor text: the `palettestack` header, then `layer` and `pick` rows. */
        fun parse(
            text: String,
            editor: String,
        ): PaletteStackState {
            var room = 0
            var blend = ""
            val layers = mutableListOf<String>()
            val picks = mutableListOf<PalettePick>()
            editor.lineSequence().forEach { line ->
                val f = line.split('|')
                when (f[0]) {
                    "palettestack" -> {
                        room = f.getOrNull(ROOM_FIELD)?.toIntOrNull() ?: 0
                        blend = f.getOrNull(BLEND_FIELD).orEmpty()
                    }
                    "layer" -> layers += f.getOrNull(NAME_FIELD).orEmpty()
                    "pick" -> f.getOrNull(1)?.toIntOrNull()?.let { picks += PalettePick(it, f.getOrNull(NAME_FIELD).orEmpty()) }
                }
            }
            return PaletteStackState(text, layers, room, blend, picks)
        }

        private const val NAME_FIELD = 2
        private const val ROOM_FIELD = 3
        private const val BLEND_FIELD = 4
    }
}

/** The saved stack in `geode-prefs`: one string, normalized by native when it is read. */
class PaletteStackCodec(
    private val normalize: (String) -> String = { PaletteNative.paletteStackNormalize(it) },
) : PrefsCodec<String> {
    override val defaults = ""

    override val keys get() = PaletteStackStore.PREF_KEYS

    override fun read(prefs: SharedPreferences): String {
        val stored = prefs.getString(PaletteStackStore.KEY_STACK, null).orEmpty()
        return runCatching { normalize(stored) }.getOrDefault(stored)
    }

    override fun write(
        editor: SharedPreferences.Editor,
        value: String,
    ) {
        editor.putString(PaletteStackStore.KEY_STACK, value)
    }
}

/**
 * A saved palette (Customize › Colour's your colours), held as its file's text; every field is native's read
 * of it (core/viz/LookFiles: the id rule, the defaults, the five-colour cap).
 */
class CustomPalette(
    val text: String,
) {
    val id: String by lazy { LooksNative.savedPaletteString(text, "id") }
    val name: String by lazy { LooksNative.savedPaletteString(text, "name") }
    val stops: List<Int> by lazy { LooksNative.savedPaletteStops(text).toList() }
    private val hues: FloatArray by lazy { LooksNative.savedPaletteHues(text) }
    val baseHue: Float get() = hues[0]
    val hueSpan: Float get() = hues[1]

    override fun equals(other: Any?): Boolean = other is CustomPalette && other.text == text

    override fun hashCode(): Int = text.hashCode()
}

/** Saved palette [palette] as the look's own palette. */
fun SceneParams.withSavedPalette(palette: CustomPalette): SceneParams = withSavedPalette(palette.text, palette.id)

/** The saved palettes' files as Customize reads and writes them: [PaletteStore], or a JVM test's stand-in (no libgeode there). */
interface SavedPaletteFiles {
    fun list(): List<CustomPalette>

    fun save(palette: CustomPalette): CustomPalette

    fun delete(id: String)
}

/**
 * The saved palettes' folder (files/palettes/<id>.json): bytes in and out. What a file holds, its name, its
 * migration to the current id rule and the list's order are native (core/viz/LookFiles).
 */
class PaletteStore(
    context: Context,
) : SavedPaletteFiles {
    private val dir = File(context.filesDir, "palettes").apply { mkdirs() }

    init {
        files().forEach { f ->
            val text = f.text()?.let(LooksNative::savedPaletteMigrate) ?: return@forEach
            val target = File(dir, CustomPalette(text).id + ".json")
            if (target.name != f.name && !target.exists() && AtomicWrite.text(target, text)) f.delete()
        }
    }

    override fun list(): List<CustomPalette> {
        val read = files().mapNotNull { it.text()?.let(LooksNative::savedPaletteRead) }.map(::CustomPalette)
        return LooksNative.looksOrder(read.map { it.name }.toTypedArray(), true).map { read[it] }
    }

    override fun save(palette: CustomPalette): CustomPalette {
        val clean = sanitized(palette)
        AtomicWrite.text(File(dir, clean.id + ".json"), clean.text)
        return clean
    }

    override fun delete(id: String) {
        File(dir, LooksNative.savedPaletteIdFor(id) + ".json").delete()
    }

    private fun files(): List<File> = dir.listFiles().orEmpty().filter { it.isFile && it.extension == "json" }

    private fun File.text(): String? = runCatching { StoreFile.PALETTE.text(this) }.getOrNull()

    companion object {
        fun create(
            name: String,
            baseHue: Float,
            hueSpan: Float,
        ): CustomPalette = CustomPalette(LooksNative.savedPaletteCreate(name, baseHue, hueSpan, IntArray(0)))

        fun create(
            name: String,
            stops: List<Int>,
        ): CustomPalette = CustomPalette(LooksNative.savedPaletteCreate(name, 0f, 0f, stops.toIntArray()))

        fun sanitized(palette: CustomPalette): CustomPalette = CustomPalette(LooksNative.savedPaletteSanitize(palette.text) ?: palette.text)
    }
}
