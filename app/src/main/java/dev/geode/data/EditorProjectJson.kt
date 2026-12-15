package dev.geode.data

import dev.geode.editor.ProjectId
import dev.geode.editor.ProjectRender
import dev.geode.editor.ProjectTemplate
import dev.geode.editor.StudioProject
import dev.geode.engine.bridge.StudioNative
import dev.geode.export.ExportCodec
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * The on-disk shapes of the Studio model: a [StudioProject] (a project folder's `project.json`: the
 * edit plus kind, export settings and renders) and a [ProjectTemplate] (a template folder's
 * `template.json`). The kind and the edit are native's documents (`core/studio`): native reads them,
 * with their defaults, order and unknown tags, and this file embeds the JSON it hands back as it is.
 * A part native refuses fails the read, and a file from a newer app is refused rather than half-read.
 *
 * A folder can arrive in a restored backup, so a file is held to [MAX_FILE_BYTES] before it is read whole, and its
 * renders and texts to the caps below before a project is made of them; one past any of them fails the read like
 * any other unreadable file.
 */
internal object EditorProjectJson {
    /** Version of `project.json` and `template.json`; the edit carries its own. */
    const val FOLDER_VERSION = 1

    /** A project is its edit plus a short list of renders: kilobytes. Nothing the app writes comes near this. */
    const val MAX_FILE_BYTES = 4L * 1024 * 1024
    const val MAX_RENDERS = 2000
    const val MAX_NAME_CHARS = 512
    const val MAX_URI_CHARS = 4096

    /** [file]'s text, refused before it is read when it is larger than a project or template file. */
    fun readText(file: File): String {
        require(file.length() <= MAX_FILE_BYTES) { "Studio file of ${file.length()} bytes" }
        return file.readText()
    }

    /** The URIs a `project.json` lists as renders, read without native (which the kind and the edit need). */
    fun renderUris(file: File): List<String> =
        JSONObject(readText(file)).optJSONArray("renders").items { it.getString("uri") }.filter { it.length <= MAX_URI_CHARS }

    fun projectToJson(p: StudioProject): String =
        JSONObject()
            .put("version", FOLDER_VERSION)
            .put("id", p.id.value)
            .put("name", p.name)
            .put("kind", JSONObject(p.kind))
            .put("destination", p.destination.name)
            .put("export", export(p.export))
            .put("createdAtMs", p.createdAtMs)
            .put("updatedAtMs", p.updatedAtMs)
            .putOpt("templateId", p.templateId?.value)
            .put("renders", JSONArray(p.renders.map(::render)))
            .put("edit", JSONObject(p.edit))
            .toString(2)

    fun projectFromJson(json: String): StudioProject {
        val o = JSONObject(json)
        require(o.optInt("version", FOLDER_VERSION) <= FOLDER_VERSION) { "Studio project from a newer app" }
        return StudioProject(
            id = ProjectId(bounded(o.getString("id"), MAX_NAME_CHARS, "id")),
            name = bounded(o.optString("name", ""), MAX_NAME_CHARS, "name"),
            kind = kind(o),
            edit = edit(o),
            destination = ExportDestination.byName(o.stringOrNull("destination")),
            export = o.optJSONObject("export")?.let(::export) ?: ExportDefaults(),
            renders = o.optJSONArray("renders").items(::render),
            createdAtMs = o.optLong("createdAtMs", 0L),
            updatedAtMs = o.optLong("updatedAtMs", 0L),
            templateId = o.stringOrNull("templateId")?.let { ProjectId(bounded(it, MAX_NAME_CHARS, "template id")) },
        )
    }

    fun templateFromJson(json: String): ProjectTemplate {
        val o = JSONObject(json)
        require(o.optInt("version", FOLDER_VERSION) <= FOLDER_VERSION) { "Studio template from a newer app" }
        return ProjectTemplate(
            id = ProjectId(bounded(o.getString("id"), MAX_NAME_CHARS, "id")),
            name = bounded(o.optString("name", ""), MAX_NAME_CHARS, "name"),
            kind = kind(o),
            edit = edit(o),
            destination = ExportDestination.byName(o.stringOrNull("destination")),
            export = o.optJSONObject("export")?.let(::export) ?: ExportDefaults(),
            lengthMs = o.optLong("lengthMs", 0L),
            createdAtMs = o.optLong("createdAtMs", 0L),
        )
    }

    private fun kind(o: JSONObject): String =
        requireNotNull(StudioNative.studioKindRead(o.optJSONObject("kind")?.toString())) { "unknown Studio project kind" }

    private fun edit(o: JSONObject): String =
        requireNotNull(StudioNative.studioEditRead(o.optJSONObject("edit")?.toString())) { "unreadable Studio edit" }

    private fun export(d: ExportDefaults): JSONObject =
        JSONObject()
            .put("quality", d.quality.name)
            .put("fps", d.fps)
            .put("ratio", d.ratio.name)
            .put("loopSafe", d.loopSafe)
            .put("codec", d.codec.name)
            .put("loudnessTargetId", d.loudnessTargetId)
            .put("saveTo", d.saveTo.encode())

    /** Unknown or missing values fall back one by one, so a project never fails to open over its export settings. */
    private fun export(o: JSONObject): ExportDefaults {
        val d = ExportDefaults()
        return ExportDefaults(
            quality = enumOr(o.optString("quality"), d.quality),
            fps = ExportFps.read(o.optInt("fps", d.fps), d.fps),
            ratio = enumOr(o.optString("ratio"), d.ratio),
            loopSafe = o.optBoolean("loopSafe", d.loopSafe),
            codec = enumOr(o.optString("codec"), ExportCodec.H264),
            loudnessTargetId = o.stringOrNull("loudnessTargetId") ?: d.loudnessTargetId,
            saveTo = SaveTarget.decode(o.stringOrNull("saveTo")),
        )
    }

    private fun render(r: ProjectRender): JSONObject =
        JSONObject()
            .put("uri", r.uri)
            .put("label", r.label)
            .put("createdAtMs", r.createdAtMs)
            .put("durationMs", r.durationMs)

    private fun render(o: JSONObject): ProjectRender =
        ProjectRender(
            uri = bounded(o.getString("uri"), MAX_URI_CHARS, "render uri"),
            label = bounded(o.optString("label", ""), MAX_NAME_CHARS, "render label"),
            createdAtMs = o.optLong("createdAtMs", 0L),
            durationMs = o.optLong("durationMs", 0L),
        )

    private inline fun <reified T : Enum<T>> enumOr(
        name: String,
        fallback: T,
    ): T = enumValues<T>().firstOrNull { it.name == name } ?: fallback

    private fun JSONObject.stringOrNull(key: String): String? = if (has(key) && !isNull(key)) getString(key) else null

    private fun bounded(
        text: String,
        max: Int,
        what: String,
    ): String {
        require(text.length <= max) { "Studio $what of ${text.length} characters" }
        return text
    }

    private fun <T> JSONArray?.items(read: (JSONObject) -> T): List<T> {
        if (this == null) return emptyList()
        require(length() <= MAX_RENDERS) { "Studio project lists ${length()} renders" }
        return List(length()) { read(getJSONObject(it)) }
    }
}
