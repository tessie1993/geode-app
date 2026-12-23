package dev.geode.engine.bridge

// The JNI declarations of geode_modulation_jni.cpp.
object ModulationNative {
    init {
        GeodeNative.ensureLoaded()
    }

    // The user's modulation (core/viz/modulation, api/geode_modulation_api.h): the modulation matrix (6 LFOs,
    // 4 envelopes, 32 routing rows) and the reaction routes. The shell holds each as the text it saves; native reads,
    // edits and plays them.

    /** What the editors show (geode_mod_catalog_text): every name, label, range and count, as a line table. */
    external fun modCatalogText(): String

    /**
     * The saved modulation as one matrix text: [lfos] is a matrix, or the waves saved before it, converted with the
     * envelopes [adsrs]. Null or broken text: the defaults.
     */
    external fun modMatrixRead(
        lfos: String?,
        adsrs: String?,
    ): String

    /** The user's saved routes as native reads them; null for text that is no route list (Auto). */
    external fun modReactionsRead(text: String?): String?

    /** LFO [lfo]'s [MATRIX_LFO_KIND]..[MATRIX_LFO_SHAPE] fields. Enums as catalog ordinals, -1 for none. */
    external fun modMatrixLfoValues(
        matrix: String,
        lfo: Int,
    ): FloatArray

    /** LFO [lfo]'s shape as x, y, curve triples, x and y 0..1, curve -1..1 for the segment leaving the point. */
    external fun modMatrixShape(
        matrix: String,
        lfo: Int,
    ): FloatArray

    /** Envelope [env]'s [MATRIX_ENV_ATTACK]..[MATRIX_ENV_TRACK] fields. */
    external fun modMatrixEnvValues(
        matrix: String,
        env: Int,
    ): FloatArray

    /** How many routing rows the matrix has, at most [MATRIX_ROWS]. */
    external fun modMatrixRowCount(matrix: String): Int

    /** Row [row]'s [MATRIX_ROW_ON]..[MATRIX_ROW_AUX_INVERT] fields, then 1 while its destination moves [styleId]. */
    external fun modMatrixRowValues(
        matrix: String,
        row: Int,
        styleId: String,
    ): FloatArray

    /** The target ordinals a row's destination picker lists on [styleId]. */
    external fun modMatrixDests(styleId: String): IntArray

    /** The playheads: [MATRIX_LFOS] phases, then [MATRIX_LFOS] values, then [MATRIX_ENVS] envelope values, all 0..1. */
    external fun modMatrixLive(): FloatArray

    /** The route editor's target ordinals on [styleId] ([picker] [MOD_PICKER_REACTION]). */
    external fun modTargetsOffered(
        styleId: String,
        picker: Int,
    ): IntArray

    /**
     * What plays on [styleId] (geode_mod_routes_playing): the user's [reactions] while the hand [mask] hands them the
     * matrix, else the style's own (null: Auto). [MOD_ROUTE_VALUES] per route.
     */
    external fun modRoutesPlaying(
        styleId: String,
        seed: Int,
        reactions: String?,
        mask: Int,
    ): FloatArray

    /**
     * One edit of the reactions (geode_mod_reactions_edit, [op] a `MOD_EDIT_*`). Returns the user's new routes
     * and writes the mask to save beside them to `outMask[0]`; null (and mask 0) when every route is Auto again.
     */
    external fun modReactionsEdit(
        styleId: String,
        seed: Int,
        reactions: String?,
        mask: Int,
        op: Int,
        a: Int,
        b: Int,
        value: Float,
        outMask: IntArray,
    ): String?

    // Mirrors of GEODE_MATRIX_*.
    const val MATRIX_LFOS: Int = 6
    const val MATRIX_ENVS: Int = 4
    const val MATRIX_ROWS: Int = 32
    const val MATRIX_SHAPE_POINTS: Int = 33

    const val MATRIX_LFO_KIND: Int = 0
    const val MATRIX_LFO_MODE: Int = 1
    const val MATRIX_LFO_SYNC: Int = 2
    const val MATRIX_LFO_HZ: Int = 3
    const val MATRIX_LFO_BEATS: Int = 4
    const val MATRIX_LFO_FEEL: Int = 5
    const val MATRIX_LFO_PHASE: Int = 6
    const val MATRIX_LFO_DELAY: Int = 7
    const val MATRIX_LFO_RISE: Int = 8
    const val MATRIX_LFO_SMOOTH: Int = 9
    const val MATRIX_LFO_TRIGGER: Int = 10
    const val MATRIX_LFO_SHAPE: Int = 11

    const val MATRIX_ENV_ATTACK: Int = 0
    const val MATRIX_ENV_HOLD: Int = 1
    const val MATRIX_ENV_DECAY: Int = 2
    const val MATRIX_ENV_SUSTAIN: Int = 3
    const val MATRIX_ENV_RELEASE: Int = 4
    const val MATRIX_ENV_ATTACK_CURVE: Int = 5
    const val MATRIX_ENV_DECAY_CURVE: Int = 6
    const val MATRIX_ENV_RELEASE_CURVE: Int = 7
    const val MATRIX_ENV_TRIGGER: Int = 8
    const val MATRIX_ENV_THRESHOLD: Int = 9
    const val MATRIX_ENV_GATE: Int = 10
    const val MATRIX_ENV_RETRIGGER: Int = 11
    const val MATRIX_ENV_TRACK: Int = 12

    const val MATRIX_ROW_ON: Int = 0
    const val MATRIX_ROW_SOURCE: Int = 1
    const val MATRIX_ROW_DEST: Int = 2
    const val MATRIX_ROW_AMOUNT: Int = 3
    const val MATRIX_ROW_BIPOLAR: Int = 4
    const val MATRIX_ROW_CURVE: Int = 5
    const val MATRIX_ROW_KNOB: Int = 6
    const val MATRIX_ROW_AUX: Int = 7
    const val MATRIX_ROW_AUX_INVERT: Int = 8
    const val MATRIX_ROW_REACHES: Int = 9

    /** A row's source code is 0 for none, 1..6 for an LFO, [MATRIX_ENV_CODE].. for an envelope, [MATRIX_SOUND_CODE] + a react source. */
    const val MATRIX_ENV_CODE: Int = 11
    const val MATRIX_SOUND_CODE: Int = 100

    const val MATRIX_EDIT_LFO_SET: Int = 0
    const val MATRIX_EDIT_ENV_SET: Int = 1
    const val MATRIX_EDIT_ROUTE_ADD: Int = 2
    const val MATRIX_EDIT_ROUTE_REMOVE: Int = 3
    const val MATRIX_EDIT_ROUTE_SET: Int = 4
    const val MATRIX_EDIT_CLEAR: Int = 5

    // Mirrors of GEODE_MOD_ROUTE_*: a route's fields.
    const val MOD_ROUTE_ENABLED: Int = 0
    const val MOD_ROUTE_SOURCE: Int = 1
    const val MOD_ROUTE_TARGET: Int = 2
    const val MOD_ROUTE_MODE: Int = 3
    const val MOD_ROUTE_AMOUNT: Int = 4
    const val MOD_ROUTE_CURVE: Int = 5
    const val MOD_ROUTE_ATTACK_SECONDS: Int = 6
    const val MOD_ROUTE_RELEASE_SECONDS: Int = 7

    /** Where a [modRoutesPlaying] route says whether its target moves the style. */
    const val MOD_ROUTE_REACHES: Int = 8

    /** Mirrors GEODE_MOD_ROUTE_VALUES. */
    const val MOD_ROUTE_VALUES: Int = 9

    // Mirrors of GEODE_MOD_EDIT_*: [modReactionsEdit]'s op. 3 to 6 are retired.
    const val MOD_EDIT_ROUTE_SET: Int = 0
    const val MOD_EDIT_ROUTE_ADD: Int = 1
    const val MOD_EDIT_ROUTE_REMOVE: Int = 2
    const val MOD_EDIT_CLEAR: Int = 7

    /** Mirrors GEODE_MOD_PICKER_REACTION: the route editor's target picker. */
    const val MOD_PICKER_REACTION: Int = -2

    /**
     * The hand mask for the saved routes [reactions] (null: none saved): 0 with none, [GeodeNative.HAND_ALL] when no mask was saved
     * beside them ([hasMask] false) or [savedMask] is the route editor's, 0 for the retired Moments page's; -1 when the text
     * is no route list any more (geode_mod_hand_load).
     */
    external fun modHandLoad(
        reactions: String?,
        hasMask: Boolean,
        savedMask: Int,
    ): Int

    // The modulation the app holds while it runs (core/viz/ModState, geode_mod_state_*). Each edit is an event:
    // native applies it with every rule and keeps the result, and nothing comes back. [modStateText] reads a text
    // held, to draw the editors, save it and hand a renderer its look.

    /**
     * What the shell saved: the matrix in [lfos] with [adsrs] empty (or the two older texts, converted), [reactions]
     * as [modReactionsRead] read them (null: Auto), [mask] as [modHandLoad] decided.
     */
    external fun modStateLoad(
        lfos: String,
        adsrs: String,
        reactions: String?,
        mask: Int,
    )

    /**
     * One matrix edit ([op] a `MATRIX_EDIT_*`). LFO_SET and ENV_SET: [index] the LFO or envelope, [field] a
     * `MATRIX_LFO_*` or `MATRIX_ENV_*`. ROUTE_ADD: [value] the source code, [field] the destination (0 none yet).
     * ROUTE_REMOVE: [index] the row. ROUTE_SET: [index] the row, [field] a `MATRIX_ROW_*`.
     */
    external fun modStateMatrixEdit(
        op: Int,
        index: Int,
        field: Int,
        value: Float,
    )

    /** Draws LFO [lfo]'s shape: x, y, curve triples. Native sorts them and pins the ends to x 0 and 1. */
    external fun modStateMatrixShape(
        lfo: Int,
        points: FloatArray,
    )

    /** Puts a whole matrix back (a preset's). */
    external fun modStateMatrixLoad(matrix: String)

    /** One edit of the reactions ([op] a `MOD_EDIT_*`) on [styleId] and the params' reactSeed [seed]; native pushes the hand mask. */
    external fun modStateReactionsEdit(
        styleId: String,
        seed: Int,
        op: Int,
        a: Int,
        b: Int,
        value: Float,
    )

    /** Customize's keep set as saved, one key a line: native normalises it, holds it and hands it to the director. */
    external fun modStateKeepLoad(document: String)

    /** One Keep tap on [key]; the director gets the new set. */
    external fun modStateKeepToggle(key: String)

    /** A text held ([MOD_STATE_LFOS]..[MOD_STATE_KEEP]); null for [MOD_STATE_REACTIONS] while Auto. */
    external fun modStateText(which: Int): String?

    /** The hand mask to save beside the routes held; 0 while Auto. */
    external fun modStateHandMask(): Int

    // Mirrors of GEODE_MOD_STATE_*: [modStateText]'s which.
    const val MOD_STATE_LFOS: Int = 0
    const val MOD_STATE_ADSRS: Int = 1
    const val MOD_STATE_REACTIONS: Int = 2
    const val MOD_STATE_KEEP: Int = 3
}
