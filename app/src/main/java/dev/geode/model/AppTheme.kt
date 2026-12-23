package dev.geode.model

/** What the app is made of (Settings › Appearance › Theme), in the order the picker shows them. [GEODE] is where everyone starts. */
enum class AppTheme {
    GEODE,
    HIFI,
    GLASS,
    VIVID,
    LUMINOUS_BLACK,
    CALM,
    ;

    companion object {
        fun fromName(name: String?): AppTheme = entries.firstOrNull { it.name == name } ?: GEODE
    }
}
