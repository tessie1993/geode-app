package dev.geode.ui

import dev.geode.data.AutoVisualsPrefsStore
import dev.geode.data.LookKnobs
import dev.geode.data.MemoryPrefs
import dev.geode.data.Preset
import dev.geode.data.VizStateStore
import dev.geode.model.TestCatalogue
import dev.geode.model.TestKnobs
import dev.geode.model.VizPlaylistEntry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job

/** The look on screen as the app holds it, over prefs in memory, for JVM tests of what changes and saves it. */
internal class TestLooks {
    init {
        TestCatalogue.install()
        TestKnobs.install()
    }

    val knobs = LookKnobs(Any())

    val prefs = MemoryPrefs()
    val texts = MemoryLooks()

    /** The styles Undo has a look of, the last change last. */
    val undoable get() = undone.map { it.first.substringBefore('\n') }

    private val undone = mutableListOf<Pair<String, FloatArray>>()

    /** Undo over a list in place of native's: every change is its own entry, and the frame is put back as it was. */
    val history =
        LookHistory(
            { before, style, _, _ -> undone.add(style to before).let { 1 } },
            { into -> undone.removeLastOrNull()?.let { (style, frame) -> frame.copyInto(into).let { style } } },
            { if (undone.isEmpty()) 0 else 1 },
            { 0L },
        )

    private var store = open()
    var visual = controller()
        private set

    val shown get() = store.state.value

    private fun open() =
        VizStateStore(
            prefs,
            // Ended, so nothing is written behind the test: it flushes what it wants saved.
            CoroutineScope(Job().apply { cancel() }),
            AutoVisualsPrefsStore(prefs, SameAuto),
            texts,
        )

    private fun controller() =
        VisualSettingsController(
            store,
            object : VisualSettingsController.Host {
                override val presetMorphSeconds = 0f
            },
            knobs,
            history,
        )

    /** Saves what is pending and starts over from the prefs, as a new process does. */
    fun restart() {
        store.flushIfDirty()
        store = open()
        visual = controller()
    }
}

/** Stands in for native's look text, which a JVM test cannot load: each written look is found again by its text. */
internal class MemoryLooks : VizStateStore.Looks {
    private val written = mutableMapOf<String, Preset>()

    override val bundled: List<Preset> = emptyList()

    override fun read(text: String): Preset = written.getValue(text)

    override fun write(look: Preset): String = "${look.sceneId} ${look.hashCode()}".also { written[it] = look }
}

/** Auto's saved shape as it stands: what it does is native's (shell_prefs_test). */
private object SameAuto : AutoVisualsPrefsStore.Rules {
    override fun entriesFromJson(json: String): List<VizPlaylistEntry> = emptyList()

    override fun entriesToJson(entries: List<VizPlaylistEntry>): String = "[]"

    override fun apply(
        state: IntArray,
        stored: IntArray,
        has: BooleanArray,
        playlistCount: Int,
    ): IntArray = state
}
