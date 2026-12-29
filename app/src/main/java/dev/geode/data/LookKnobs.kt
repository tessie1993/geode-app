package dev.geode.data

import dev.geode.model.StyleKnob
import dev.geode.model.StyleKnobs

/**
 * What the app does with where a person left the knobs of every style, one text ([VizUiState.styleKnobs]): [StyleKnobs]
 * with the app's [assets] in hand. The first call reads the knobs' files, so the container [load]s them as the app starts;
 * from then on each call is a lookup, for any thread.
 */
class LookKnobs(
    private val assets: Any,
) {
    /** Reads the knobs' files. Not on the main thread. */
    fun load() {
        of(NativeLookDefaults.sceneId)
    }

    /** The style's eight, in screen order. */
    fun of(styleId: String): List<StyleKnob> = StyleKnobs.of(assets, styleId)

    /** Where [saved] has each of the style's knobs, by id. */
    fun values(
        saved: String,
        styleId: String,
    ): Map<String, Float> = StyleKnobs.values(assets, saved, styleId)

    /** The style's knobs that are off their rest, by id: what a preset keeps. */
    fun turned(
        saved: String,
        styleId: String,
    ): Map<String, Float> {
        if (saved.isEmpty()) return emptyMap()
        val rest = of(styleId).associate { it.id to it.rest }
        return values(saved, styleId).filter { (id, value) -> value != rest[id] }
    }

    /** [saved] with one knob of the style at [value]. */
    fun turn(
        saved: String,
        styleId: String,
        knobId: String,
        value: Float,
    ): String = StyleKnobs.turn(assets, saved, styleId, knobId, value)

    /** [saved] with the style's knobs at rest. */
    fun reset(
        saved: String,
        styleId: String,
    ): String = if (saved.isEmpty()) saved else StyleKnobs.reset(saved, styleId)

    /** [saved] with the style's knobs where [turned] has them and the rest of them at rest. */
    fun put(
        saved: String,
        styleId: String,
        turned: Map<String, Float>,
    ): String = turned.entries.fold(reset(saved, styleId)) { text, (id, value) -> turn(text, styleId, id, value) }

    /** Whether the stage shows [preset] as it was saved: its style, its params and its knobs. */
    fun shows(
        viz: VizUiState,
        preset: Preset,
    ): Boolean = viz.sceneId == preset.sceneId && viz.params == preset.params && turned(viz.styleKnobs, viz.sceneId) == preset.knobs
}
