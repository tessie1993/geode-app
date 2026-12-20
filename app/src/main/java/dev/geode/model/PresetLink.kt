package dev.geode.model

import dev.geode.engine.bridge.LooksNative
import java.io.ByteArrayOutputStream
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream

/** A preset whole in one link. What is framed and what is accepted is native (core/viz/LookFiles); here only the packing. */
object PresetLink {
    val MAX_LINK_LENGTH: Int get() = LooksNative.presetLinkMaxLength()

    fun isPresetLink(text: String): Boolean = LooksNative.presetLinkIs(text)

    fun encode(json: String): String = LooksNative.presetLinkFrame(LinkPacking.pack(json))

    /** [encode], or null when the link is too long to share and a file should go instead. */
    fun shareable(json: String): String? = encode(json).takeIf(LooksNative::presetLinkFits)

    fun decode(text: String): String? {
        val payload = LooksNative.presetLinkPayload(text) ?: return null
        val cap = minOf(LooksNative.presetLinkMaxInflated(), ImportLimits.MAX_LINK_BODY_BYTES)
        return LinkPacking.unpack(payload, cap)?.takeIf(LooksNative::presetLinkBodyAccepted)
    }

    fun findIn(text: String): String? = LooksNative.presetLinkFind(text)
}

/**
 * What a look from outside (a link, a picked file) may hold before the shell takes it. Kotlin, not native, so
 * the refusal happens before the text is parsed, shown or handed to the GPU driver.
 */
object ImportLimits {
    /**
     * The longest custom shader accepted. No editor or core limit exists; the largest built-in source is
     * about 53 KB (assets/shaders/lib_glass.glsl), so twice that with room to spare.
     */
    const val MAX_SHADER_CHARS: Int = 128 * 1024

    /** core/viz/looks/LookFiles.hpp, kMaxPresetNameBytes: the store keeps no more of a name. */
    const val MAX_NAME_CHARS: Int = 100

    /**
     * The most a link's payload may unpack to. A link holds under 6 KB of gzip (kMaxLinkLength), which a
     * real look never packs past a few hundred KB; native's 4 MiB cap is left to hostile ones alone.
     */
    const val MAX_LINK_BODY_BYTES: Int = 512 * 1024

    /** core/viz/modulation/ReactionText.hpp, kMaxTextBytes and kMaxLines: past either, native reads no route list. */
    const val MAX_REACTION_TEXT_BYTES: Int = 256 * 1024
    const val MAX_REACTION_LINES: Int = 2048

    fun acceptsShader(shader: String?): Boolean = shader == null || shader.length <= MAX_SHADER_CHARS

    /** Whether reaction routes from outside (a backup) are small enough to store and hand to native. */
    fun acceptsReactionText(text: String): Boolean =
        text.length <= MAX_REACTION_TEXT_BYTES &&
            text.count { it == '\n' } <= MAX_REACTION_LINES &&
            text.toByteArray(Charsets.UTF_8).size <= MAX_REACTION_TEXT_BYTES

    /** [raw] trimmed and held to [MAX_NAME_CHARS], never ending on half a surrogate pair. */
    fun boundedName(raw: String): String {
        val name = raw.trim()
        if (name.length <= MAX_NAME_CHARS) return name
        val cut = name.substring(0, MAX_NAME_CHARS)
        return (if (cut.last().isHighSurrogate()) cut.dropLast(1) else cut).trimEnd()
    }
}

/** The bytes of a share link's payload: gzip, then URL-safe base64 without padding, and back. */
internal object LinkPacking {
    fun pack(text: String): String {
        val deflated = ByteArrayOutputStream()
        GZIPOutputStream(deflated).use { it.write(text.toByteArray(Charsets.UTF_8)) }
        return java.util.Base64
            .getUrlEncoder()
            .withoutPadding()
            .encodeToString(deflated.toByteArray())
    }

    /** The text [payload] packs, or null when it is not one or unpacks past [maxBytes]. */
    fun unpack(
        payload: String,
        maxBytes: Int,
    ): String? =
        runCatching {
            val bytes =
                java.util.Base64
                    .getUrlDecoder()
                    .decode(payload)
            GZIPInputStream(bytes.inputStream()).use { inflateBounded(it, maxBytes) }.toString(Charsets.UTF_8)
        }.getOrNull()

    private fun inflateBounded(
        gzip: GZIPInputStream,
        maxBytes: Int,
    ): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(16 * 1024)
        while (true) {
            val n = gzip.read(buffer)
            if (n < 0) return out.toByteArray()
            out.write(buffer, 0, n)
            if (out.size() > maxBytes) error("payload unpacks past $maxBytes bytes")
        }
    }
}
