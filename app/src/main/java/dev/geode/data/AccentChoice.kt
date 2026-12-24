package dev.geode.data

import androidx.annotation.StringRes
import dev.geode.R

/**
 * The accents Settings › Appearance offers while the accent does not follow the visual. Null is the
 * theme's own light blue. Each reads on the glass's worst case as it is, so the accent on screen
 * is the colour of its swatch (`AccentChoiceTest`).
 */
data class AccentChoice(
    @param:StringRes val labelRes: Int,
    val argb: Int?,
) {
    companion object {
        val CHOICES: List<AccentChoice> =
            listOf(
                AccentChoice(R.string.accent_light_blue, null),
                AccentChoice(R.string.accent_cyan, 0xFF6FDDF0.toInt()),
                AccentChoice(R.string.accent_mint, 0xFF7FE3B8.toInt()),
                AccentChoice(R.string.accent_lime, 0xFFC5E86C.toInt()),
                AccentChoice(R.string.accent_amber, 0xFFFFC56B.toInt()),
                AccentChoice(R.string.accent_coral, 0xFFFFB4A4.toInt()),
                AccentChoice(R.string.accent_pink, 0xFFFFB0D0.toInt()),
                AccentChoice(R.string.accent_violet, 0xFFD3B8FF.toInt()),
            )
    }
}
