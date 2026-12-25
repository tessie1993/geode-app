package dev.geode.model

import dev.geode.engine.bridge.ParamsNative

/**
 * One look's scene params, opaque: the `geode_viz_set_params` frame native fills. The shell knows no param: which
 * exist, their slots, kinds, defaults, ranges, clamps and codecs are native (core/viz/Params, ParamTable.inc,
 * ParamsJson). To read one it asks native for the value by its name, to move one it asks native for the edited
 * frame, and it hands the frame across; a new ParamTable.inc row needs no Kotlin edit.
 */
class SceneParams private constructor(
    private val frame: FloatArray,
) {
    /** Param [name] as native reads it from the frame, as a float; NaN for a name with no live row. */
    operator fun get(name: String): Float = reads.get(frame, name)

    /** Param [name] as the int native reads it as (`geode_params_get_int`). */
    fun int(name: String): Int = reads.int(frame, name)

    /** Param [name] as the flag native reads it as (`geode_params_get_flag`). */
    fun flag(name: String): Boolean = reads.flag(frame, name)

    /** These params with [name] set to [value]. Throws for a name with no live row. */
    fun with(
        name: String,
        value: Float,
    ): SceneParams = SceneParams(checkNotNull(reads.set(frame, name, value)) { "no live scene param named $name" })

    fun with(
        name: String,
        value: Int,
    ): SceneParams = with(name, value.toFloat())

    fun with(
        name: String,
        on: Boolean,
    ): SceneParams = with(name, if (on) 1f else 0f)

    /** The frame, a copy, for a JNI call. */
    fun frame(): FloatArray = frame.copyOf()

    /** The frame into [out] (at least [FIELDS] long), for a per-frame push that keeps one array. */
    fun frameInto(out: FloatArray) {
        frame.copyInto(out)
    }

    /** The hue base of the look's palette: the override when set, else the built-in palette's (native). */
    val paletteBase: Float get() = ParamsNative.paramsPaletteBase(int("palette"), get("paletteBaseOverride"))

    val paletteRange: Float get() = ParamsNative.paramsPaletteRange(int("palette"), get("paletteRangeOverride"))

    /**
     * These params (a look) as they replace the live [current]: the input preferences stay [current]'s (native's
     * kInput rows), the rest is this look's.
     */
    fun keepingInputsOf(current: SceneParams): SceneParams = SceneParams(ParamsNative.paramsKeepInputs(current.frame, frame))

    override fun equals(other: Any?): Boolean = other is SceneParams && other.frame.contentEquals(frame)

    override fun hashCode(): Int = frame.contentHashCode()

    override fun toString(): String = "SceneParams(${frame.size} slots)"

    /** The frame's questions. The app asks native; a JVM test, which cannot load the library, installs its own. */
    interface Reads {
        fun defaults(): FloatArray

        fun get(
            frame: FloatArray,
            name: String,
        ): Float

        fun set(
            frame: FloatArray,
            name: String,
            value: Float,
        ): FloatArray?

        fun int(
            frame: FloatArray,
            name: String,
        ): Int

        fun flag(
            frame: FloatArray,
            name: String,
        ): Boolean
    }

    private object Native : Reads {
        override fun defaults(): FloatArray = ParamsNative.paramsDefaults()

        override fun get(
            frame: FloatArray,
            name: String,
        ): Float = ParamsNative.paramsGet(frame, name)

        override fun set(
            frame: FloatArray,
            name: String,
            value: Float,
        ): FloatArray? = ParamsNative.paramsSet(frame, name, value)

        override fun int(
            frame: FloatArray,
            name: String,
        ): Int = ParamsNative.paramsGetInt(frame, name)

        override fun flag(
            frame: FloatArray,
            name: String,
        ): Boolean = ParamsNative.paramsGetFlag(frame, name)
    }

    companion object {
        @Volatile
        private var reads: Reads = Native

        @Volatile
        private var defaults: SceneParams? = null

        /** Asks [next] from now on and forgets the kept defaults. */
        fun install(next: Reads) {
            reads = next
            defaults = null
        }

        /** Every param at its native default; asked once and kept. */
        val DEFAULT: SceneParams
            get() = defaults ?: SceneParams(reads.defaults()).also { defaults = it }

        /** The frame's float count, native's. */
        val FIELDS: Int get() = DEFAULT.frame.size

        /** A frame as native read it (a preset, a template's look, Undo's). */
        fun read(values: FloatArray): SceneParams = SceneParams(values.copyOf(FIELDS))
    }
}
