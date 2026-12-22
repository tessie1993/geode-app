package dev.geode.ui

import dev.geode.engine.bridge.ModulationNative
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt

/*
 * What the modulation screens read out of native's matrix text, and the drawing maths they share with it.
 * No rule about playback lives here: native plays the matrix, this only shapes what it hands back.
 */

/** The LFO kind that draws the shape; every other kind (`lfoKind` rows) makes its own values. */
internal const val LFO_KIND_SHAPE = 0

/** The LFO mode that runs free; the others restart on the trigger. */
internal const val LFO_MODE_FREE = 0

/** A shape native needs at least this many points for. */
internal const val MIN_SHAPE_POINTS = 2

/** The retired wave speed and depth targets: they write nothing, so no picker lists them. */
internal val DEAD_TARGETS: IntRange = 39..44

/** Customize's lock key for the waves, which is also what Pro gates modulation by, as it gated the Waves card. */
internal const val MOD_PRO_KEY = "@waves"

/** The Customize panel pieces the modulation screens replace. */
private val REPLACED_PIECES = setOf("@waves", "@envelopes")

/** False for a section that holds nothing but what the modulation screens replaced. */
internal fun CustomizeSection.drawsSomething(): Boolean = controls.any { it !in REPLACED_PIECES }

/** A matrix row's sources as native codes them. */
internal sealed interface ModSourceRef {
    data object None : ModSourceRef

    data class Lfo(
        val index: Int,
    ) : ModSourceRef

    data class Env(
        val index: Int,
    ) : ModSourceRef

    /** [ordinal] is a `react` row's. */
    data class Sound(
        val ordinal: Int,
    ) : ModSourceRef

    val code: Int
        get() =
            when (this) {
                None -> 0
                is Lfo -> index + 1
                is Env -> ModulationNative.MATRIX_ENV_CODE + index
                is Sound -> ModulationNative.MATRIX_SOUND_CODE + ordinal
            }

    companion object {
        fun of(code: Int): ModSourceRef =
            when {
                code in 1..ModulationNative.MATRIX_LFOS -> Lfo(code - 1)
                code - ModulationNative.MATRIX_ENV_CODE in 0 until ModulationNative.MATRIX_ENVS ->
                    Env(code - ModulationNative.MATRIX_ENV_CODE)
                code >= ModulationNative.MATRIX_SOUND_CODE -> Sound(code - ModulationNative.MATRIX_SOUND_CODE)
                else -> None
            }
    }
}

/** One matrix row, from `modMatrixRowValues`. */
internal data class MatrixRow(
    val on: Boolean,
    val source: Int,
    val dest: Int,
    val amount: Float,
    val bipolar: Boolean,
    val curve: Int,
    val knob: Int,
    val aux: Int,
    val auxInvert: Boolean,
    val reaches: Boolean,
) {
    companion object {
        fun of(values: FloatArray): MatrixRow {
            fun at(i: Int) = values.getOrElse(i) { 0f }

            fun flag(i: Int) = at(i) > HALF
            return MatrixRow(
                on = flag(ModulationNative.MATRIX_ROW_ON),
                source = at(ModulationNative.MATRIX_ROW_SOURCE).roundToInt(),
                dest = at(ModulationNative.MATRIX_ROW_DEST).roundToInt(),
                amount = at(ModulationNative.MATRIX_ROW_AMOUNT),
                bipolar = flag(ModulationNative.MATRIX_ROW_BIPOLAR),
                curve = at(ModulationNative.MATRIX_ROW_CURVE).roundToInt(),
                knob = at(ModulationNative.MATRIX_ROW_KNOB).roundToInt(),
                aux = at(ModulationNative.MATRIX_ROW_AUX).roundToInt(),
                auxInvert = flag(ModulationNative.MATRIX_ROW_AUX_INVERT),
                reaches = flag(ModulationNative.MATRIX_ROW_REACHES),
            )
        }
    }
}

private const val HALF = 0.5f

/** Every row of the matrix [text] as it stands on [styleId]. */
internal fun matrixRows(
    text: String,
    styleId: String,
): List<MatrixRow> =
    List(ModulationNative.modMatrixRowCount(text)) {
        MatrixRow.of(ModulationNative.modMatrixRowValues(text, it, styleId))
    }

/** Which sources move each destination, counting only rows that are switched on. */
internal fun modulatedBy(rows: List<MatrixRow>): Map<Int, List<Int>> =
    rows
        .filter { it.on && it.dest != 0 }
        .groupBy({ it.dest }, { it.source })
        .mapValues { it.value.distinct() }

/**
 * The scene params whose target goes by its first-shipped name rather than the field's (core/viz/modulation/ModTable's
 * frozen `kLegacy`; `ModMatrixModelTest` holds this to it). Every other target is named as its field.
 */
internal val LEGACY_TARGET_NAMES: Map<String, String> =
    mapOf(
        "speed" to "SPEED",
        "zoom" to "ZOOM",
        "rotation" to "ROTATION",
        "sway" to "SWAY",
        "driftX" to "DRIFT_X",
        "driftY" to "DRIFT_Y",
        "warp" to "WARP",
        "ripple" to "RIPPLE",
        "morph" to "MORPH",
        "twist" to "TWIST",
        "tile" to "TILE",
        "posterize" to "POSTERIZE",
        "colorShift" to "COLOR_SHIFT",
        "paletteAmount1" to "PALETTE_MIX",
        "saturation" to "SATURATION",
        "brightness" to "BRIGHTNESS",
        "intensity" to "INTENSITY",
        "bloom" to "BLOOM",
        "temperature" to "TEMPERATURE",
        "turbulence" to "TURBULENCE",
        "chromaAb" to "CHROMA_AB",
        "vignette" to "VIGNETTE",
        "fisheye" to "FISHEYE",
        "particleSize" to "PARTICLE_SIZE",
        "trailLength" to "TRAIL_LENGTH",
        "fluidCurl" to "FLUID_CURL",
        "fluidSplatRadius" to "FLUID_RADIUS",
        "fluidSplatForce" to "FLUID_FORCE",
        "fluidBloomIntensity" to "FLUID_GLOW",
        "fluidDensityDissipation" to "FLUID_FADE",
        "fluidCatchPull" to "FLUID_CATCH_PULL",
        "fluidCatchRadius" to "FLUID_CATCH_RADIUS",
        "flowStrength" to "FLOW_STRENGTH",
        "camFly" to "CAM_FLY",
        "camOrbit" to "CAM_ORBIT",
        "camPush" to "CAM_PUSH",
        "camYaw" to "CAM_YAW",
        "camPitch" to "CAM_PITCH",
        "camRoll" to "CAM_ROLL",
        "camFov" to "CAM_FOV",
        "camShake" to "CAM_SHAKE",
        "flowCurl" to "FLOW_CURL",
        "flowForce" to "FLOW_FORCE",
        "endlessZoomSpeed" to "DIVE_SPEED",
        "diveTwist" to "DIVE_TWIST",
        "diveAimX" to "DIVE_AIM_X",
        "diveAimY" to "DIVE_AIM_Y",
        "paletteAmount0" to "PALETTE_AMOUNT_1",
        "paletteAmount2" to "PALETTE_AMOUNT_3",
        "paletteAmount3" to "PALETTE_AMOUNT_4",
        "paletteAmount4" to "PALETTE_AMOUNT_5",
        "paletteAmount5" to "PALETTE_AMOUNT_6",
        "paletteAmount6" to "PALETTE_AMOUNT_7",
        "paletteAmount7" to "PALETTE_AMOUNT_8",
        "paletteShift" to "PALETTE_SHIFT",
        "kaleidoFolds" to "KALEIDO_FOLDS",
        "layerMix" to "LAYER_MIX",
        "simFluid" to "SIM_FLUID",
        "simParticles" to "SIM_PARTICLES",
        "simForce" to "SIM_FORCE",
        "simLayerOrder" to "SIM_LAYER_ORDER",
        "spawn" to "SPAWN",
        "fractal" to "FRACTAL",
        "frontLayer" to "FRONT_LAYER",
        "backLayer" to "BACK_LAYER",
        "formula" to "FORMULA",
        "shapes" to "SHAPES",
        "shadow" to "SHADOW",
        "escapeColor" to "ESCAPE_COLOR",
        "life" to "LIFE",
    )

/** The target ordinal that moves the scene param [field], from the catalog's `target` rows; null for none. */
internal fun targetOfField(
    field: String,
    targets: List<ModWord> = ModCatalog.words("target"),
): Int? {
    val name = LEGACY_TARGET_NAMES[field] ?: field
    return targets.firstOrNull { it.name == name && it.ordinal != 0 }?.ordinal
}

/** Targets whose picker words are not their Customize control's key, by saved name: the key, to group them by. */
internal val TARGET_CONTROL_KEYS: Map<String, String> =
    mapOf(
        "WARP" to "Domain warp",
        "CHROMA_AB" to "Chromatic aberration",
        "CAM_FLY" to "Fly speed",
        "CAM_ORBIT" to "Swing",
        "CAM_PUSH" to "Push in",
        "CAM_YAW" to "Look turn",
        "CAM_PITCH" to "Look tilt",
        "CAM_ROLL" to "Roll",
        "CAM_FOV" to "Field of view",
        "CAM_SHAKE" to "Handheld shake",
        "FLOW_CURL" to "Flow curl",
        "FLOW_FORCE" to "Flow force",
        "DIVE_SPEED" to "Dive speed",
        "DIVE_AIM_X" to "Dive aim X",
        "DIVE_AIM_Y" to "Dive aim Y",
        "PALETTE_MIX" to "Palette",
        "PALETTE_AMOUNT_1" to "Palette",
        "PALETTE_AMOUNT_3" to "Palette",
        "PALETTE_AMOUNT_4" to "Palette",
        "PALETTE_AMOUNT_5" to "Palette",
        "PALETTE_AMOUNT_6" to "Palette",
        "PALETTE_AMOUNT_7" to "Palette",
        "PALETTE_AMOUNT_8" to "Palette",
    )

private const val STYLE_PREFIX = "Style · "

/**
 * [targets] under the Customize category whose control each is ([categoryOf], by control key), in the order the
 * categories first appear in [order]; a target no category holds goes under [other].
 */
internal fun groupTargets(
    targets: List<ModWord>,
    categoryOf: Map<String, String>,
    order: List<String>,
    other: String,
): List<Pair<String, List<ModWord>>> {
    val grouped =
        targets.groupBy { word ->
            val key = TARGET_CONTROL_KEYS[word.name] ?: word.label.removePrefix(STYLE_PREFIX)
            categoryOf[key] ?: other
        }
    return (order + other).distinct().mapNotNull { title -> grouped[title]?.let { title to it } }
}

/** One point of an LFO's shape: [x] and [y] 0..1, [curve] -1..1 the bend of the segment leaving it. */
internal data class ShapePoint(
    val x: Float,
    val y: Float,
    val curve: Float,
)

private const val FIELDS_PER_POINT = 3

internal fun shapePoints(packed: FloatArray): List<ShapePoint> =
    List(packed.size / FIELDS_PER_POINT) {
        ShapePoint(packed[it * FIELDS_PER_POINT], packed[it * FIELDS_PER_POINT + 1], packed[it * FIELDS_PER_POINT + 2])
    }

internal fun packShape(points: List<ShapePoint>): FloatArray {
    val out = FloatArray(points.size * FIELDS_PER_POINT)
    points.forEachIndexed { i, p ->
        out[i * FIELDS_PER_POINT] = p.x
        out[i * FIELDS_PER_POINT + 1] = p.y
        out[i * FIELDS_PER_POINT + 2] = p.curve
    }
    return out
}

private const val BEND_BASE = 8f

/** Native's segment curve (core/viz/modulation/ModMatrix `bend`): above 0 moves fast first, below 0 slow first. */
internal fun bend(
    t: Float,
    curve: Float,
): Float {
    val x = t.coerceIn(0f, 1f)
    val c = curve.coerceIn(-1f, 1f)
    if (c == 0f) return x
    val k = BEND_BASE.pow(abs(c))
    return if (c > 0f) 1f - (1f - x).pow(k) else x.pow(k)
}

/** The shape's height at [phase], as native reads it. */
internal fun shapeAt(
    points: List<ShapePoint>,
    phase: Float,
): Float {
    if (points.isEmpty()) return 0f
    val at = phase.coerceIn(0f, 1f)
    var i = 0
    while (i + 1 < points.size && points[i + 1].x <= at) i++
    val a = points[i]
    val b = points.getOrNull(i + 1) ?: return a.y
    val width = b.x - a.x
    if (width <= 1e-6f) return b.y
    return a.y + (b.y - a.y) * bend((at - a.x) / width, a.curve)
}

/** [points] with one more at [x], [y], keeping them in x order; also where it landed. */
internal fun addPoint(
    points: List<ShapePoint>,
    x: Float,
    y: Float,
): Pair<List<ShapePoint>, Int> {
    val at = points.indexOfFirst { it.x > x }.let { if (it < 0) points.size - 1 else it }.coerceAtLeast(1)
    val out = points.toMutableList()
    out.add(at, ShapePoint(x.coerceIn(0f, 1f), y.coerceIn(0f, 1f), 0f))
    return out to at
}

/** Point [index] moved, held between its neighbours so it keeps its place; the two ends keep their x. */
internal fun movePoint(
    points: List<ShapePoint>,
    index: Int,
    x: Float,
    y: Float,
): List<ShapePoint> {
    val old = points.getOrNull(index) ?: return points
    val nextX =
        when (index) {
            0, points.lastIndex -> old.x
            else -> x.coerceIn(points[index - 1].x, points[index + 1].x)
        }
    return points.toMutableList().also { it[index] = old.copy(x = nextX, y = y.coerceIn(0f, 1f)) }
}

/** The beat lengths the division picker offers, in beats (a beat is a quarter note), shortest first. */
internal val LFO_DIVISIONS: List<Float> = listOf(0.0625f, 0.125f, 0.25f, 0.5f, 1f, 2f, 4f, 8f, 16f, 32f)

/** [value] 0..1 along [range] on a log scale, for rates that span several decades; [range] starts above 0. */
internal fun logValue(
    value: Float,
    range: ClosedFloatingPointRange<Float>,
): Float = exp(ln(range.start) + (ln(range.endInclusive) - ln(range.start)) * value.coerceIn(0f, 1f))

internal fun logPosition(
    value: Float,
    range: ClosedFloatingPointRange<Float>,
): Float = ((ln(value.coerceIn(range.start, range.endInclusive)) - ln(range.start)) / (ln(range.endInclusive) - ln(range.start)))
