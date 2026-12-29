package dev.geode.data

import org.json.JSONObject

/**
 * The knobs in the text of a preset or a video template: an object `knobs`, by knob id, beside the keys native writes
 * ([PresetStore.toJson], [TemplateCodec.create]). Only those off their rest are there, so a look that turned none is the
 * text it always was. A build that does not know the key skips it, and a text without it has every knob at rest. What a
 * value means and how far it may go is native's when the look goes up ([LookKnobs.put]).
 */
internal object PresetKnobs {
    private const val KEY = "knobs"

    /** More than a style has, and longer than an id is: past these the text is not one of ours. */
    private const val MOST = 16
    private const val LONGEST_ID = 64

    fun write(
        text: String,
        turned: Map<String, Float>,
    ): String {
        if (turned.isEmpty()) return text
        val knobs = JSONObject()
        turned.forEach { (id, value) -> knobs.put(id, value.toString().toDouble()) }
        return JSONObject(text).put(KEY, knobs).toString(2)
    }

    /** The knobs in [text], a preset native has read; those that make no sense are left out. */
    fun read(text: String): Map<String, Float> {
        if ("\"$KEY\"" !in text) return emptyMap()
        val knobs = runCatching { JSONObject(text).optJSONObject(KEY) }.getOrNull() ?: return emptyMap()
        return knobs
            .keys()
            .asSequence()
            .filter { it.length <= LONGEST_ID }
            .map { it to knobs.optDouble(it).toFloat() }
            .filter { (_, value) -> value.isFinite() }
            .take(MOST)
            .toMap()
    }
}
