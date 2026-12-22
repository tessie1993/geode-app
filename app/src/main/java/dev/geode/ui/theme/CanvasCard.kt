package dev.geode.ui.theme

import androidx.compose.foundation.background
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Shape

/**
 * A card on a screen with no visual behind it (Player, Settings, Studio): the canvas there is
 * black, so [floatingGlass]'s black fill and black shadow draw nothing and the card loses its
 * edge. This is the opaque step above the canvas instead. Over the live visual, use [floatingGlass].
 */
fun Modifier.canvasCard(shape: Shape): Modifier = clip(shape).background(GeodeColors.SurfaceContainer)
