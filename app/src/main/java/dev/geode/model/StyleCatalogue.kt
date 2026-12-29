package dev.geode.model

import dev.geode.engine.bridge.CatalogueNative

/**
 * What the shell asks about styles: the native catalogue's answers (core/viz/Catalogue), one JNI call each
 * (`CatalogueNative.catalogue*`). Native holds the lists and answers from tables built once, so nothing is
 * kept here.
 *
 * Nothing here decides anything: which styles exist, their order, which family a style is in, what a
 * retired id became are all native's, and so are the names (core/viz/StyleNames,
 * `CatalogueNative.styleLabel`); the Pro rule is `pro/FreeTier`.
 */
object StyleCatalogue {
    /**
     * The style a fresh look, template or project names. A constant, not a question, because it is the
     * default of data classes that are built where no native library is loaded.
     */
    const val DEFAULT_ID: String = "silk_web"

    /** The catalogue's questions. The app asks native; a JVM test, which cannot load the library, installs its own. */
    interface Reads {
        fun styleIds(trait: Int): List<String>

        fun pickerNames(): List<String>

        fun pickerIds(family: String): List<String>

        fun resolve(styleId: String): String

        fun presetStyle(styleId: String): String
    }

    private object Native : Reads {
        override fun styleIds(trait: Int): List<String> = CatalogueNative.catalogueStyleIds(trait).asList()

        override fun pickerNames(): List<String> = CatalogueNative.cataloguePickerNames().asList()

        override fun pickerIds(family: String): List<String> = CatalogueNative.cataloguePickerIds(family).asList()

        override fun resolve(styleId: String): String = CatalogueNative.catalogueResolve(styleId)

        override fun presetStyle(styleId: String): String = CatalogueNative.cataloguePresetStyle(styleId)
    }

    @Volatile
    private var reads: Reads = Native

    /** Asks [next] from now on. */
    fun install(next: Reads) {
        reads = next
    }

    /** Every style, in the order the picker lists them and the stage swipes. */
    val ids: List<String> get() = ids(CatalogueNative.STYLE_ANY)

    /** The styles with one of `CatalogueNative.STYLE_*`'s traits, in the same order. */
    fun ids(trait: Int): List<String> = reads.styleIds(trait)

    /** The Styles page's families in order, each with its styles. */
    val picker: Map<String, List<String>> get() = reads.pickerNames().associateWith { reads.pickerIds(it) }

    /** The style a saved id opens on: a retired id's replacement, any other id itself. */
    fun resolve(id: String): String = reads.resolve(id)

    /** The style a saved look of [id] is filed under: every look of Fluid or Cymatics shares one shelf. */
    fun presetStyle(id: String): String = reads.presetStyle(id)
}
