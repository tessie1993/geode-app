package dev.geode.data

import android.content.SharedPreferences
import dev.geode.engine.bridge.DirectorNative
import dev.geode.model.ImportLimits
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow

internal class VizStateStore(
    private val prefs: SharedPreferences,
    private val scope: CoroutineScope,
    autoVisualsPrefsStore: AutoVisualsPrefsStore,
    private val shaderOf: (sceneId: String) -> String? = DirectorNative::shaderOverride,
    private val looks: Looks = NativeLooks,
) {
    /** The live look's text, both ways, and the bundled looks. The app asks native; a JVM test hands in its own. */
    interface Looks {
        val bundled: List<Preset>

        /** Throws when [text] is no look. */
        fun read(text: String): Preset

        fun write(look: Preset): String
    }

    private object NativeLooks : Looks {
        override val bundled: List<Preset> get() = BuiltInPresets.ALL

        override fun read(text: String): Preset = PresetStore.fromJson(text)

        override fun write(look: Preset): String = PresetStore.toJson(look)
    }

    /** The shader the saved look's style drew (a preset's own), as (style, source): the session hands it back to the stage. */
    var savedShader: Pair<String, String>? = null
        private set

    val state = MutableStateFlow(restore(autoVisualsPrefsStore))

    /**
     * The state whose look the user last chose, held while the Styles grid previews another style.
     *
     * A preview puts its style in [state] so the stage shows it, but it is not a choice yet: a write made
     * meanwhile saves this look and not the previewed one (a locked Pro style would then come back after a
     * restart, only to be swapped out again).
     */
    @Volatile
    var committed: VizUiState? = null

    // What the last write put on disk: an unchanged look is not written again.
    private var written: String? = null

    private val coalescer =
        WriteCoalescer(scope, PERSIST_QUIET_MS, PERSIST_MAX_WAIT_MS, Dispatchers.IO) { write() }

    private fun restore(store: AutoVisualsPrefsStore): VizUiState {
        val base = store.applyTo(VizUiState(presets = looks.bundled))
        val json = prefs.getString(LookStore.KEY_LIVE_STATE, null) ?: return base
        return runCatching {
            val p = looks.read(json)
            savedShader = p.customShader?.takeIf { it.isNotEmpty() && ImportLimits.acceptsShader(it) }?.let { p.sceneId to it }
            base.copy(sceneId = p.sceneId, attack = p.attack, decay = p.decay, params = p.params, modulation = p.modulation.orEmpty())
        }.getOrDefault(base)
    }

    /** A look change: written once the changes pause, and at least every [PERSIST_MAX_WAIT_MS] through a long drag. */
    fun persist() = coalescer.request()

    fun flushIfDirty() = coalescer.flush()

    @Synchronized
    private fun write() {
        val s = committed ?: state.value
        val shader = shaderOf(s.sceneId)?.takeIf { it.isNotEmpty() }
        val json = looks.write(Preset("__live__", s.sceneId, s.attack, s.decay, shader, s.params, s.modulation))
        if (json == written) return
        written = json
        prefs.edit().putString(LookStore.KEY_LIVE_STATE, json).commit()
    }

    private companion object {
        const val PERSIST_QUIET_MS = 400L
        const val PERSIST_MAX_WAIT_MS = 2_000L
    }
}
