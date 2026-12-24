package dev.geode.data

import android.content.SharedPreferences
import dev.geode.engine.bridge.DirectorNative
import dev.geode.model.ImportLimits
import dev.geode.model.StyleCatalogue
import dev.geode.model.StyleKnobs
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
     * The style the user last chose, held while the Styles grid previews another one.
     *
     * A preview puts its style in [state] so the stage shows it, but it is not a choice yet: a
     * slider moved meanwhile still persists, and must not save the previewed style with it (a
     * locked Pro style would then come back after a restart, only to be swapped out again).
     */
    @Volatile
    var committedSceneId: String? = null

    // What the last write put on disk: an unchanged look is not written again.
    private var written: List<Any?>? = null

    private val coalescer =
        WriteCoalescer(scope, PERSIST_QUIET_MS, PERSIST_MAX_WAIT_MS, Dispatchers.IO) { write() }

    private fun restore(store: AutoVisualsPrefsStore): VizUiState {
        val look = restoreLook(store)
        val knobs = StyleKnobs.parse(prefs.getString(KEY_STYLE_KNOBS, null), StyleCatalogue.ids)
        // The saved look's own knobs are the ones its style has.
        return look.copy(styleKnobs = knobs.without(look.sceneId))
    }

    private fun restoreLook(store: AutoVisualsPrefsStore): VizUiState {
        var base = store.applyTo(VizUiState(presets = looks.bundled))
        val transitionId = prefs.getString(KEY_TRANSITION_ID, null)
        if (transitionId != null) base = base.copy(transitionId = transitionId)
        if (prefs.contains(KEY_TRANSITION_DURATION_SEC)) {
            base = base.copy(transitionDurationSec = prefs.getFloat(KEY_TRANSITION_DURATION_SEC, base.transitionDurationSec))
        }
        val json = prefs.getString(KEY_LIVE_STATE, null) ?: return base
        return runCatching {
            val p = looks.read(json)
            savedShader = p.customShader?.takeIf { it.isNotEmpty() && ImportLimits.acceptsShader(it) }?.let { p.sceneId to it }
            base.copy(sceneId = p.sceneId, attack = p.attack, decay = p.decay, params = p.params)
        }.getOrDefault(base)
    }

    /** A look change: written once the changes pause, and at least every [PERSIST_MAX_WAIT_MS] through a long drag. */
    fun persist() = coalescer.request()

    fun flushIfDirty() = coalescer.flush()

    @Synchronized
    private fun write() {
        val shown = state.value
        // Under a preview the chosen style is saved, with its own knobs.
        val s = committedSceneId?.let(shown::onStyle) ?: shown
        val shader = shaderOf(s.sceneId)?.takeIf { it.isNotEmpty() }
        val json = looks.write(Preset("__live__", s.sceneId, s.attack, s.decay, shader, s.params))
        // Null, so no key at all, while no other style has a knob turned.
        val knobs = s.styleKnobs.text().ifEmpty { null }
        val now = listOf(json, s.transitionId, s.transitionDurationSec, knobs)
        if (now == written) return
        written = now
        prefs
            .edit()
            .putString(KEY_LIVE_STATE, json)
            .putString(KEY_STYLE_KNOBS, knobs)
            .putString(KEY_TRANSITION_ID, s.transitionId)
            .putFloat(KEY_TRANSITION_DURATION_SEC, s.transitionDurationSec)
            .commit()
    }

    private companion object {
        // The keys are LookStore's, which Cast reads the saved look through.
        const val KEY_LIVE_STATE = LookStore.KEY_LIVE_STATE
        const val KEY_STYLE_KNOBS = LookStore.KEY_STYLE_KNOBS
        const val KEY_TRANSITION_ID = LookStore.KEY_TRANSITION_ID
        const val KEY_TRANSITION_DURATION_SEC = LookStore.KEY_TRANSITION_DURATION_SEC
        const val PERSIST_QUIET_MS = 400L
        const val PERSIST_MAX_WAIT_MS = 2_000L
    }
}
